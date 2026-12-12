import 'package:flutter/foundation.dart';
import '../models/rule.dart';

class AnimekoAdapter {
  static List<AnimeRule> convertMany(dynamic input) {
    dynamic sources = input;
    if (input is Map<String, dynamic>) {
      final exported = input['exportedMediaSourceDataList'];
      if (exported is Map) {
        sources = exported['mediaSources'] ?? exported['sources'];
      } else if (input['mediaSources'] is List) {
        sources = input['mediaSources'];
      }
    }
    if (sources is List) {
      return sources.whereType<Map>()
          .map((e) => convert(Map<String, dynamic>.from(e)))
          .whereType<AnimeRule>().toList();
    }
    if (input is Map<String, dynamic>) {
      final rule = convert(input);
      return rule == null ? [] : [rule];
    }
    throw const FormatException('JSON 中没有找到 mediaSources 或规则对象');
  }

  static String _firstField(String path) {
    final single = RegExp(r"'([A-Za-z0-9_]+)'").firstMatch(path);
    if (single != null) return single.group(1)!;
    final double = RegExp(r'"([A-Za-z0-9_]+)"').firstMatch(path);
    return double?.group(1) ?? '';
  }

  static AnimeRule? convert(Map<String, dynamic> json) {
    try {
      final args = json['arguments'] is Map
          ? Map<String, dynamic>.from(json['arguments']) : json;
      final config = args['searchConfig'] is Map
          ? Map<String, dynamic>.from(args['searchConfig']) : args;
      final factory = (json['factoryId'] ?? 'web-selector').toString();
      if (factory != 'web-selector' && !factory.contains('web')) {
        throw FormatException('暂不支持 Animeko 工厂类型：' + factory);
      }
      final searchUrl = (config['searchUrl'] ?? config['url'] ?? '').toString();
      if (searchUrl.isEmpty || !searchUrl.contains('{keyword}')) {
        throw const FormatException('规则缺少带 {keyword} 占位符的 searchUrl');
      }
      final rawBase = (config['rawBaseUrl'] ?? '').toString().trim();
      final parsed = Uri.tryParse(searchUrl.replaceAll('{keyword}', 'anime'));
      final baseUrl = rawBase.isNotEmpty ? rawBase :
          (parsed != null && parsed.hasAuthority ? parsed.origin : '');
      if (baseUrl.isEmpty) throw const FormatException('无法推导站点 BaseURL');

      final formatId = (config['subjectFormatId'] ?? 'indexed').toString().toLowerCase();
      final indexed = config['selectorSubjectFormatIndexed'] is Map
          ? Map<String, dynamic>.from(config['selectorSubjectFormatIndexed']) : <String, dynamic>{};
      final formatA = config['selectorSubjectFormatA'] is Map
          ? Map<String, dynamic>.from(config['selectorSubjectFormatA']) : <String, dynamic>{};
      final jsonIndexed = config['selectorSubjectFormatJsonPathIndexed'] is Map
          ? Map<String, dynamic>.from(config['selectorSubjectFormatJsonPathIndexed']) : <String, dynamic>{};

      final isJson = formatId.contains('json');
      var searchSelectorCss = '';
      var searchNameSelectorCss = '';
      var animeLinkSelectorCss = '';
      var linkField = '';

      if (isJson) {
        final nameField = _firstField((jsonIndexed['selectNames'] ?? '').toString());
        final link = _firstField((jsonIndexed['selectLinks'] ?? '').toString());
        if (nameField.isEmpty || link.isEmpty) {
          throw const FormatException('复杂 JSONPath 暂不支持；请提供直接字段选择器');
        }
        searchSelectorCss = r'$';
        animeLinkSelectorCss = nameField;
        linkField = link;
      } else if (formatId == 'a') {
        searchSelectorCss = (formatA['selectLists'] ?? '').toString();
        if (searchSelectorCss.isEmpty) throw const FormatException('缺少 selectLists');
      } else {
        searchSelectorCss = (indexed['selectLinks'] ?? '').toString();
        searchNameSelectorCss = (indexed['selectNames'] ?? '').toString();
        if (searchSelectorCss.isEmpty || searchNameSelectorCss.isEmpty) {
          throw const FormatException('indexed 规则缺少 selectLinks / selectNames');
        }
      }

      final flattened = config['selectorChannelFormatFlattened'] is Map
          ? Map<String, dynamic>.from(config['selectorChannelFormatFlattened']) : <String, dynamic>{};
      final noChannel = config['selectorChannelFormatNoChannel'] is Map
          ? Map<String, dynamic>.from(config['selectorChannelFormatNoChannel']) : <String, dynamic>{};
      final containers = (flattened['selectEpisodeLists'] ?? '').toString();
      final children = (flattened['selectEpisodesFromList'] ?? '').toString();
      final episodes = containers.isNotEmpty && children.isNotEmpty
          ? containers + ' ' + children
          : (noChannel['selectEpisodes'] ?? '').toString();

      final rule = AnimeRule(
        id: 'animeko_' + DateTime.now().microsecondsSinceEpoch.toString(),
        name: (args['name'] ?? 'Animeko 导入规则').toString(),
        version: (json['version'] ?? '2').toString(),
        baseUrl: baseUrl,
        searchUrl: searchUrl,
        searchSelector: '',
        searchSelectorCss: searchSelectorCss,
        searchNameSelectorCss: searchNameSelectorCss,
        animeLinkSelectorCss: animeLinkSelectorCss,
        episodeListSelectorCss: isJson ? linkField : episodes,
        isCssBased: !isJson,
        isJsonBased: isJson,
        fetchStrategy: 'direct',
        tier: args['tier'] is num ? (args['tier'] as num).toInt().clamp(0, 3).toInt() : 1,
      );
      rule.validate();
      return rule;
    } catch (e, stack) {
      debugPrint('[AnimekoAdapter] 转换失败: ' + e.toString() + '\n' + stack.toString());
      rethrow;
    }
  }
}
