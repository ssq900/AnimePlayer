import '../services/danmaku_provider.dart';

abstract class DanmakuRepository {
  /// 获取指定番剧、指定集数的聚合弹幕
  Future<List<DanmakuItem>> loadAggregatedDanmaku(String animeTitle, int episode);
}
