import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nice_downloader/nice_downloader.dart';
import 'package:path_provider/path_provider.dart';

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

  Future<void> addDownload(String url, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/downloads');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }

    final task = await _manager.createDownload(
      url: url,
      directory: downloadDir.path,
      fileName: fileName,
    );

    final info = DownloadTaskInfo(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: url,
      fileName: fileName,
      savePath: '${downloadDir.path}/$fileName',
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
    });

    await task.start();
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
