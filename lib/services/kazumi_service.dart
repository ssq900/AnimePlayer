import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/rule.dart';
import 'exceptions.dart';

class KazumiService {
  static const _indexPaths = <String>[
    'https://cdn.jsdelivr.net/gh/Predidit/KazumiRules@main/index.json',
    'https://raw.githubusercontent.com/Predidit/KazumiRules/main/index.json',
  ];
  static const _ruleBases = <String>[
    'https://cdn.jsdelivr.net/gh/Predidit/KazumiRules@main/',
    'https://raw.githubusercontent.com/Predidit/KazumiRules/main/',
  ];

  Future<http.Response> _getWithFallback(List<String> urls) async {
    Object? lastError;
    for (final url in urls) {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await http.get(
            Uri.parse(url),
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'AnimePlayer/1.0',
            },
          ).timeout(const Duration(seconds: 12));
          if (response.statusCode >= 200 && response.statusCode < 300) {
            return response;
          }
          lastError = 'HTTP ${response.statusCode} from ${Uri.parse(url).host}';
          if (response.statusCode == 404 || response.statusCode == 403) break;
        } on TimeoutException catch (e) {
          lastError = '连接超时: $e';
        } catch (e) {
          lastError = e;
        }
        if (attempt == 0) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
    }
    throw NetworkException('所有 Kazumi 规则镜像均不可用。请检查网络、代理或稍后重试。最后错误: $lastError');
  }

  Future<List<Map<String, dynamic>>> fetchRuleIndex() async {
    try {
      final resp = await _getWithFallback(_indexPaths);
      final List<dynamic> data = jsonDecode(utf8.decode(resp.bodyBytes));
      return data.map((e) => e as Map<String, dynamic>).toList();
    } catch (e) {
      throw NetworkException('拉取 Kazumi 规则索引失败: $e');
    }
  }

  Future<Map<String, dynamic>> fetchRuleDetail(String fileName) async {
    try {
      final safeName = fileName.replaceAll('..', '').replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
      final resp = await _getWithFallback(_ruleBases.map((base) => '$base$safeName').toList());
      return jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      throw NetworkException('拉取规则详情失败: $e');
    }
  }

  Map<String, dynamic> convertKazumiRule(Map<String, dynamic> kRule) {
    String baseUrl = kRule['searchURL'] ?? kRule['baseUrl'] ?? kRule['baseURL'] ?? '';
    String searchUrl = kRule['searchURL'] ?? '';
    final searchSelector = kRule['searchList'] ?? kRule['searchResult'] ?? '';
    final animeLinkSelector = kRule['searchName'] ?? kRule['searchResultItem'] ?? '';
    final episodeListSelector = kRule['chapterResult'] ?? '';
    final episodeLinkSelector = kRule['episodeLink'] ?? '';
    if (baseUrl.isEmpty) throw RuleFormatException('规则缺少 BaseURL');
    if (searchSelector.isEmpty) throw RuleFormatException('规则缺少 SearchList (搜索容器)');
    if (animeLinkSelector.isEmpty) throw RuleFormatException('规则缺少 SearchName (番剧名称)');
    if (searchUrl.isNotEmpty && !searchUrl.contains('{keyword}')) {
      searchUrl = '$searchUrl{keyword}';
    }
    return {
      'name': kRule['name'] ?? '未命名规则',
      'baseUrl': baseUrl,
      'searchUrl': searchUrl,
      'searchSelector': searchSelector,
      'animeLinkSelector': animeLinkSelector,
      'episodeListSelector': episodeListSelector,
      'episodeLinkSelector': episodeLinkSelector,
    };
  }
}
