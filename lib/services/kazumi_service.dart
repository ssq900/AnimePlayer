import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/rule.dart';
import 'exceptions.dart';

class KazumiService {
  static const _indexUrl = 'https://raw.githubusercontent.com/Predidit/KazumiRules/main/index.json';
  static const _baseRawUrl = 'https://raw.githubusercontent.com/Predidit/KazumiRules/main/';

  Future<List<Map<String, dynamic>>> fetchRuleIndex() async {
    try {
      final resp = await http.get(Uri.parse(_indexUrl)).timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) throw NetworkException('HTTP ${resp.statusCode}');
      final List<dynamic> data = jsonDecode(utf8.decode(resp.bodyBytes));
      return data.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      throw NetworkException('拉取 Kazumi 规则索引失败: $e');
    }
  }

  Future<Map<String, dynamic>> fetchRuleDetail(String fileName) async {
    try {
      final url = '$_baseRawUrl$fileName';
      final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) throw NetworkException('HTTP ${resp.statusCode}');
      return jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      throw NetworkException('拉取规则详情失败: $e');
    }
  }

  Map<String, dynamic> convertKazumiRule(Map<String, dynamic> kRule) {
    // 🔥 移除有损转换，直接使用原生 XPath 字段
    String baseUrl = kRule['searchURL'] ?? kRule['baseUrl'] ?? kRule['baseURL'] ?? '';
    String searchUrl = kRule['searchURL'] ?? '';
    // Kazumi's public rule format uses @keyword rather than {keyword}.
    searchUrl = searchUrl.replaceAll('@keyword', '{keyword}');

    final searchSelector = kRule['searchList'] ?? '';
    // searchResult selects each result item/link; searchName extracts its title.
    final animeLinkSelector = kRule['searchResult'] ?? kRule['searchResultItem'] ?? '';
    final searchNameSelector = kRule['searchName'] ?? '';
    final chapterRoadsSelector = kRule['chapterRoads'] ?? '';
    final episodeListSelector = kRule['chapterResult'] ?? '';
    final episodeLinkSelector = kRule['episodeLink'] ?? '';

    // 🔥 导入前的强校验
    if (baseUrl.isEmpty) throw RuleFormatException('规则缺少 BaseURL');
    if (searchSelector.isEmpty) throw RuleFormatException('规则缺少 SearchList (搜索容器)');
    if (animeLinkSelector.isEmpty) throw RuleFormatException('规则缺少 SearchResult (搜索结果链接选择器)');
    if (searchNameSelector.isEmpty) throw RuleFormatException('规则缺少 SearchName (番剧名称选择器)');
    
    // 如果 searchUrl 没有 {keyword}，尝试自动补全
    if (searchUrl.isNotEmpty && !searchUrl.contains('{keyword}')) {
      searchUrl = '$searchUrl{keyword}';
    }

    return {
      'name': kRule['name'] ?? '未命名规则',
      'baseUrl': baseUrl,
      'searchUrl': searchUrl,
      'searchSelector': searchSelector,
      'animeLinkSelector': animeLinkSelector,
      'searchNameSelector': searchNameSelector,
      'episodeListSelector': episodeListSelector,
      'chapterRoadsSelector': chapterRoadsSelector,
      'episodeLinkSelector': episodeLinkSelector,
    };
  }
}
