import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_https/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_https/return_code.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

typedef HlsProgressCallback = void Function(double progress, String detail);

/// Converts an HLS stream to an MP4 container without re-encoding.
/// Video/audio codecs are copied when the MP4 muxer supports them.
class HlsMp4Service {
  int? _activeSessionId;
  bool _cancelRequested = false;

  Future<String> convert({
    required String url,
    required String fileName,
    Map<String, String> headers = const {},
    HlsProgressCallback? onProgress,
    String? outputDirectory,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw ArgumentError('无效的 HLS 地址');
    }
    if (!uri.path.toLowerCase().endsWith('.m3u8')) {
      throw ArgumentError('当前资源不是 M3U8 播放列表');
    }

    _cancelRequested = false;
    final directory = await getApplicationDocumentsDirectory();
    final downloadDirectory = Directory(outputDirectory ?? '${directory.path}/downloads');
    await downloadDirectory.create(recursive: true);
    final safeName = _safeFileName(fileName);
    final output = '${downloadDirectory.path}/$safeName';
    final outputFile = File(output);
    if (await outputFile.exists()) await outputFile.delete();

    final safeHeaders = await _headersSafeForPlaylist(uri, headers);
    final totalSeconds = await _estimatePlaylistDuration(uri, safeHeaders);
    final headerBlock = safeHeaders.entries
        .where((entry) => entry.key.toLowerCase() != 'host' &&
            entry.key.toLowerCase() != 'content-length')
        .map((entry) => '${entry.key}: ${entry.value}\r\n')
        .join();
    final headerArgs = headerBlock.isEmpty
        ? ''
        : '-headers ${_quote(headerBlock)} ';
    final command = '$headerArgs-i ${_quote(url)} -map 0:v? -map 0:a? '
        '-c copy -movflags +faststart -y ${_quote(output)}';

    final completed = Completer<String>();
    var fallbackAttempted = false;

    Future<void> startCompatibilityTranscode() async {
      fallbackAttempted = true;
      onProgress?.call(0.02, '源编码无法直接封装，正在尝试兼容性转码…');
      final partial = File(output);
      if (await partial.exists()) await partial.delete();
      final transcodeCommand = headerArgs + '-i ' + _quote(url) +
          ' -map 0:v? -map 0:a? -c:v mpeg4 -q:v 4 -pix_fmt yuv420p ' +
          '-c:a aac -b:a 128k -movflags +faststart -y ' + _quote(output);
      final fallbackSession = await FFmpegKit.executeAsync(
        transcodeCommand,
        (fallback) async {
          final code = await fallback.getReturnCode();
          if (_cancelRequested || ReturnCode.isCancel(code)) {
            if (!completed.isCompleted) {
              completed.completeError(StateError('下载已取消'));
            }
            return;
          }
          final file = File(output);
          if (ReturnCode.isSuccess(code) &&
              await file.exists() &&
              await file.length() > 0) {
            onProgress?.call(1, '兼容性转码完成');
            if (!completed.isCompleted) completed.complete(output);
            return;
          }
          final logs = await fallback.getOutput() ?? '';
          final detail = logs.isEmpty
              ? '源视频可能使用 DRM 加密或不受支持的编码'
              : logs.substring(logs.length > 1200 ? logs.length - 1200 : 0);
          if (!completed.isCompleted) {
            completed.completeError(StateError('M3U8 兼容性转码失败：' + detail));
          }
        },
        null,
        (statistics) {
          final elapsed = statistics.getTime() / 1000.0;
          final fraction = totalSeconds > 0
              ? (elapsed / totalSeconds).clamp(0.0, 0.99).toDouble()
              : 0.0;
          onProgress?.call(fraction, '正在转码：' + elapsed.toStringAsFixed(0) + ' 秒');
        },
      );
      _activeSessionId = await fallbackSession.getSessionId();
    }

    final session = await FFmpegKit.executeAsync(
      command,
      (session) async {
        final returnCode = await session.getReturnCode();
        if (_cancelRequested || ReturnCode.isCancel(returnCode)) {
          if (!completed.isCompleted) completed.completeError(StateError('下载已取消'));
          return;
        }
        if (ReturnCode.isSuccess(returnCode)) {
          final file = File(output);
          if (await file.exists() && await file.length() > 0) {
            onProgress?.call(1, '封装完成');
            if (!completed.isCompleted) completed.complete(output);
          } else if (!completed.isCompleted) {
            completed.completeError(StateError('转换结束但 MP4 文件为空'));
          }
        } else if (!fallbackAttempted) {
          await startCompatibilityTranscode();
        } else {
          final logs = await session.getOutput() ?? '';
          if (!completed.isCompleted) {
            completed.completeError(StateError(
              'M3U8 转 MP4 失败：' +
                  (logs.isEmpty
                      ? '媒体流可能受 DRM 保护或编码不兼容'
                      : logs.substring(logs.length > 1200 ? logs.length - 1200 : 0)),
            ));
          }
        }
      },
      null,
      (statistics) {
        final elapsed = statistics.getTime() / 1000.0;
        final fraction = totalSeconds > 0
            ? (elapsed / totalSeconds).clamp(0.0, 0.99).toDouble()
            : 0.0;
        onProgress?.call(fraction, '正在封装：' + elapsed.toStringAsFixed(0) + ' 秒');
      },
    );
    _activeSessionId = await session.getSessionId();
    return completed.future.whenComplete(() {
      _activeSessionId = null;
    });
  }

