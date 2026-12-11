import 'package:flutter/foundation.dart';
import '../models/rule.dart';

class AnimekoAdapter {
  static AnimeRule? convert(Map<String, dynamic> json) {
    try {
      final Map<String, dynamic> args = json['arguments'] != null ? json['arguments'] as Map<String, dynamic> : json;
      final name = json['factoryId'] ?? args['name'] ?? args['id'] ?? '导入的 Animeko 源';

      final searchConfig = args['searchConfig'] as Map<String, dynamic>? ?? args['search'] as Map<String, dynamic>? ?? args;

      // 1. 寻找搜索 URL
      final String searchUrl =
          searchConfig['searchUrl'] as String? ?? searchConfig['url'] as String? ?? '';
      if (searchUrl.trim().isEmpty) {
        debugPrint('[AnimekoAdapter] 缺少 searchConfig.searchUrl，拒绝导入不完整规则');
        return null;
      }

      String baseUrl = searchUrl.contains('{keyword}') ? searchUrl.split('{keyword}').first : searchUrl;
      if (baseUrl.endsWith('?') || baseUrl.endsWith('&')) {
        baseUrl = baseUrl.substring(0, baseUrl.length - 1);
      }

      // 2. 🔥 识别是否为 JSON-PATH 格式
      final jsonPathFormat = searchConfig['selectorSubjectFormatJsonPathIndexed'] as Map<String, dynamic>?;
      final isJson = jsonPathFormat != null;

      String container = '';
      String titleField = '';
      String linkField = '';

      if (isJson) {
        container = jsonPathFormat['selectSubjects'] as String? ?? '';
        titleField = jsonPathFormat['selectNames'] as String? ?? '';
        linkField = jsonPathFormat['selectLinks'] as String? ?? '';
      } else {
        // 传统 HTML CSS 格式
        final subjectFormat = searchConfig['selectorSubjectFormatIndexed'] as Map<String, dynamic>? ?? searchConfig['selectorSubjectFormat'] as Map<String, dynamic>? ?? searchConfig;
        container = subjectFormat['selectSubjectFormat'] as String? ?? '';
        titleField = subjectFormat['selectNames'] as String? ?? '';
        linkField = subjectFormat['selectLinks'] as String? ?? '';
        if (container.isEmpty && titleField.isNotEmpty) container = titleField.split(' ').first;
        if (container.isEmpty) container = 'body';
      }

      // 3. 剧集列表选择器（JSON 接口通常不需要传统的剧集请求，这里留空）
      final channelFormat = searchConfig['selectorChannelFormatFlattened'] as Map<String, dynamic>? ?? searchConfig['selectorChannelFormat'] as Map<String, dynamic>? ?? {};
      String episodeCss = channelFormat['selectEpisodesFromList'] as String? ?? '';

      return AnimeRule(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        baseUrl: baseUrl,
        searchSelector: '',
        animeLinkSelector: '',
        episodeListSelector: '',
        episodeLinkSelector: '',
        // 统一存放在 CSS 字段中：如果是 JSON，则存 JSONPath 和 Key 名
        searchSelectorCss: container,
        animeLinkSelectorCss: titleField,
        episodeListSelectorCss: linkField, 
        episodeLinkSelectorCss: episodeCss, 
        isCssBased: !isJson, // 如果是 JSON，则不走 HTML 的 CSS 解析
        isJsonBased: isJson, // 🔥 打上 JSON 标记
        fetchStrategy: 'direct',
      );
    } catch (e, stack) {
      debugPrint('[AnimekoAdapter] 规则转换失败: $e\n$stack');
      return null;
    }
  }
}
