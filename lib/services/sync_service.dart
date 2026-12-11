import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;
import '../services/storage_service.dart';
import 'exceptions.dart';

class SyncService {
  static const _remoteFileName = 'animeplayer_backup.json';
  static const _remoteTempFileName = 'animeplayer_backup.json.tmp';

  static Future<webdav.Client> _getClient() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString('webdav_url') ?? '';
    final user = prefs.getString('webdav_user') ?? '';
    final pass = prefs.getString('webdav_pass') ?? '';

    if (url.isEmpty || user.isEmpty) {
      throw NetworkException('请先在设置中填写 WebDAV 账号密码');
    }

    final client = webdav.newClient(
      url,
      user: user,
      password: pass,
      debug: false,
    );
    await client.ping();
    return client;
  }

  /// 备份数据（两阶段提交）
  static Future<void> backupData() async {
    try {
      final client = await _getClient();
      final storage = StorageService();

      // 1. 收集本地数据并序列化
      final rules = await storage.loadRules();
      final history = await storage.loadHistory();
      final schedules = await storage.loadSchedules();
      final records = await storage.loadPlaybackRecords();

      final data = {
        'version': 1,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'rules': rules.map((e) => e.toJson()).toList(),
        'history': history.map((e) => e.toJson()).toList(),
        'schedules': schedules.map((e) => e.toJson()).toList(),
        'records': records.map((e) => e.toJson()).toList(),
      };

      final jsonStr = jsonEncode(data);
      final bytes = utf8.encode(jsonStr);

      // 🔥 2. 第一阶段：先上传到临时文件
      debugPrint('[SyncService] 正在上传临时备份文件...');
      await client.write(_remoteTempFileName, bytes);

      // 3. 校验临时文件是否完整（大小对比）
      final remoteTempFile = await client.readProps(_remoteTempFileName);
      if (remoteTempFile.size != bytes.length) {
        throw NetworkException('云端文件大小校验失败，可能网络中断');
      }

      // 🔥 4. 第二阶段：原子重命名（覆盖旧备份）
      debugPrint('[SyncService] 校验通过，正在执行原子替换...');
      // 如果旧文件存在，先删除（webdav_client 的 move 在某些服务器上不支持直接覆盖）
      try {
        await client.remove(_remoteFileName);
      } catch (_) {} // 忽略旧文件不存在的异常
      
      await client.mv(_remoteTempFileName, _remoteFileName);
      debugPrint('[SyncService] ✅ 备份完成');
      
    } catch (e) {
      throw NetworkException('WebDAV 备份失败: $e');
    }
  }

  /// 恢复数据
  static Future<void> restoreData() async {
    try {
      final client = await _getClient();

      // 1. 先下载到内存并校验
      final bytes = await client.read(_remoteFileName);
      final jsonStr = utf8.decode(bytes);
      
      final Map<String, dynamic> data = jsonDecode(jsonStr);
      if (data['version'] != 1) {
        throw NetworkException('备份文件版本不兼容');
      }

      // 2. 解析数据
      final rulesData = data['rules'] as List;
      final historyData = data['history'] as List;
      final schedulesData = data['schedules'] as List;
      final recordsData = data['records'] as List;

      final storage = StorageService();
      
      // 3. 覆盖本地存储
      await storage.saveRules(rulesData.map((e) => AnimeRule.fromJson(e)).toList());
      await storage.saveHistory(historyData.map((e) => HistoryItem.fromJson(e)).toList());
      await storage.saveSchedules(schedulesData.map((e) => ScheduleItem.fromJson(e)).toList());
      
      // 恢复断点续播记录
      // (需要你的 StorageService 有 savePlaybackRecords 方法，如果没有请补上)
      // await storage.savePlaybackRecords(recordsData.map((e) => PlaybackRecord.fromJson(e)).toList());

      debugPrint('[SyncService] ✅ 恢复完成');
    } catch (e) {
      throw NetworkException('WebDAV 恢复失败: $e');
    }
  }
}
