import 'dart:convert';
import 'dart:math';
import 'package:synchronized/synchronized.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;
import '../models/rule.dart';
import 'storage_service.dart';
import 'exceptions.dart';

/// 🔥 冲突异常：当远端文件已被其他设备更新时抛出
class SyncConflictException implements Exception {
  final String remoteLastModified;
  SyncConflictException(this.remoteLastModified);
  @override
  String toString() => '远端文件已被其他设备更新（$remoteLastModified）';
}

class SyncService {
  static const _remoteFileName = 'animeplayer_backup.json';
  static const _lastSyncedEtagKey = 'webdav_last_etag';
  static final _backupLock = Lock();

  static Future<dynamic> _getClient() async {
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

  /// 备份数据（含 ETag 冲突检测与两阶段提交）
  static Future<void> backupData({bool force = false}) async {
    await _backupLock.synchronized(() => _backupDataLocked(force: force));
  }

  static Future<void> _backupDataLocked({required bool force}) async {
    try {
      final client = await _getClient();
      final prefs = await SharedPreferences.getInstance();
      final lastEtag = prefs.getString(_lastSyncedEtagKey);

      // 🔥 阶段 1：检查远端 ETag 是否与上次同步时一致
      String? remoteEtag;
      String? remoteLastModified;
      try {
        final props = await client.readProps(_remoteFileName);
        remoteEtag = props.eTag;
        remoteLastModified = props.mTime?.toString();
      } catch (_) {
        // 远端文件不存在，视为首次上传，无冲突
      }

      // 如果远端有文件，且我们之前记录过 ETag，且两者的 ETag 不一致，说明被别人修改了
      if (!force && remoteEtag != null && lastEtag != null && remoteEtag != lastEtag) {
        throw SyncConflictException(remoteLastModified ?? '未知时间');
      }

      // Use a per-upload temporary name so independent devices never overwrite
      // each other's in-flight backup payload.
      final tempFileName = '$_remoteFileName.${DateTime.now().microsecondsSinceEpoch}.${Random.secure().nextInt(1 << 32)}.tmp';

      // 🔥 阶段 2：序列化并上传到临时文件
      final storage = StorageService();
      final data = {
        'version': 1,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'rules': (await storage.loadRules()).map((e) => e.toJson()).toList(),
        'history': (await storage.loadHistory()).map((e) => e.toJson()).toList(),
        'schedules': (await storage.loadSchedules()).map((e) => e.toJson()).toList(),
      };
      final bytes = utf8.encode(jsonEncode(data));

      debugPrint('[SyncService] 正在上传临时备份文件...');
      await client.write(tempFileName, bytes);

      // 校验临时文件是否完整（大小对比）
      final remoteTempProps = await client.readProps(tempFileName);
      if (remoteTempProps.size != bytes.length) {
        throw NetworkException('云端文件大小校验失败，可能网络中断');
      }

      // 🔥 阶段 3：通过单次 WebDAV MOVE 覆盖目标，避免先删旧文件造成备份丢失。
      // MOVE overwrite is atomic only to the extent guaranteed by the remote server.
      debugPrint('[SyncService] 校验通过，正在替换远端备份...');
      await client.rename(tempFileName, _remoteFileName, true);

      // 🔥 阶段 4：记录本次上传后的新 ETag
      final newProps = await client.readProps(_remoteFileName);
      if (newProps.eTag != null) {
        await prefs.setString(_lastSyncedEtagKey, newProps.eTag!);
      }
      
      debugPrint('[SyncService] ✅ 备份完成');
    } on SyncConflictException {
      rethrow; // 把冲突异常直接抛给上层 UI 处理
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
      final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      
      if (data['version'] != 1) {
        throw NetworkException('备份文件版本不兼容');
      }

      // 2. 解析数据
      final rulesData = data['rules'] as List;
      final historyData = data['history'] as List;
      final schedulesData = data['schedules'] as List;

      final storage = StorageService();
      
      // 3. 覆盖本地存储（强转类型，避免 dynamic 报错）
      await storage.saveRules(rulesData.map((e) => AnimeRule.fromJson(e as Map<String, dynamic>)).toList());
      await storage.saveHistory(historyData.map((e) => HistoryItem.fromJson(e as Map<String, dynamic>)).toList());
      await storage.saveSchedules(schedulesData.map((e) => ScheduleItem.fromJson(e as Map<String, dynamic>)).toList());

      // 4. 🔥 恢复后记录远端 ETag，避免下次备份误报冲突
      final props = await client.readProps(_remoteFileName);
      if (props.eTag != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastSyncedEtagKey, props.eTag!);
      }

      debugPrint('[SyncService] ✅ 恢复完成');
    } catch (e) {
      throw NetworkException('WebDAV 恢复失败: $e');
    }
  }
}
