sealed class AppFailure implements Exception {
  final String message;
  AppFailure(this.message);
  @override
  String toString() => message;
}

class NetworkFailure extends AppFailure {
  NetworkFailure(super.message);
}

/// 规则解析失败（网络已成功，但选择器未命中）
class ParseFailure extends AppFailure {
  final ParseStage stage;
  ParseFailure(super.message, this.stage);
}

/// 容器命中但子选择器未提取到条目
class EmptyResultFailure extends AppFailure {
  final ParseStage stage;
  EmptyResultFailure(super.message, this.stage);
}

class ChallengeFailure extends AppFailure {
  ChallengeFailure() : super('遭遇站点安全验证');
}

class SourceUnavailableFailure extends AppFailure {
  SourceUnavailableFailure(super.message);
}

enum ParseStage {
  searchContainer,  // SearchList 容器未命中
  searchItems,      // 容器命中但 SearchName/SearchResult 无结果
  searchFilter,     // 条目命中但关键词过滤后为空
  episodeList,      // 剧集列表未命中
  episodeLink,      // 播放链接未命中
}
