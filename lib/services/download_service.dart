import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nice_downloader/nice_downloader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_saver/file_saver.dart';

class DownloadTaskInfo {
  final String id;
  final String url;
  final String fileName;
  final String savePath;
  double progress;
  String speed;
  DownloadStatus status; // 🔥 使用 DownloadStatus
  final DownloadTask task;

  DownloadTaskInfo({
    required this.id,
    required this.url,
    required this.fileName,
    required this.savePath,
    required this.task,
    this.progress = 0.0,
    this.speed = '0 KB/s',
    this.status = DownloadStatus.idle, // 🔥 使用 DownloadStatus.idle
  });
}

class DownloadService extends ChangeNotifier {
  // 🔥 使用 DownloadManager
  final DownloadManager _manager = DownloadManager();
  final List<DownloadTaskInfo> tasks = [];
  final Set<String> _exportedToGallery = {};

  Future<void> addDownload(String url, String fileName) async {
    final safeFileName = fileName
        .replaceAll(RegExp(r'[\\/:*?"<>|\\x00-\\x1F]'), '_')
        .trim();
    if (safeFileName.isEmpty) throw ArgumentError('文件名不能为空');
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/downloads');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }

    final task = await _manager.createDownload(
      url: url,
      directory: downloadDir.path,
      fileName: safeFileName,
    );

    final info = DownloadTaskInfo(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: url,
      fileName: safeFileName,
      savePath: '${downloadDir.path}/$safeFileName',
      task: task,
    );

    tasks.add(info);
    notifyListeners();

    // 🔥 监听进度
    task.progressStream.listen((progress) {
      info.progress = progress.percent;
      // 🔥 核心修复：强制转为 String
      info.speed = progress.readableSpeed?.toString() ?? '0 KB/s';
      info.status = progress.status;
      notifyListeners();
      if (progress.percent >= 100 && !_exportedToGallery.contains(info.id)) {
        _exportedToGallery.add(info.id);
        _exportToGallery(info);
      }
    });

    await task.start();
  }

  Future<void> _exportToGallery(DownloadTaskInfo info) async {
    try {
      await Future.delayed(const Duration(milliseconds: 500));
      final file = File(info.savePath);
      if (!await file.exists() || await file.length() == 0) return;
      final dot = info.fileName.lastIndexOf('.');
      final name = dot > 0 ? info.fileName.substring(0, dot) : info.fileName;
      final extension = dot > 0 ? info.fileName.substring(dot + 1) : 'mp4';
      final lowerExtension = extension.toLowerCase();
      const videoMimeTypes = {
        'mkv': 'video/x-matroska',
        'webm': 'video/webm',
        'mov': 'video/quicktime',
        'avi': 'video/x-msvideo',
        '3gp': 'video/3gpp',
        'm4v': 'video/x-m4v',
      };
      final customMime = videoMimeTypes[lowerExtension];
      if (lowerExtension != 'mp4' && customMime == null) return;
      await FileSaver.instance.saveToGallery(
        name: name,
        filePath: info.savePath,
        fileExtension: extension,
        mimeType: lowerExtension == 'mp4' ? MimeType.mp4Video : MimeType.custom,
        customMimeType: customMime,
        album: 'AnimePlayer',
      );
    } catch (error) {
      debugPrint('[DownloadService] Gallery export failed: $error');
    }
  }

  void pauseTask(DownloadTaskInfo info) {
    info.task.pause();
  }

  void resumeTask(DownloadTaskInfo info) {
    info.task.resume();
  }

  void cancelTask(DownloadTaskInfo info) async {
    await info.task.cancel();
    tasks.remove(info);
    notifyListeners();
  }

  @override
  void dispose() {
    _manager.dispose();
    super.dispose();
  }
}

final downloadServiceProvider = ChangeNotifierProvider((ref) => DownloadService());
