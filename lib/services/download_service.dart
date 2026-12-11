import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:nice_downloader/nice_downloader.dart';
import 'package:path_provider/path_provider.dart';

class DownloadTaskInfo {
  final String id;
  final String url;
  final String fileName;
  final String savePath;
  double progress;
  String speed;
  DownloadStatus status; // 🔥 修改为 DownloadStatus
  final DownloadTask task;

  DownloadTaskInfo({
    required this.id,
    required this.url,
    required this.fileName,
    required this.savePath,
    required this.task,
    this.progress = 0.0,
    this.speed = '0 KB/s',
    this.status = DownloadStatus.enqueued, // 🔥 修改为 DownloadStatus
  });
}

class DownloadService extends ChangeNotifier {
  final Downloader _downloader = Downloader();
  final List<DownloadTaskInfo> tasks = [];

  DownloadService() {
    _downloader.init();
  }

  Future<void> addDownload(String url, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/downloads');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    
    final savePath = '${downloadDir.path}/$fileName';

    final task = _downloader.download(
      url: url,
      savePath: savePath,
      numThreads: 8,
      timeout: 30,
      maxRetry: 3,
    );

    final info = DownloadTaskInfo(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: url,
      fileName: fileName,
      savePath: savePath,
      task: task,
    );

    tasks.add(info);
    notifyListeners();

    task.progressStream.listen((progress) {
      info.progress = progress;
      info.speed = _formatSpeed(task.speed);
      info.status = task.status;
      notifyListeners();
    });

    task.statusStream.listen((status) {
      info.status = status;
      notifyListeners();
    });

    task.start();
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

  String _formatSpeed(int bytesPerSec) {
    if (bytesPerSec < 1024) return '$bytesPerSec B/s';
    if (bytesPerSec < 1024 * 1024) return '${(bytesPerSec / 1024).toStringAsFixed(1)} KB/s';
    return '${(bytesPerSec / 1024 / 1024).toStringAsFixed(1)} MB/s';
  }

  @override
  void dispose() {
    _downloader.dispose();
    super.dispose();
  }
}

final downloadServiceProvider = ChangeNotifierProvider((ref) => DownloadService());
