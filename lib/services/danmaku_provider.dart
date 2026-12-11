import 'package:flutter_riverpod/flutter_riverpod.dart';

// ==================== 数据模型 ====================

class DanmakuItem {
  final double time; // 基准时间轴（秒）
  final String text;
  final int color;
  final int type;

  DanmakuItem({
    required this.time,
    required this.text,
    this.color = 0xFFFFFF,
    this.type = 0,
  });

  Map<String, dynamic> toJson() => {'time': time, 'text': text, 'color': color, 'type': type};
  factory DanmakuItem.fromJson(Map<String, dynamic> j) => DanmakuItem(
    time: (j['time'] ?? 0).toDouble(),
    text: j['text'] ?? '',
    color: j['color'] ?? 0xFFFFFF,
    type: j['type'] ?? 0,
  );
}

/// 🔥 弹幕集合：以“源无关的集标识”为键
class DanmakuSet {
  final String bangumiStableKey; // 归一化后的番剧名 (如 "久留美")
  final int episodeIndex;        // 集数 (如 1)
  final List<DanmakuItem> items; // 基准时间轴弹幕
  final Duration sourceOffset;   // 当前源的片头偏移（用于运行时平移）

  DanmakuSet({
    required this.bangumiStableKey,
    required this.episodeIndex,
    required this.items,
    this.sourceOffset = Duration.zero,
  });

  // 根据当前播放进度获取应该显示的弹幕
  List<DanmakuItem> getItemsAtTime(double currentTimeSeconds) {
    final offsetSeconds = sourceOffset.inMilliseconds / 1000.0;
    final adjustedTime = currentTimeSeconds - offsetSeconds;
    
    return items.where((item) {
      return item.time >= adjustedTime && item.time < adjustedTime + 1.0;
    }).toList();
  }
}

// ==================== 提供者接口 ====================

abstract class DanmakuProvider {
  String get name;
  /// 根据源无关标识获取弹幕
  Future<DanmakuSet?> fetch(String bangumiStableKey, int episodeIndex);
}

class LocalJsonProvider implements DanmakuProvider {
  @override
  String get name => '本地弹幕';

  @override
  Future<DanmakuSet?> fetch(String bangumiStableKey, int episodeIndex) async {
    // 逻辑：从本地存储中读取 JSON 并转换为 DanmakuSet
    return null; 
  }
}

class DandanplayProvider implements DanmakuProvider {
  @override
  String get name => '弹弹play';

  @override
  Future<DanmakuSet?> fetch(String bangumiStableKey, int episodeIndex) async {
    // 逻辑：调用弹弹play API 搜索对应集数，返回 DanmakuSet
    return null;
  }
}

final danmakuProvidersProvider = Provider<List<DanmakuProvider>>((ref) {
  return [
    LocalJsonProvider(),
    DandanplayProvider(),
  ];
});
