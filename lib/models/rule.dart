import '../services/exceptions.dart';

class AnimeRule {
  final String id;
  final String name;
  final String version;
  final String baseUrl;
  final String searchUrl; // 🔥 独立出来的搜索链接
  
  // 搜索相关的选择器
  final String searchSelector; // 容器 (SearchList)
  final String animeLinkSelector; // 旧版条目合并选择器
  final String searchNameSelector; // 🔥 新增：SearchName
  final String searchResultSelector; // 🔥 新增：SearchResult
  
  // 剧集相关的选择器
  final String episodeListSelector; // 旧版剧集列表
  final String chapterRoadsSelector; // 🔥 新增：线路选择
  final String chapterResultSelector; // 🔥 新增：线路下的剧集
  
  final String episodeLinkSelector;
  
  // CSS 和 JSON 兼容字段
  final String searchSelectorCss;
  final String animeLinkSelectorCss;
  final String episodeListSelectorCss;
  final String episodeLinkSelectorCss;
  final bool isCssBased;
  final bool isJsonBased;
  final String fetchStrategy;
  
  final bool useNativePlayer; // 🔥 新增：内置播放器开关

  final int successCount;
  final int failCount;
  final int lastSuccessTime;
  final String lastFailureReason;
  final String lastFailureStage;

  const AnimeRule({
    required this.id,
    required this.name,
    this.version = '1.0',
    required this.baseUrl,
    this.searchUrl = '',
    required this.searchSelector,
    this.animeLinkSelector = '',
    this.searchNameSelector = '',
    this.searchResultSelector = '',
    this.episodeListSelector = '',
    this.chapterRoadsSelector = '',
    this.chapterResultSelector = '',
    this.episodeLinkSelector = '',
    this.searchSelectorCss = '',
    this.animeLinkSelectorCss = '',
    this.episodeListSelectorCss = '',
    this.episodeLinkSelectorCss = '',
    this.isCssBased = false,
    this.isJsonBased = false,
    this.fetchStrategy = 'direct',
    this.useNativePlayer = true,
    this.successCount = 0,
    this.failCount = 0,
    this.lastSuccessTime = 0,
    this.lastFailureReason = '',
    this.lastFailureStage = '',
  });

  double get trustScore => (successCount + 1) / (successCount + failCount + 2);

