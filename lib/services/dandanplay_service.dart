import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'danmaku_provider.dart';

class DandanplayService {
  static const _base = 'https://api.dandanplay.net';
  static const _appIdKey = 'dandanplay_app_id';
  static const _appSecretKey = 'dandanplay_app_secret';
  static const _secure = FlutterSecureStorage();

  Future<void> saveCredentials({required String appId, required String appSecret}) async {
    await _secure.write(key: _appIdKey, value: appId.trim());
    await _secure.write(key: _appSecretKey, value: appSecret.trim());
  }

  Future<(String, String)> readCredentials() async {
    final appId = await _secure.read(key: _appIdKey) ?? '';
    final secret = await _secure.read(key: _appSecretKey) ?? '';
    return (appId, secret);
  }

  Future<void> clearCredentials() async {
    await _secure.delete(key: _appIdKey);
    await _secure.delete(key: _appSecretKey);
  }

  Map<String, String> _signedHeaders(String appId, String secret, String path) {
    // Official API v2 accepts X-AppId + X-AppSecret client credentials.
    // Credentials are sent only to api.dandanplay.net over HTTPS; redirects
    // to the comment CDN are followed without forwarding these headers.
    return {
      'X-AppId': appId,
      'X-AppSecret': secret,
      'Accept': 'application/json',
      'User-Agent': 'AnimePlayer/1.0',
    };
  }

  Future<http.Response> _getApiResponse(
    Uri uri,
    Map<String, String> headers,
  ) async {
    final client = http.Client();
    try {
      final request = http.Request('GET', uri)
        ..headers.addAll(headers)
        ..followRedirects = false;
      final streamed = await client.send(request).timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(streamed);
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> fetchJson(
    String path, {
    Map<String, String> queryParameters = const {},
  }) async {
    final (appId, secret) = await readCredentials();
    final headers = appId.isNotEmpty && secret.isNotEmpty
        ? _signedHeaders(appId, secret, path)
        : const {'Accept': 'application/json', 'User-Agent': 'AnimePlayer/1.0'};
    final uri = Uri.parse('$_base$path').replace(queryParameters: queryParameters);
    final response = await _getApiResponse(uri, headers);
    if (response.statusCode != 200) {
      throw Exception('弹弹play HTTP ${response.statusCode}');
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map<String, dynamic> || json['success'] == false) {
      throw Exception((json is Map ? json['errorMessage'] : null) ?? '弹弹play返回数据格式无效');
    }
    return json;
  }

  Future<List<DanmakuItem>> fetchForEpisode({
    required String animeTitle,
    required int episodeNumber,
  }) async {
    final (appId, secret) = await readCredentials();
    if (appId.isEmpty || secret.isEmpty || animeTitle.trim().length < 2 || episodeNumber <= 0) {
      return [];
    }

    const searchPath = '/api/v2/search/episodes';
    final searchUri = Uri.parse('$_base$searchPath').replace(queryParameters: {
      'anime': animeTitle,
      'episode': episodeNumber.toString(),
      'v2': 'true',
    });
    final searchResponse = await _getApiResponse(
      searchUri,
      _signedHeaders(appId, secret, searchPath),
    );
    if (searchResponse.statusCode != 200) {
      throw Exception('弹弹play搜索失败：HTTP ${searchResponse.statusCode}');
    }
    final searchJson = jsonDecode(utf8.decode(searchResponse.bodyBytes)) as Map<String, dynamic>;
    if (searchJson['success'] == false) {
      throw Exception((searchJson['errorMessage'] ?? '弹弹play搜索失败').toString());
    }
    final animes = (searchJson['animes'] as List?) ?? [];
    int? episodeId;
    for (final anime in animes) {
      if (anime is! Map<String, dynamic>) continue;
      final episodes = (anime['episodes'] as List?) ?? [];
      for (final episode in episodes) {
        if (episode is! Map<String, dynamic>) continue;
        final id = (episode['episodeId'] as num?)?.toInt();
        if (id != null) {
          episodeId = id;
          break;
        }
      }
      if (episodeId != null) break;
    }
    if (episodeId == null) return [];

    final commentPath = '/api/v2/comment/$episodeId';
    final commentUri = Uri.parse('$_base$commentPath').replace(queryParameters: {
      'withRelated': 'true',
      'chConvert': '1',
    });
    final client = http.Client();
    late http.Response commentResponse;
    try {
      final request = http.Request('GET', commentUri)
        ..headers.addAll(_signedHeaders(appId, secret, commentPath))
        ..followRedirects = false;
      final streamed = await client.send(request).timeout(const Duration(seconds: 20));
      commentResponse = await http.Response.fromStream(streamed);
    } finally {
      client.close();
    }
    http.Response finalResponse = commentResponse;
    if (commentResponse.statusCode == 302) {
      final location = commentResponse.headers['location'];
      if (location == null || location.isEmpty) throw Exception('弹幕服务器未返回下载地址');
      // The signed AppId headers are intentionally not forwarded to the CDN redirect.
      finalResponse = await http.get(Uri.parse(location))
          .timeout(const Duration(seconds: 20));
    }
    if (finalResponse.statusCode != 200) {
      throw Exception('弹幕下载失败：HTTP ${finalResponse.statusCode}');
    }
    final json = jsonDecode(utf8.decode(finalResponse.bodyBytes)) as Map<String, dynamic>;
    final comments = (json['comments'] as List?) ?? [];
    final result = <DanmakuItem>[];
    for (final raw in comments) {
      if (raw is! Map<String, dynamic>) continue;
      final text = (raw['m'] ?? '').toString();
      final parts = (raw['p'] ?? '').toString().split(',');
      if (text.isEmpty || parts.isEmpty) continue;
      final time = double.tryParse(parts[0]) ?? 0;
      final mode = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
      final color = parts.length > 2 ? int.tryParse(parts[2]) ?? 0xFFFFFF : 0xFFFFFF;
      if (time < 0) continue;
      result.add(DanmakuItem(
        time: time,
        text: text,
        color: color,
        type: mode == 4 ? 2 : mode == 5 ? 1 : 0,
      ));
    }
    result.sort((a, b) => a.time.compareTo(b.time));
    return result;
  }
}