  Future<String> captureFrame({
    required String mediaUrl,
    required Duration position,
    Map<String, String> headers = const {},
  }) async {
    final directory = await getApplicationDocumentsDirectory();
    final screenshotDirectory = Directory('${directory.path}/screenshots');
    await screenshotDirectory.create(recursive: true);
    final output = '${screenshotDirectory.path}/frame_${DateTime.now().millisecondsSinceEpoch}.jpg';

    final safeHeaders = await safeHeadersForPlayback(mediaUrl, headers);
    final headerBlock = safeHeaders.entries
        .where((entry) => entry.key.toLowerCase() != 'host' &&
            entry.key.toLowerCase() != 'content-length')
        .map((entry) => '${entry.key}: ${entry.value}\\r\\n')
        .join();
    final headerArgs = headerBlock.isEmpty ? '' : '-headers ${_quote(headerBlock)} ';
    final seconds = (position.inMilliseconds / 1000).toStringAsFixed(3);
    final command = '$headerArgs-ss $seconds -i ${_quote(mediaUrl)} '
        '-frames:v 1 -q:v 2 -y ${_quote(output)}';
    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode)) {
      final logs = await session.getOutput() ?? '';
      throw StateError('截图失败：${logs.isEmpty ? '媒体源无法提取当前帧' : logs.substring(logs.length > 800 ? logs.length - 800 : 0)}');
    }
    final file = File(output);
    if (!await file.exists() || await file.length() == 0) {
      throw StateError('截图文件未生成');
    }
    return output;
  }

  Future<void> cancel() async {
    _cancelRequested = true;
    final id = _activeSessionId;
    if (id != null) await FFmpegKit.cancel(id);
  }

  /// Returns request headers safe to pass to a media engine.
  /// Cookie/Authorization are stripped when a redirect or HLS child resource
  /// crosses origin, or when origin safety cannot be established.
  Future<Map<String, String>> safeHeadersForPlayback(
    String mediaUrl,
    Map<String, String> headers,
  ) async {
    final uri = Uri.tryParse(mediaUrl);
    if (uri == null || headers.isEmpty) return headers;
    final hasCredentials = headers.keys.any((key) =>
        key.toLowerCase() == 'cookie' ||
        key.toLowerCase() == 'authorization');
    if (!hasCredentials) return headers;
    if (uri.path.toLowerCase().endsWith('.m3u8')) {
      return _headersSafeForPlaylist(uri, headers);
    }
    try {
      final result = await _requestFollowingSafeRedirects(
        uri,
        headers,
        method: 'HEAD',
      );
      if (result.$2.statusCode < 200 || result.$2.statusCode >= 400) {
        return _withoutCredentials(result.$3);
      }
      return result.$3;
    } catch (_) {
      return _withoutCredentials(headers);
    }
  }

  /// FFmpeg and libmpv may send input headers to child playlists, keys and
  /// segments. Only preserve credentials if all referenced resources are
  /// same-origin with the effective playlist URL.
  Future<Map<String, String>> _headersSafeForPlaylist(
    Uri uri,
    Map<String, String> headers,
  ) async {
    final hasCredentials = headers.keys.any((key) =>
        key.toLowerCase() == 'cookie' ||
        key.toLowerCase() == 'authorization');
    if (!hasCredentials) return headers;

    try {
      final result = await _requestFollowingSafeRedirects(uri, headers);
      final effectiveUri = result.$1;
      final response = result.$2;
      final effectiveHeaders = result.$3;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _withoutCredentials(effectiveHeaders);
      }
      final referenced = _referencedUris(effectiveUri, response.body);
      for (final child in referenced) {
        if (!_sameOrigin(effectiveUri, child)) {
          return _withoutCredentials(effectiveHeaders);
        }
      }
      final variant = referenced.firstWhere(
        (child) => child.path.toLowerCase().endsWith('.m3u8') && child != effectiveUri,
        orElse: () => effectiveUri,
      );
      if (variant != effectiveUri) {
        final childResult = await _requestFollowingSafeRedirects(variant, effectiveHeaders);
        if (!_sameOrigin(effectiveUri, childResult.$1) ||
            childResult.$2.statusCode < 200 ||
            childResult.$2.statusCode >= 300) {
          return _withoutCredentials(effectiveHeaders);
        }
        for (final child in _referencedUris(childResult.$1, childResult.$2.body)) {
          if (!_sameOrigin(effectiveUri, child)) {
            return _withoutCredentials(effectiveHeaders);
          }
        }
      }
      return effectiveHeaders;
    } catch (_) {
      return _withoutCredentials(headers);
    }
  }

  Future<(Uri, http.Response, Map<String, String>)> _requestFollowingSafeRedirects(
    Uri uri,
    Map<String, String> headers, {
    String method = 'GET',
  }) async {
    var current = uri;
    var safeHeaders = Map<String, String>.from(headers);
    for (var redirects = 0; redirects <= 5; redirects++) {
      final client = http.Client();
      late http.Response response;
      try {
        final request = http.Request(method, current)
          ..headers.addAll(safeHeaders)
          ..followRedirects = false;
        final streamed = await client.send(request)
            .timeout(const Duration(seconds: 8));
        response = await http.Response.fromStream(streamed);
      } finally {
        client.close();
      }

      if (response.statusCode < 300 || response.statusCode >= 400) {
        return (current, response, safeHeaders);
      }
      final location = response.headers['location'];
      if (location == null || location.isEmpty) {
        return (current, response, safeHeaders);
      }
      final next = current.resolve(location);
      if (!_sameOrigin(current, next)) {
        safeHeaders = _withoutCredentials(safeHeaders);
      }
      current = next;
    }
    throw StateError('媒体地址重定向次数过多');
  }
  Map<String, String> _withoutCredentials(Map<String, String> headers) =>
      Map.fromEntries(headers.entries.where((entry) =>
          entry.key.toLowerCase() != 'cookie' &&
          entry.key.toLowerCase() != 'authorization'));

  bool _sameOrigin(Uri a, Uri b) =>
      a.scheme == b.scheme && a.host == b.host && a.port == b.port;

  List<Uri> _referencedUris(Uri base, String playlist) {
    final result = <Uri>[];
    for (final line in playlist.split(RegExp(r'\r?\n'))) {
      final value = line.trim();
      if (value.isEmpty) continue;
      if (!value.startsWith('#')) {
        final child = Uri.tryParse(value);
        if (child != null) result.add(base.resolveUri(child));
      }
      for (final match in RegExp(r'URI="([^"]+)"').allMatches(value)) {
        final child = Uri.tryParse(match.group(1) ?? '');
        if (child != null) result.add(base.resolveUri(child));
      }
    }
    return result;
  }

  Future<double> _estimatePlaylistDuration(
    Uri uri,
    Map<String, String> headers,
  ) async {
    try {
      final result = await _requestFollowingSafeRedirects(uri, headers);
      if (result.$2.statusCode < 200 || result.$2.statusCode >= 300) return 0;
      var body = result.$2.body;
      final effectiveUri = result.$1;
      final effectiveHeaders = result.$3;
      if (body.contains('#EXT-X-STREAM-INF')) {
        final lines = body.split(RegExp(r'\r?\n'));
        var bestBandwidth = -1;
        Uri? bestUri;
        for (var i = 0; i < lines.length; i++) {
          if (!lines[i].startsWith('#EXT-X-STREAM-INF')) continue;
          final match = RegExp(r'BANDWIDTH=(\d+)').firstMatch(lines[i]);
          final bandwidth = int.tryParse(match?.group(1) ?? '') ?? 0;
          final next = lines.skip(i + 1).firstWhere(
            (line) => line.trim().isNotEmpty && !line.startsWith('#'),
            orElse: () => '',
          );
          if (next.isNotEmpty && bandwidth > bestBandwidth) {
            bestBandwidth = bandwidth;
            bestUri = effectiveUri.resolve(next.trim());
          }
        }
        if (bestUri == null) return 0;
        final variant = await _requestFollowingSafeRedirects(bestUri, effectiveHeaders);
        if (!_sameOrigin(effectiveUri, variant.$1) ||
            variant.$2.statusCode < 200 ||
            variant.$2.statusCode >= 300) return 0;
        body = variant.$2.body;
      }
      var total = 0.0;
      for (final match in RegExp(r'#EXTINF:([0-9.]+)').allMatches(body)) {
        total += double.tryParse(match.group(1) ?? '') ?? 0;
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  String _safeFileName(String value) {
    var name = value.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
    if (name.isEmpty) name = 'anime_video';
    if (!name.toLowerCase().endsWith('.mp4')) name = '$name.mp4';
    return name;
  }

  String _quote(String value) => "'${value.replaceAll('\\', '\\\\').replaceAll("'", "\\'").replaceAll('\r', '\\r').replaceAll('\n', '\\n')}'";
}
