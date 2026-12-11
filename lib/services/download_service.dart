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
  DownloadStatus status; // 🔥 修正为 DownloadStatus
  final DownloadTask task;

  DownloadTaskInfo({
    required this.id,
    required this.url,
    required this.fileName,
    required this.savePath,
    required this.task,
    this.progress = 0.0,
    this.speed = '0 KB/s',
    this.status = DownloadStatus.idle, // 🔥 修正为 DownloadStatus.idle
  });
}

class DownloadService extends ChangeNotifier {
  // 🔥 修正为 DownloadManager
  final DownloadManager _manager = DownloadManager();
  final List<DownloadTaskInfo> tasks = [];

  Future<void> addDownload(String url, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/downloads');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }

    // 🔥 使用 manager.createDownload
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
      info.speed = progress.readableSpeed ?? '0 KB/s';
      info.status = progress.status; // 🔥 progress.status 是 DownloadStatus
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

// 🔥 确保导入了 flutter_riverpod
final downloadServiceProvider = ChangeNotifierProvider((ref) => DownloadService());
