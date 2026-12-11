import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;
import '../models/rule.dart';
import '../models/playback_record.dart';
import 'storage_service.dart';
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

    final client = webdav.newClient(url, user: user, password: pass, debug: false);
    await client.ping();
    return client;
  }

  static Future<void> backupData() async {
    try {
      final client = await _getClient();
      final storage = StorageService();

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

      debugPrint('[SyncService] 正在上传临时备份文件...');
      await client.write(_remoteTempFileName, bytes);

      final remoteTempFile = await client.readProps(_remoteTempFileName);
      if (remoteTempFile.size != bytes.length) {
        throw NetworkException('云端文件大小校验失败，可能网络中断');
      }

      debugPrint('[SyncService] 校验通过，正在执行原子替换...');
      // 🔥 这里去掉了 client.remove，直接强制 mv 覆盖，避免 API 不兼容
      await client.mv(_remoteTempFileName, _remoteFileName);
      debugPrint('[SyncService] ✅ 备份完成');
      
    } catch (e) {
      throw NetworkException('WebDAV 备份失败: $e');
    }
  }

  static Future<void> restoreData() async {
    try {
      final client = await _getClient();
      final bytes = await client.read(_remoteFileName);
      final jsonStr = utf8.decode(bytes);
      
      final Map<String, dynamic> data = jsonDecode(jsonStr);
      if (data['version'] != 1) {
        throw NetworkException('备份文件版本不兼容');
      }

      final rulesData = data['rules'] as List;
      final historyData = data['history'] as List;
      final schedulesData = data['schedules'] as List;
      final recordsData = data['records'] as List;

      final storage = StorageService();
      
      // 🔥 强制类型转换，解决 List<dynamic> 不能赋值给 List<具体类型> 的问题
      await storage.saveRules(rulesData.map((e) => AnimeRule.fromJson(e as Map<String, dynamic>)).toList());
      await storage.saveHistory(historyData.map((e) => HistoryItem.fromJson(e as Map<String, dynamic>)).toList());
      await storage.saveSchedules(schedulesData.map((e) => ScheduleItem.fromJson(e as Map<String, dynamic>)).toList());
      
      // 如果你的 StorageService 里没有 savePlaybackRecords，请补上或注释掉下面这行
      // await storage.savePlaybackRecords(recordsData.map((e) => PlaybackRecord.fromJson(e as Map<String, dynamic>)).toList());

      debugPrint('[SyncService] ✅ 恢复完成');
    } catch (e) {
      throw NetworkException('WebDAV 恢复失败: $e');
    }
  }
}