  void validate() {
    if (baseUrl.trim().isEmpty) throw RuleFormatException('Base URL 不能为空');
    if (searchSelector.trim().isEmpty && searchSelectorCss.trim().isEmpty && searchUrl.trim().isEmpty) {
      throw RuleFormatException('搜索URL或容器选择器不能全为空');
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'version': version, 'baseUrl': baseUrl, 'searchUrl': searchUrl,
        'searchSelector': searchSelector, 'animeLinkSelector': animeLinkSelector,
        'searchNameSelector': searchNameSelector, 'searchResultSelector': searchResultSelector,
        'episodeListSelector': episodeListSelector, 'chapterRoadsSelector': chapterRoadsSelector,
        'chapterResultSelector': chapterResultSelector, 'episodeLinkSelector': episodeLinkSelector,
        'searchSelectorCss': searchSelectorCss, 'animeLinkSelectorCss': animeLinkSelectorCss,
        'episodeListSelectorCss': episodeListSelectorCss, 'episodeLinkSelectorCss': episodeLinkSelectorCss,
        'isCssBased': isCssBased, 'isJsonBased': isJsonBased, 'fetchStrategy': fetchStrategy,
        'useNativePlayer': useNativePlayer,
        'successCount': successCount, 'failCount': failCount,
        'lastSuccessTime': lastSuccessTime, 'lastFailureReason': lastFailureReason, 'lastFailureStage': lastFailureStage,
      };

  factory AnimeRule.fromJson(Map<String, dynamic> j) {
    return AnimeRule(
      id: j['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: j['name'] ?? '未命名规则', 
      version: j['version'] ?? '1.0',
      baseUrl: j['baseUrl'] ?? '', 
      searchUrl: j['searchUrl'] ?? '',
      searchSelector: j['searchSelector'] ?? '', 
      animeLinkSelector: j['animeLinkSelector'] ?? '',
      searchNameSelector: j['searchNameSelector'] ?? '', 
      searchResultSelector: j['searchResultSelector'] ?? '',
      episodeListSelector: j['episodeListSelector'] ?? '', 
      chapterRoadsSelector: j['chapterRoadsSelector'] ?? '',
      chapterResultSelector: j['chapterResultSelector'] ?? '',
      episodeLinkSelector: j['episodeLinkSelector'] ?? '',
      searchSelectorCss: j['searchSelectorCss'] ?? '', 
      animeLinkSelectorCss: j['animeLinkSelectorCss'] ?? '',
      episodeListSelectorCss: j['episodeListSelectorCss'] ?? '', 
      episodeLinkSelectorCss: j['episodeLinkSelectorCss'] ?? '',
      isCssBased: j['isCssBased'] ?? false, 
      isJsonBased: j['isJsonBased'] ?? false,
      fetchStrategy: j['fetchStrategy'] ?? 'direct',
      useNativePlayer: j['useNativePlayer'] ?? true,
      successCount: j['successCount'] ?? 0, 
      failCount: j['failCount'] ?? 0,
      lastSuccessTime: j['lastSuccessTime'] ?? 0,
      lastFailureReason: j['lastFailureReason'] ?? '',
      lastFailureStage: j['lastFailureStage'] ?? '',
    );
  }

  AnimeRule copyWith({ String? searchSelectorCss, String? animeLinkSelectorCss, String? episodeListSelectorCss, String? episodeLinkSelectorCss, bool? isCssBased, bool? isJsonBased, String? fetchStrategy, String? lastFailureReason, String? lastFailureStage, int? lastSuccessTime, int? successCount, int? failCount }) {
    return AnimeRule(
      id: this.id, name: this.name, version: this.version, baseUrl: this.baseUrl, searchUrl: this.searchUrl,
      searchSelector: this.searchSelector, animeLinkSelector: this.animeLinkSelector,
      searchNameSelector: this.searchNameSelector, searchResultSelector: this.searchResultSelector,
      episodeListSelector: this.episodeListSelector, chapterRoadsSelector: this.chapterRoadsSelector,
      chapterResultSelector: this.chapterResultSelector, episodeLinkSelector: this.episodeLinkSelector,
      searchSelectorCss: searchSelectorCss ?? this.searchSelectorCss,
      animeLinkSelectorCss: animeLinkSelectorCss ?? this.animeLinkSelectorCss,
      episodeListSelectorCss: episodeListSelectorCss ?? this.episodeListSelectorCss,
      episodeLinkSelectorCss: episodeLinkSelectorCss ?? this.episodeLinkSelectorCss,
      isCssBased: isCssBased ?? this.isCssBased, isJsonBased: isJsonBased ?? this.isJsonBased,
      fetchStrategy: fetchStrategy ?? this.fetchStrategy, useNativePlayer: this.useNativePlayer,
      successCount: successCount ?? this.successCount, failCount: failCount ?? this.failCount,
      lastSuccessTime: lastSuccessTime ?? this.lastSuccessTime,
      lastFailureReason: lastFailureReason ?? this.lastFailureReason,
      lastFailureStage: lastFailureStage ?? this.lastFailureStage,
    );
  }

  static AnimeRule empty() => AnimeRule(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: '', baseUrl: '', searchSelector: '',
      );
}

class SearchResult {
  final String title;
  final String link;
  final AnimeRule rule;
  const SearchResult({required this.title, required this.link, required this.rule});
}

class EpisodeItem {
  final String title;
  final String link;
  const EpisodeItem({required this.title, required this.link});
}

class HistoryItem {
  final String animeTitle;
  final String episodeTitle;
  final String episodeUrl;
  final String ruleId;
  final String ruleName;
  final String detailUrl;
  final int timestamp;

  const HistoryItem({required this.animeTitle, required this.episodeTitle, required this.episodeUrl, required this.ruleId, required this.ruleName, required this.detailUrl, required this.timestamp});

  Map<String, dynamic> toJson() => {'animeTitle': animeTitle, 'episodeTitle': episodeTitle, 'episodeUrl': episodeUrl, 'ruleId': ruleId, 'ruleName': ruleName, 'detailUrl': detailUrl, 'timestamp': timestamp};
  factory HistoryItem.fromJson(Map<String, dynamic> j) => HistoryItem(animeTitle: j['animeTitle'] ?? '', episodeTitle: j['episodeTitle'] ?? '', episodeUrl: j['episodeUrl'] ?? '', ruleId: j['ruleId'] ?? '', ruleName: j['ruleName'] ?? '', detailUrl: j['detailUrl'] ?? '', timestamp: j['timestamp'] ?? 0);
}

class ScheduleItem {
  final String animeTitle;
  final String detailUrl;
  final int weekday;
  final String lastEpisodeTitle;
  final String episodeUrl;
  final String ruleId;

  const ScheduleItem({required this.animeTitle, required this.detailUrl, required this.weekday, this.lastEpisodeTitle = '', this.episodeUrl = '', this.ruleId = ''});

  Map<String, dynamic> toJson() => {'animeTitle': animeTitle, 'detailUrl': detailUrl, 'weekday': weekday, 'lastEpisodeTitle': lastEpisodeTitle, 'episodeUrl': episodeUrl, 'ruleId': ruleId};
  factory ScheduleItem.fromJson(Map<String, dynamic> j) => ScheduleItem(animeTitle: j['animeTitle'] ?? '', detailUrl: j['detailUrl'] ?? '', weekday: j['weekday'] ?? 1, lastEpisodeTitle: j['lastEpisodeTitle'] ?? '', episodeUrl: j['episodeUrl'] ?? '', ruleId: j['ruleId'] ?? '');
}
