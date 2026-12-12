import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart' as xml;
import 'danmaku_provider.dart';

/// Per-video danmaku download/cache/import. Uses only one user-requested episode
/// at a time and stores a sidecar JSON file beside the offline video.
class DanmakuService {
  static const _api = 'https://api.dandanplay.net/api/v2';

  Future<List<DanmakuItem>> loadOrDownloadForLocalVideo(
    String videoPath, {
    String? animeTitle,
    String? episodeTitle,
    bool forceDownload = false,
  }) async {
    final video = File(videoPath);
    if (!await video.exists()) throw FileSystemException('视频文件不存在', videoPath);
    final cache = File(videoPath + '.danmaku.json');
    if (!forceDownload && await cache.exists()) {
      final cached = _decodeJson(await cache.readAsString());
      if (cached.isNotEmpty) return cached;
    }

    var episodeId = await _matchByFile(video);
    final title = (animeTitle ?? '').trim();
    final episode = (episodeTitle ?? '').trim();
    if (episodeId == null) {
      final fallbackTitle = title.isNotEmpty && title != '本地视频'
          ? title : _fileTitle(video);
      episodeId = await _searchEpisodeId(fallbackTitle, episode.isNotEmpty ? episode : _fileTitle(video));
    }
    if (episodeId == null) {
      throw Exception('弹弹play未匹配到本视频对应的剧集。可尝试修改视频文件名或导入本地 XML 弹幕。');
    }

    final items = await _fetchComments(episodeId);
    if (items.isEmpty) throw Exception('已匹配到弹幕库，但该集暂无可用弹幕');
    await cache.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
    return items;
  }

  Future<List<DanmakuItem>> importFile(String videoPath, String danmakuPath) async {
    final content = await File(danmakuPath).readAsString();
    final lower = danmakuPath.toLowerCase();
    final items = lower.endsWith('.xml')
        ? _decodeBilibiliXml(content)
        : _decodeJson(content);
    if (items.isEmpty) throw const FormatException('没有解析到弹幕内容');
    await File(videoPath + '.danmaku.json')
        .writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
    return items;
  }

  Future<int?> _matchByFile(File video) async {
    final name = _fileTitle(video);
    final bytes = await video.openRead(0, 16 * 1024 * 1024)
        .fold<List<int>>(<int>[], (all, part) => all..addAll(part));
    final hash = md5.convert(bytes).toString();
    final response = await http.post(
      Uri.parse('$_api/match'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'fileName': name,
        'fileHash': hash,
        'fileSize': await video.length(),
        'matchMode': 'hashAndFileName',
      }),
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final matches = data is Map ? data['matches'] : null;
    if (matches is! List || matches.isEmpty) return null;
    final id = matches.first is Map ? matches.first['episodeId'] : null;
    return id is num ? id.toInt() : int.tryParse(id?.toString() ?? '');
  }

  Future<int?> _searchEpisodeId(String anime, String episodeTitle) async {
    if (anime.trim().length < 2) return null;
    final number = RegExp(r'([0-9]{1,3})').firstMatch(episodeTitle)?.group(1);
    final query = <String, String>{'anime': anime.trim(), 'v2': 'true'};
    if (number != null) query['episode'] = number;
    final uri = Uri.https('api.dandanplay.net', '/api/v2/search/episodes', query);
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return null;
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final animes = data is Map ? data['animes'] : null;
    if (animes is! List) return null;
    for (final animeResult in animes) {
      if (animeResult is! Map || animeResult['episodes'] is! List) continue;
      final episodes = animeResult['episodes'] as List;
      if (episodes.isEmpty) continue;
      final selected = number == null ? episodes.first : episodes.firstWhere(
        (e) => e is Map && (e['episodeTitle'] ?? '').toString().contains(number),
        orElse: () => episodes.first,
      );
      if (selected is Map && selected['episodeId'] is num) {
        return (selected['episodeId'] as num).toInt();
      }
    }
    return null;
  }

  Future<List<DanmakuItem>> _fetchComments(int episodeId) async {
    final uri = Uri.https('api.dandanplay.net', '/api/v2/comment/$episodeId',
        {'withRelated': 'true'});
    final response = await http.get(uri).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('弹幕下载失败：HTTP ' + response.statusCode.toString());
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (body.trimLeft().startsWith('<')) return _decodeBilibiliXml(body);
    final data = jsonDecode(body);
    final comments = data is Map ? data['comments'] : null;
    if (comments is! List) return [];
    final items = <DanmakuItem>[];
    for (final comment in comments) {
      if (comment is! Map) continue;
      final p = (comment['p'] ?? '').toString().split(',');
      if (p.isEmpty) continue;
      final time = double.tryParse(p[0]) ?? 0;
      final mode = p.length > 1 ? int.tryParse(p[1]) ?? 1 : 1;
      final color = p.length > 2 ? int.tryParse(p[2]) ?? 0xFFFFFF : 0xFFFFFF;
      final text = (comment['m'] ?? '').toString().trim();
      if (text.isEmpty) continue;
      items.add(DanmakuItem(time: time, text: text, color: color,
          type: mode == 5 ? 1 : (mode == 4 ? 2 : 0)));
    }
    items.sort((a, b) => a.time.compareTo(b.time));
    return items;
  }

  List<DanmakuItem> _decodeBilibiliXml(String content) {
    final document = xml.XmlDocument.parse(content);
    final items = <DanmakuItem>[];
    for (final element in document.findAllElements('d')) {
      final parts = (element.getAttribute('p') ?? '').split(',');
      if (parts.length < 3) continue;
      final time = double.tryParse(parts[0]) ?? 0;
      final mode = int.tryParse(parts[1]) ?? 1;
      final color = int.tryParse(parts[2]) ?? 0xFFFFFF;
      final text = element.innerText.trim();
      if (text.isEmpty) continue;
      items.add(DanmakuItem(time: time, text: text, color: color,
          type: mode == 5 ? 1 : (mode == 4 ? 2 : 0)));
    }
    items.sort((a, b) => a.time.compareTo(b.time));
    return items;
  }

  List<DanmakuItem> _decodeJson(String content) {
    final decoded = jsonDecode(content);
    final list = decoded is List ? decoded :
        (decoded is Map && decoded['items'] is List ? decoded['items'] as List : const []);
    return list.whereType<Map>()
        .map((e) => DanmakuItem.fromJson(Map<String, dynamic>.from(e))).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  String _fileTitle(File file) {
    final name = file.uri.pathSegments.isEmpty ? file.path : file.uri.pathSegments.last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }
}
