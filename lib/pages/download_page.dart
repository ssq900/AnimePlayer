import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nice_downloader/nice_downloader.dart';
import '../services/download_service.dart';
import 'offline_cache_page.dart';

class DownloadPage extends ConsumerWidget {
  const DownloadPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(downloadServiceProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('本地下载'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OfflineCachePage())),
            icon: const Icon(Icons.offline_pin_outlined),
            label: const Text('离线缓存'),
          ),
        ],
      ),
      body: service.tasks.isEmpty
          ? const Center(child: Text('暂无下载任务', style: TextStyle(color: Colors.grey)))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: service.tasks.length,
              itemBuilder: (context, index) {
                final task = service.tasks[index];
                return Card(
                  color: colorScheme.surfaceContainerHigh,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(task.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        LinearProgressIndicator(value: task.progress / 100),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${task.progress.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 12)),
                            Text(task.speed, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 🔥 使用正确的 DownloadStatus
                        if (task.status == DownloadStatus.downloading)
                          IconButton(icon: const Icon(Icons.pause), onPressed: () => service.pauseTask(task)),
                        if (task.status == DownloadStatus.paused)
                          IconButton(icon: const Icon(Icons.play_arrow), onPressed: () => service.resumeTask(task)),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => service.cancelTask(task)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
