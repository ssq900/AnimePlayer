import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'danmaku_provider.dart';
import 'hls_mp4_service.dart';
import 'dandanplay_service.dart';
import '../utils/episode_sort.dart';

class OfflineCacheEntry {
  final String id;
  final String animeTitle;
  final String episodeTitle;
  final String filePath;
  final String danmakuPath;
  final int createdAt;
  final int bytes;

  const OfflineCacheEntry({
    required this.id,
    required this.animeTitle,
    required this.episodeTitle,
    required this.filePath,
    required this.danmakuPath,
    required this.createdAt,
    required this.bytes,
  });

  Map<String, dynamic> toJson() => {
    'id': id, 'animeTitle': animeTitle, 'episodeTitle': episodeTitle,
    'filePath': filePath, 'danmakuPath': danmakuPath,
    'createdAt': createdAt, 'bytes': bytes,
  };

  factory OfflineCacheEntry.fromJson(Map<String, dynamic> json) => OfflineCacheEntry(
    id: json['id'] as String,
    animeTitle: (json['animeTitle'] ?? '').toString(),
    episodeTitle: (json['episodeTitle'] ?? '').toString(),
    filePath: json['filePath'] as String,
    danmakuPath: (json['danmakuPath'] ?? '').toString(),
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    bytes: (json['bytes'] as num?)?.toInt() ?? 0,
  );
}

typedef OfflineProgress = void Function(double progress, String message);

class OfflineCacheService {
  static const _indexKey = 'offline_cache_entries_v1';

  Future<Directory> _root() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/offline_cache');
    await directory.create(recursive: true);
    return directory;
  }

  Future<List<OfflineCacheEntry>> loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_indexKey);
    if (raw == null) return [];
    try {
      final entries = (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(OfflineCacheEntry.fromJson)
          .where((entry) => File(entry.filePath).existsSync())
          .toList();
      entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return entries;
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveEntries(List<OfflineCacheEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_indexKey, jsonEncode(entries.map((e) => e.toJson()).toList()));
  }

  Future<OfflineCacheEntry> cacheMedia({
    required String url,
    required String animeTitle,
    required String episodeTitle,
    Map<String, String> headers = const {},
    List<DanmakuItem> danmakus = const [],
    OfflineProgress? onProgress,
  }) async {
    final danmakuFuture = () async {
      if (danmakus.isNotEmpty) return danmakus;
      final episode = EpisodeSort.parse(episodeTitle).episodeNumber;
      if (episode == null || episode <= 0 || animeTitle.trim().length < 2) {
        return <DanmakuItem>[];
      }
      try {
        return await DandanplayService().fetchForEpisode(
          animeTitle: animeTitle,
          episodeNumber: episode,
        );
      } catch (_) {
        return <DanmakuItem>[];
      }
    }();

    final root = await _root();
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final safeTitle = _safeName('${animeTitle}_${episodeTitle}');
    final taskDir = Directory('${root.path}/$id');
    await taskDir.create(recursive: true);
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) {
      throw ArgumentError('无效的视频地址');
    }

    String videoPath;
    if (uri.path.toLowerCase().endsWith('.m3u8')) {
      videoPath = await HlsMp4Service().convert(
        url: url,
        fileName: '$safeTitle.mp4',
        headers: headers,
        outputDirectory: taskDir.path,
        onProgress: onProgress,
      );
    } else {
      videoPath = '${taskDir.path}/$safeTitle${_extension(uri.path)}';
      final client = http.Client();
      try {
        var currentUri = uri;
        var safeHeaders = await HlsMp4Service().safeHeadersForPlayback(url, headers);
        http.StreamedResponse? response;
        for (var redirect = 0; redirect <= 5; redirect++) {
          final request = http.Request('GET', currentUri)
            ..headers.addAll(safeHeaders)
            ..followRedirects = false;
          response = await client.send(request).timeout(const Duration(seconds: 30));
          if (response.statusCode < 300 || response.statusCode >= 400) break;
          final location = response.headers['location'];
          if (location == null || location.isEmpty) break;
          final nextUri = currentUri.resolve(location);
          if (!_sameOrigin(currentUri, nextUri)) {
            safeHeaders = _withoutCredentials(safeHeaders);
          }
          currentUri = nextUri;
        }
        if (response == null || response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException('HTTP ${response?.statusCode ?? 'unknown'}');
        }
        final total = response.contentLength ?? 0;
        var received = 0;
        final sink = File(videoPath).openWrite();
        try {
          await for (final chunk in response.stream) {
            sink.add(chunk);
            received += chunk.length;
            onProgress?.call(
              total > 0 ? received / total : 0,
              total > 0 ? '${(received / total * 100).toStringAsFixed(1)}%' : '已接收 ${received ~/ 1024} KB',
            );
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
      } finally {
        client.close();
      }
    }

    final danmakuPath = '${taskDir.path}/danmaku.json';
    final resolvedDanmakus = await danmakuFuture;
    await File(danmakuPath).writeAsString(jsonEncode(resolvedDanmakus.map((item) => item.toJson()).toList()));
    final videoFile = File(videoPath);
    final entry = OfflineCacheEntry(
      id: id,
      animeTitle: animeTitle,
      episodeTitle: episodeTitle,
      filePath: videoPath,
      danmakuPath: danmakuPath,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      bytes: await videoFile.length(),
    );
    final entries = await loadEntries();
    entries.insert(0, entry);
    await _saveEntries(entries);
    return entry;
  }

  Future<List<DanmakuItem>> loadDanmakus(OfflineCacheEntry entry) async {
    try {
      final file = File(entry.danmakuPath);
      if (!await file.exists()) return [];
      final raw = jsonDecode(await file.readAsString()) as List;
      return raw.whereType<Map<String, dynamic>>().map(DanmakuItem.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> delete(OfflineCacheEntry entry) async {
    final file = File(entry.filePath);
    final directory = file.parent;
    if (await directory.exists()) await directory.delete(recursive: true);
    final entries = await loadEntries();
    entries.removeWhere((item) => item.id == entry.id);
    await _saveEntries(entries);
  }

  Map<String, String> _withoutCredentials(Map<String, String> headers) =>
      Map.fromEntries(headers.entries.where((entry) =>
          entry.key.toLowerCase() != 'cookie' &&
          entry.key.toLowerCase() != 'authorization'));

  bool _sameOrigin(Uri a, Uri b) =>
      a.scheme == b.scheme && a.host == b.host && a.port == b.port;

  String _safeName(String value) {
    final name = value.replaceAll(RegExp(r'[\\/:*?"<>|\\x00-\\x1F]'), '_').trim();
    return name.isEmpty ? 'offline_video' : name;
  }

  String _extension(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || path.length - dot > 8) return '.mp4';
    return path.substring(dot);
  }
}
