abstract class SyncRepository {
  /// 备份数据到云端
  Future<void> backup({bool force = false});
  
  /// 从云端恢复数据
  Future<void> restore();
}
