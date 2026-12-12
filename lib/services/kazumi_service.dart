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
    String searchUrl = (kRule['searchURL'] ?? kRule['searchUrl'] ?? '').toString().trim();
    String baseUrl = (kRule['baseUrl'] ?? kRule['baseURL'] ?? searchUrl).toString().trim();
    final searchSelector = (kRule['searchList'] ?? '').toString().trim();
    final resultSelector = (kRule['searchResult'] ?? kRule['searchResultItem'] ?? '').toString().trim();
    final nameSelector = (kRule['searchName'] ?? '').toString().trim();
    final chapterRoads = (kRule['chapterRoads'] ?? '').toString().trim();
    final chapterResult = (kRule['chapterResult'] ?? '').toString().trim();
    final episodeLink = (kRule['episodeLink'] ?? '').toString().trim();

    if (baseUrl.isEmpty && searchUrl.isNotEmpty) {
      final uri = Uri.tryParse(searchUrl);
      if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
        baseUrl = uri.origin;
      }
    }
    if (baseUrl.isEmpty) throw RuleFormatException('规则缺少 BaseURL / SearchURL');
    if (searchSelector.isEmpty) throw RuleFormatException('规则缺少 SearchList（搜索列表容器）');
    if (resultSelector.isEmpty) throw RuleFormatException('规则缺少 SearchResult（搜索结果项）');
    if (nameSelector.isEmpty) throw RuleFormatException('规则缺少 SearchName（番剧标题）');

    if (searchUrl.isNotEmpty && !searchUrl.contains('{keyword}')) {
      searchUrl = '$searchUrl{keyword}';
    }
    return {
      'name': kRule['name'] ?? '未命名规则',
      'baseUrl': baseUrl,
      'searchUrl': searchUrl,
      'searchSelector': searchSelector,
      'searchResultSelector': resultSelector,
      'animeLinkSelector': resultSelector,
      'searchNameSelector': nameSelector,
      'chapterRoadsSelector': chapterRoads,
      'chapterResultSelector': chapterResult,
      'episodeListSelector': chapterResult,
      'episodeLinkSelector': episodeLink,
      'fetchStrategy': 'direct',
    };
  }
}
