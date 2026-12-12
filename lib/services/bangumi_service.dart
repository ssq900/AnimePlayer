import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// ==================== 数据模型 ====================
class BangumiSubject {
  final int id;
  final String name;
  final String nameCn;
  final String imageUrl;
  final double score;
  final String summary;
  final int rank;
  final int ratingTotal; // 评分人数
  final String airDate;  // 放送日期
  final int eps;         // 总集数
  final String staff;    // 制作人员/简介

  BangumiSubject({
    required this.id,
    required this.name,
    required this.nameCn,
    required this.imageUrl,
    required this.score,
    required this.summary,
    required this.rank,
    this.ratingTotal = 0,
    this.airDate = '',
    this.eps = 0,
    this.staff = '',
  });

  factory BangumiSubject.fromJson(Map<String, dynamic> j) {
    // 1. 处理图片代理
    final images = j['images'] as Map<String, dynamic>?;
    String imageUrl = images?['large'] ?? images?['common'] ?? '';
    if (imageUrl.isNotEmpty && (imageUrl.contains('lain.bgm.tv') || imageUrl.contains('lain.bangumi.lat'))) {
      imageUrl = imageUrl.replaceFirst('https://lain.bgm.tv', 'https://wsrv.nl/?url=lain.bgm.tv')
                         .replaceFirst('https://lain.bangumi.lat', 'https://wsrv.nl/?url=lain.bangumi.lat');
    }

    // 2. 处理评分与人数
    final rating = j['rating'] as Map<String, dynamic>? ?? {};
    final total = rating['total'] ?? 0;

    // 3. 处理放送日期
    String dateStr = j['air_date']?.toString() ?? '';
    if (dateStr.isEmpty && j['date'] != null) dateStr = j['date'].toString();

    // 4. 处理集数
    int episodeCount = j['eps'] ?? j['total_episodes'] ?? 0;

    // 5. 提取制作人员 (取前 3 位)
    String staffStr = '';
    if (j['staff'] != null && j['staff'] is List) {
      final staffList = j['staff'] as List;
      staffStr = staffList.take(3).map((e) => e['name'] ?? '').where((e) => e.isNotEmpty).join(' / ');
    }

    return BangumiSubject(
      id: j['id'] ?? 0,
      name: j['name'] ?? '',
      nameCn: j['name_cn'] ?? '',
      imageUrl: imageUrl,
      score: (rating['score'] ?? 0).toDouble(),
      summary: j['summary'] ?? '',
      rank: rating['rank'] ?? 0,
      ratingTotal: total,
      airDate: dateStr,
      eps: episodeCount,
      staff: staffStr,
    );
  }
}

class BangumiCalendarDay {
  final int weekdayId;
  final String weekdayCn;
  final List<BangumiSubject> items;
  
  BangumiCalendarDay({
    required this.weekdayId,
    required this.weekdayCn,
    required this.items,
  });
}

// ==================== API 服务 ====================
class BangumiService {
  static const defaultBaseUrl = 'https://api.bgm.tv';
  
  // 内置高可用镜像池
  static const _mirrorHosts = [
    'https://api.bangumi.lat',            // 新增：bangumi.lat 镜像 API
    'https://api.bgm.tv',                 // 官方
    'https://api.bangumi.lol',            // 社区反代 1
    'https://bgmapi.animes.garden',       // 社区反代 2
    'https://api.animeko.org',            // Animeko 节点
  ];

  static String? _fastestHost;

  static const _headers = {
    'User-Agent': 'AnimePlayer/1.0 (https://github.com/ssq900/AnimePlayer)',
    'Accept': 'application/json',
  };

  Future<String> _getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final customUrl = prefs.getString('bangumi_api_url');
    if (customUrl != null && customUrl.isNotEmpty && customUrl != defaultBaseUrl) {
      return customUrl.replaceAll(RegExp(r'/$'), '');
    }

    if (_fastestHost != null) return _fastestHost!;

    final completer = Completer<String>();
    var completed = 0;
    for (final host in _mirrorHosts) {
      () async {
        try {
          final resp = await http.get(Uri.parse('$host/calendar'), headers: _headers)
              .timeout(const Duration(seconds: 3));
          if (resp.statusCode == 200 && !completer.isCompleted) {
            completer.complete(host);
            return;
          }
        } catch (_) {
          // 单个镜像失败不应终止其他镜像探测。
        }
        completed++;
        if (completed == _mirrorHosts.length && !completer.isCompleted) {
          completer.completeError(Exception('所有 Bangumi API 镜像均不可用'));
        }
      }();
    }
    final fastest = await completer.future;
    _fastestHost = fastest;
    return fastest;
  }

  Future<dynamic> _request(String path, {bool isPost = false, Map<String, dynamic>? body}) async {
    final baseUrl = await _getBaseUrl();
    final url = Uri.parse('$baseUrl$path');

    try {
      final resp = isPost
          ? await http.post(url, headers: {..._headers, 'Content-Type': 'application/json'}, body: jsonEncode(body))
          : await http.get(url, headers: _headers);

      if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
      return jsonDecode(utf8.decode(resp.bodyBytes));
    } catch (e) {
      _fastestHost = null;
      throw Exception('网络请求失败，请尝试在设置中更换镜像节点。错误信息: $e');
    }
  }

  // ==================== 业务接口 ====================

  Future<List<BangumiCalendarDay>> fetchCalendar() async {
    final data = await _request('/calendar');
    final List<dynamic> list = data;
    final List<BangumiCalendarDay> result = [];

    for (final day in list) {
      final weekday = day['weekday'] as Map<String, dynamic>;
      final items = (day['items'] as List).map((e) => BangumiSubject.fromJson(e)).toList();
      result.add(BangumiCalendarDay(
        weekdayId: weekday['id'] ?? 0,
        weekdayCn: weekday['cn'] ?? '',
        items: items,
      ));
    }
    result.sort((a, b) => a.weekdayId.compareTo(b.weekdayId));
    return result;
  }

  Future<List<BangumiSubject>> fetchPopular() async {
    final data = await _request(
      '/v0/search/subjects?limit=20&offset=0',
      isPost: true,
      body: {
        "sort": "rank",
        "filter": {"type": [2]} // 2 = 动画
      },
    );
    return (data['data'] as List).map((e) => BangumiSubject.fromJson(e)).toList();
  }

  // 🔥 新增：按标签和近期时间综合筛选
  Future<List<BangumiSubject>> fetchByTag(String tag) async {
    final data = await _request(
      '/v0/search/subjects?limit=24&offset=0',
      isPost: true,
      body: {
        "keyword": tag, // 根据标签搜索
        "sort": "rank", // 按评分排序
        "filter": {
          "type": [2], // 动画
          "air_date": [">=2024-01-01"] // 限制为近期的新番
        }
      },
    );
    return (data['data'] as List).map((e) => BangumiSubject.fromJson(e)).toList();
  }

  Future<BangumiSubject> fetchSubjectDetail(int id) async {
    final data = await _request('/v0/subjects/$id');
    return BangumiSubject.fromJson(data);
  }
}
