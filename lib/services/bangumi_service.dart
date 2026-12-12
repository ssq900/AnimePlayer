import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dandanplay_service.dart';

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
  final String source;   // 数据源：bangumi / anilist / bilibili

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
    this.source = 'bangumi',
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
      source: 'bangumi',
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

  static const _secureStorage = FlutterSecureStorage();
  static const _accessTokenKey = 'bangumi_access_token';

  Future<String?> readAccessToken() => _secureStorage.read(key: _accessTokenKey);

  Future<void> saveAccessToken(String token) async {
    final value = token.trim();
    if (value.isEmpty) {
      await _secureStorage.delete(key: _accessTokenKey);
    } else {
      await _secureStorage.write(key: _accessTokenKey, value: value);
    }
    _fastestHost = null;
  }

  /// Validates a user-provided Bangumi OAuth access token against the public API.
  Future<Map<String, dynamic>> validateAccessToken(String token) async {
    final value = token.trim();
    if (value.isEmpty) throw Exception('Access Token 不能为空');
    final response = await http.get(
      Uri.parse('$defaultBaseUrl/v0/me'),
      headers: {..._headers, 'Authorization': 'Bearer $value'},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('Bangumi 账号验证失败（HTTP \${response.statusCode}）');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic> || data['id'] == null) {
      throw Exception('Bangumi 返回的用户资料格式不正确');
    }
    await saveAccessToken(value);
    return data;
  }

  Future<void> logout() => saveAccessToken('');

  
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

    try {
      final fastest = await Future.any(
        _mirrorHosts.map((host) async {
          final resp = await http.get(Uri.parse('$host/calendar'), headers: _headers)
              .timeout(const Duration(seconds: 3));
          if (resp.statusCode == 200) return host;
          throw Exception('Status: ${resp.statusCode}');
        }),
      );
      _fastestHost = fastest;
      return fastest;
    } catch (_) {
      _fastestHost = _mirrorHosts.first;
      return _fastestHost!;
    }
  }

  Future<dynamic> _request(String path, {bool isPost = false, Map<String, dynamic>? body}) async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getString('bangumi_api_url')?.trim();
    final hosts = <String>[
      if (custom != null && custom.isNotEmpty) custom.replaceAll(RegExp(r'/$'), ''),
      ..._mirrorHosts,
    ].toSet();

    Object? lastError;
    for (final host in hosts) {
      try {
        final url = Uri.parse('$host$path');
        final accessToken = await readAccessToken();
        final authHeaders = {
          ..._headers,
          if (host == defaultBaseUrl && accessToken != null && accessToken.isNotEmpty)
            'Authorization': 'Bearer $accessToken',
        };
        final request = isPost
            ? http.post(
                url,
                headers: {...authHeaders, 'Content-Type': 'application/json'},
                body: jsonEncode(body),
              )
            : http.get(url, headers: authHeaders);
        final response = await request.timeout(const Duration(seconds: 6));
        if (response.statusCode != 200) {
          lastError = 'HTTP ${response.statusCode} from $host';
          continue;
        }
        _fastestHost = host;
        return jsonDecode(utf8.decode(response.bodyBytes));
      } catch (error) {
        lastError = error;
      }
    }
    _fastestHost = null;
    throw Exception('Bangumi 官方及镜像均不可用：$lastError');
  }

  static const _aniListEndpoint = 'https://graphql.anilist.co';
  static const _calendarCacheKey = 'catalog_calendar_cache_v2';
  static const _popularCacheKey = 'catalog_popular_cache_v2';

  Future<Map<String, dynamic>> _aniListQuery(
    String query,
    Map<String, dynamic> variables,
  ) async {
    final response = await http.post(
      Uri.parse(_aniListEndpoint),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'query': query, 'variables': variables}),
    ).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('AniList HTTP ${response.statusCode}');
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (json['errors'] != null) throw Exception('AniList GraphQL returned errors');
    return (json['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  BangumiSubject _fromAniListMedia(Map<String, dynamic> media) {
    final title = media['title'] as Map<String, dynamic>? ?? {};
    final cover = media['coverImage'] as Map<String, dynamic>? ?? {};
    final start = media['startDate'] as Map<String, dynamic>? ?? {};
    final year = start['year'];
    final month = start['month'];
    final day = start['day'];
    final date = [year, month, day].where((v) => v != null).join('-');
    final score = media['averageScore'];
    final description = (media['description'] ?? '').toString()
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\\s+'), ' ')
        .trim();
    return BangumiSubject(
      id: (media['id'] as num?)?.toInt() ?? 0,
      name: (title['romaji'] ?? title['english'] ?? title['native'] ?? '').toString(),
      nameCn: (title['native'] ?? title['english'] ?? '').toString(),
      imageUrl: (cover['large'] ?? '').toString(),
      score: score is num ? score / 10.0 : 0,
      summary: description,
      rank: 0,
      ratingTotal: (media['popularity'] as num?)?.toInt() ?? 0,
      airDate: date,
      eps: (media['episodes'] as num?)?.toInt() ?? 0,
      staff: '',
      source: 'anilist',
    );
  }

  Map<String, dynamic> _subjectToCache(BangumiSubject item) => {
    'id': item.id, 'name': item.name, 'nameCn': item.nameCn,
    'imageUrl': item.imageUrl, 'score': item.score, 'summary': item.summary,
    'rank': item.rank, 'ratingTotal': item.ratingTotal, 'airDate': item.airDate,
    'eps': item.eps, 'staff': item.staff, 'source': item.source,
  };

  BangumiSubject _subjectFromCache(Map<String, dynamic> json) => BangumiSubject(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    nameCn: (json['nameCn'] ?? '').toString(),
    imageUrl: (json['imageUrl'] ?? '').toString(),
    score: (json['score'] as num?)?.toDouble() ?? 0,
    summary: (json['summary'] ?? '').toString(),
    rank: (json['rank'] as num?)?.toInt() ?? 0,
    ratingTotal: (json['ratingTotal'] as num?)?.toInt() ?? 0,
    airDate: (json['airDate'] ?? '').toString(),
    eps: (json['eps'] as num?)?.toInt() ?? 0,
    staff: (json['staff'] ?? '').toString(),
    source: (json['source'] ?? 'bangumi').toString(),
  );

  Future<void> _saveSubjectsCache(String key, List<BangumiSubject> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(items.map(_subjectToCache).toList()));
  }

  Future<List<BangumiSubject>> _readSubjectsCache(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(_subjectFromCache)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<BangumiCalendarDay>> _fetchDandanplayCalendar() async {
    final data = await DandanplayService().fetchJson('/api/v2/bangumi/shin');
    final rawItems = (data['bangumiList'] as List?) ?? [];
    if (rawItems.isEmpty) throw Exception('弹弹play新番列表为空');
    final grouped = List.generate(7, (_) => <BangumiSubject>[]);
    for (final raw in rawItems) {
      if (raw is! Map<String, dynamic>) continue;
      final id = (raw['animeId'] as num?)?.toInt();
      if (id == null) continue;
      final airDay = (raw['airDay'] as num?)?.toInt() ?? 0; // 0=周日, 1=周一
      final index = airDay == 0 ? 6 : (airDay - 1).clamp(0, 6).toInt();
      final title = (raw['animeTitle'] ?? '').toString();
      if (title.isEmpty) continue;
      grouped[index].add(BangumiSubject(
        id: id,
        name: title,
        nameCn: title,
        imageUrl: (raw['imageUrl'] ?? '').toString(),
        score: 0,
        summary: '',
        rank: 0,
        eps: 0,
        airDate: '每周更新',
        source: 'dandanplay',
      ));
    }
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return List.generate(7, (i) => BangumiCalendarDay(
      weekdayId: i + 1, weekdayCn: weekdays[i], items: grouped[i],
    ));
  }

  Future<List<BangumiSubject>> _fetchDandanplayPopular() async {
    final data = await DandanplayService().fetchJson(
      '/api/v2/trending/all/hot/week',
      queryParameters: {'limit': '20', 'filterAdultContent': 'true'},
    );
    final rawItems = (data['bangumiList'] as List?) ?? [];
    return rawItems.whereType<Map<String, dynamic>>().map((raw) {
      return BangumiSubject(
        id: (raw['animeId'] as num?)?.toInt() ?? 0,
        name: (raw['animeTitle'] ?? '').toString(),
        nameCn: (raw['animeTitle'] ?? '').toString(),
        imageUrl: (raw['imageUrl'] ?? '').toString(),
        score: (raw['rating'] as num?)?.toDouble() ?? 0,
        summary: '',
        rank: (raw['rank'] as num?)?.toInt() ?? 0,
        eps: (raw['episodeTotal'] as num?)?.toInt() ?? 0,
        airDate: (raw['startDate'] ?? '').toString(),
        source: 'dandanplay',
      );
    }).where((item) => item.id > 0 && item.name.isNotEmpty).toList();
  }

  Future<List<BangumiCalendarDay>> _fetchBilibiliCalendar() async {
    final uri = Uri.parse(
      'https://api.bilibili.com/pgc/web/timeline/v2?season_type=1&day_before=6&day_after=0',
    );
    final response = await http.get(uri, headers: {
      ..._headers,
      'Referer': 'https://www.bilibili.com/',
    }).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) throw Exception('Bilibili HTTP ${response.statusCode}');
    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (json['code'] != 0) throw Exception('Bilibili timeline API error: ${json['message']}');
    final result = json['result'] as Map<String, dynamic>? ?? {};
    final timeline = (result['timeline'] as List?) ?? [];
    if (timeline.isEmpty) throw Exception('Bilibili timeline returned no entries');
    final grouped = List.generate(7, (_) => <BangumiSubject>[]);
    for (final rawDay in timeline) {
      if (rawDay is! Map<String, dynamic>) continue;
      final dateText = (rawDay['date'] ?? '').toString();
      final parsedDate = DateTime.tryParse(dateText);
      final dayIndex = parsedDate != null
          ? parsedDate.weekday - 1
          : (((rawDay['day_of_week'] as num?)?.toInt() ?? 1) - 1).clamp(0, 6).toInt();
      final episodes = (rawDay['episodes'] as List?) ?? (rawDay['items'] as List?) ?? [];
      for (final rawItem in episodes) {
        if (rawItem is! Map<String, dynamic>) continue;
        final id = (rawItem['season_id'] ?? rawItem['id']) as num?;
        if (id == null) continue;
        final title = (rawItem['title'] ?? rawItem['season_title'] ?? '').toString();
        if (title.isEmpty) continue;
        grouped[dayIndex].add(BangumiSubject(
          id: id.toInt(),
          name: title,
          nameCn: title,
          imageUrl: (rawItem['cover'] ?? rawItem['square_cover'] ?? '').toString(),
          score: 0,
          summary: '',
          rank: 0,
          airDate: (rawItem['pub_index'] ?? rawItem['pub_time'] ?? dateText).toString(),
          eps: (rawItem['total_count'] as num?)?.toInt() ?? 0,
          source: 'bilibili',
        ));
      }
    }
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return List.generate(7, (i) => BangumiCalendarDay(
      weekdayId: i + 1, weekdayCn: weekdays[i], items: grouped[i],
    ));
  }

  Future<List<BangumiCalendarDay>> _fetchAniListCalendar() async {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch ~/ 1000;
    final to = from + const Duration(days: 7).inSeconds;
    const query = r'''
      query ($from: Int!, $to: Int!) {
        Page(page: 1, perPage: 100) {
          airingSchedules(airingAt_greater: $from, airingAt_lesser: $to, sort: TIME) {
            airingAt episode
            media {
              id title { romaji english native }
              coverImage { large } averageScore popularity description(asHtml: false)
              episodes startDate { year month day }
            }
          }
        }
      }
    ''';
    final data = await _aniListQuery(query, {'from': from, 'to': to});
    final schedules = ((data['Page'] as Map?)?['airingSchedules'] as List?) ?? [];
    final grouped = List.generate(7, (_) => <BangumiSubject>[]);
    for (final raw in schedules) {
      if (raw is! Map<String, dynamic>) continue;
      final media = raw['media'];
      if (media is! Map<String, dynamic>) continue;
      final airingAt = (raw['airingAt'] as num?)?.toInt();
      if (airingAt == null) continue;
      final localDate = DateTime.fromMillisecondsSinceEpoch(airingAt * 1000).toLocal();
      final index = localDate.weekday - 1;
      if (index < 0 || index > 6) continue;
      final subject = _fromAniListMedia(media);
      grouped[index].add(BangumiSubject(
        id: subject.id, name: subject.name, nameCn: subject.nameCn,
        imageUrl: subject.imageUrl, score: subject.score, summary: subject.summary,
        rank: subject.rank, ratingTotal: subject.ratingTotal,
        airDate: '${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')} · 第${raw['episode'] ?? '?'}话',
        eps: subject.eps, staff: subject.staff,
      ));
    }
    const weekdays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return List.generate(7, (i) => BangumiCalendarDay(
      weekdayId: i + 1, weekdayCn: weekdays[i], items: grouped[i],
    ));
  }

  Future<List<BangumiSubject>> _fetchAniListPopular() async {
    final now = DateTime.now();
    final season = now.month <= 3 ? 'WINTER' : now.month <= 6 ? 'SPRING' : now.month <= 9 ? 'SUMMER' : 'FALL';
    const query = r'''
      query ($season: MediaSeason!, $year: Int!) {
        Page(page: 1, perPage: 30) {
          media(type: ANIME, season: $season, seasonYear: $year, sort: [POPULARITY_DESC]) {
            id title { romaji english native }
            coverImage { large } averageScore popularity description(asHtml: false)
            episodes startDate { year month day }
          }
        }
      }
    ''';
    final data = await _aniListQuery(query, {'season': season, 'year': now.year});
    final media = ((data['Page'] as Map?)?['media'] as List?) ?? [];
    return media.whereType<Map<String, dynamic>>().map(_fromAniListMedia).toList();
  }

  // ==================== 业务接口 ====================

  Future<List<BangumiCalendarDay>> fetchCalendar() async {
    try {
      final data = await _request('/calendar');
      final List<dynamic> list = data;
      final result = <BangumiCalendarDay>[];
      for (final day in list) {
        final weekday = day['weekday'] as Map<String, dynamic>;
        final items = (day['items'] as List)
            .map((e) => BangumiSubject.fromJson(e)).toList();
        result.add(BangumiCalendarDay(
          weekdayId: weekday['id'] ?? 0,
          weekdayCn: weekday['cn'] ?? '',
          items: items,
        ));
      }
      result.sort((a, b) => a.weekdayId.compareTo(b.weekdayId));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_calendarCacheKey, jsonEncode(result.map((day) => {
        'weekdayId': day.weekdayId,
        'weekdayCn': day.weekdayCn,
        'items': day.items.map(_subjectToCache).toList(),
      }).toList()));
      return result;
    } catch (bangumiError) {
      try {
        final fallback = await _fetchDandanplayCalendar();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_calendarCacheKey, jsonEncode(fallback.map((day) => {
          'weekdayId': day.weekdayId,
          'weekdayCn': day.weekdayCn,
          'items': day.items.map(_subjectToCache).toList(),
        }).toList()));
        return fallback;
      } catch (_) {}
      try {
        final fallback = await _fetchBilibiliCalendar();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_calendarCacheKey, jsonEncode(fallback.map((day) => {
          'weekdayId': day.weekdayId,
          'weekdayCn': day.weekdayCn,
          'items': day.items.map(_subjectToCache).toList(),
        }).toList()));
        return fallback;
      } catch (_) {}
      try {
        final fallback = await _fetchAniListCalendar();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_calendarCacheKey, jsonEncode(fallback.map((day) => {
          'weekdayId': day.weekdayId,
          'weekdayCn': day.weekdayCn,
          'items': day.items.map(_subjectToCache).toList(),
        }).toList()));
        return fallback;
      } catch (_) {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_calendarCacheKey);
        if (raw != null) {
          try {
            final list = jsonDecode(raw) as List;
            return list.map((day) => BangumiCalendarDay(
              weekdayId: day['weekdayId'] as int,
              weekdayCn: day['weekdayCn'] as String,
              items: (day['items'] as List).map((e) =>
                _subjectFromCache(Map<String, dynamic>.from(e))).toList(),
            )).toList();
          } catch (_) {}
        }
        throw Exception('Bangumi、AniList 和本地缓存均不可用：$bangumiError');
      }
    }
  }

  Future<List<BangumiSubject>> fetchPopular() async {
    try {
      final data = await _request(
        '/v0/search/subjects?limit=20&offset=0',
        isPost: true,
        body: {"sort": "rank", "filter": {"type": [2]}},
      );
      final items = (data['data'] as List)
          .map((e) => BangumiSubject.fromJson(e)).toList();
      await _saveSubjectsCache(_popularCacheKey, items);
      return items;
    } catch (bangumiError) {
      try {
        final items = await _fetchDandanplayPopular();
        await _saveSubjectsCache(_popularCacheKey, items);
        return items;
      } catch (_) {}
      try {
        final items = await _fetchAniListPopular();
        await _saveSubjectsCache(_popularCacheKey, items);
        return items;
      } catch (_) {
        final cached = await _readSubjectsCache(_popularCacheKey);
        if (cached.isNotEmpty) return cached;
        throw Exception('Bangumi、AniList 和本地缓存均不可用：$bangumiError');
      }
    }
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

  Future<BangumiSubject?> _fetchAniListDetail(int id) async {
    const query = r'''
      query ($id: Int!) {
        Media(id: $id, type: ANIME) {
          id title { romaji english native }
          coverImage { large } averageScore popularity description(asHtml: false)
          episodes startDate { year month day }
        }
      }
    ''';
    final data = await _aniListQuery(query, {'id': id});
    final media = data['Media'];
    return media is Map<String, dynamic> ? _fromAniListMedia(media) : null;
  }

  Future<BangumiSubject> fetchSubjectDetail(int id, {String source = 'bangumi'}) async {
    if (source == 'anilist') {
      final subject = await _fetchAniListDetail(id);
      if (subject != null) return subject;
      throw Exception('AniList 未找到番剧详情');
    }
    if (source == 'dandanplay') {
      final json = await DandanplayService().fetchJson('/api/v2/bangumi/$id');
      final data = json['bangumi'] as Map<String, dynamic>? ?? {};
      return BangumiSubject(
        id: id,
        name: (data['animeTitle'] ?? '').toString(),
        nameCn: (data['animeTitle'] ?? '').toString(),
        imageUrl: (data['imageUrl'] ?? '').toString(),
        score: (data['rating'] as num?)?.toDouble() ?? 0,
        summary: (data['intro'] ?? '').toString(),
        rank: 0,
        eps: (data['episodeCount'] as num?)?.toInt() ?? 0,
        airDate: (data['startDate'] ?? '').toString(),
        staff: '',
        source: 'dandanplay',
      );
    }
    if (source == 'bilibili') {
      final response = await http.get(
        Uri.parse('https://api.bilibili.com/pgc/view/web/season?season_id=$id'),
        headers: {..._headers, 'Referer': 'https://www.bilibili.com/'},
      ).timeout(const Duration(seconds: 8));
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode != 200 || json['code'] != 0) {
        throw Exception('Bilibili 番剧详情暂时不可用');
      }
      final data = json['result'] as Map<String, dynamic>? ?? {};
      return BangumiSubject(
        id: id,
        name: (data['title'] ?? '').toString(),
        nameCn: (data['title'] ?? '').toString(),
        imageUrl: (data['cover'] ?? '').toString(),
        score: 0,
        summary: (data['evaluate'] ?? '').toString(),
        rank: 0,
        eps: (data['total'] as num?)?.toInt() ?? 0,
        airDate: (data['publish']?['pub_time'] ?? '').toString(),
        staff: (data['staff'] ?? '').toString(),
        source: 'bilibili',
      );
    }
    try {
      final data = await _request('/v0/subjects/$id');
      return BangumiSubject.fromJson(data);
    } catch (bangumiError) {
      try {
        final subject = await _fetchAniListDetail(id);
        if (subject != null) return subject;
      } catch (_) {}
      throw Exception('无法获取番剧详情：$bangumiError');
    }
  }
}
