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
    final downloadDirectory = Directory('${directory.path}/downloads');
    await downloadDirectory.create(recursive: true);
    final safeName = _safeFileName(fileName);
    final output = '${downloadDirectory.path}/$safeName';
    final outputFile = File(output);
    if (await outputFile.exists()) await outputFile.delete();

    final totalSeconds = await _estimatePlaylistDuration(uri, headers);
    final headerBlock = headers.entries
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
        } else {
          final logs = await session.getOutput() ?? '';
          if (!completed.isCompleted) {
            completed.completeError(StateError(
              'M3U8 转 MP4 失败：${logs.isEmpty ? '媒体流可能受 DRM 保护或编码不兼容' : logs.substring(logs.length > 1200 ? logs.length - 1200 : 0)}',
            ));
          }
        }
      },
      null,
      (statistics) {
        final elapsedMs = statistics.getTime();
        final elapsed = elapsedMs / 1000.0;
        final fraction = totalSeconds > 0
            ? (elapsed / totalSeconds).clamp(0.0, 0.99).toDouble()
            : 0.0;
        onProgress?.call(fraction, '已处理 ${elapsed.toStringAsFixed(0)} 秒');
      },
    );
    _activeSessionId = await session.getSessionId();
    return completed.future.whenComplete(() {
      _activeSessionId = null;
    });
  }

  Future<void> cancel() async {
    _cancelRequested = true;
    final id = _activeSessionId;
    if (id != null) await FFmpegKit.cancel(id);
  }

  Future<double> _estimatePlaylistDuration(
    Uri uri,
    Map<String, String> headers,
  ) async {
    try {
      final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) return 0;
      var body = response.body;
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
            bestUri = uri.resolve(next.trim());
          }
        }
        if (bestUri == null) return 0;
        final variant = await http.get(bestUri, headers: headers).timeout(const Duration(seconds: 12));
        if (variant.statusCode < 200 || variant.statusCode >= 300) return 0;
        body = variant.body;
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
