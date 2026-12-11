import 'dart:io';

import 'package:flutter/material.dart';

import '../services/offline_cache_service.dart';
import '../services/danmaku_provider.dart';
import 'player_page.dart';

class OfflineCachePage extends StatefulWidget {
  const OfflineCachePage({super.key});

  @override
  State<OfflineCachePage> createState() => _OfflineCachePageState();
}

class _OfflineCachePageState extends State<OfflineCachePage> {
  final _service = OfflineCacheService();
  late Future<List<OfflineCacheEntry>> _entries = _service.loadEntries();

  Future<void> _refresh() async {
    setState(() => _entries = _service.loadEntries());
    await _entries;
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _play(OfflineCacheEntry entry) async {
    final danmakus = await _service.loadDanmakus(entry);
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PlayerPage(
        videoUrl: entry.filePath,
        animeTitle: entry.animeTitle,
        episodeTitle: entry.episodeTitle,
        initialDanmakus: danmakus,
      ),
    ));
  }

  Future<void> _delete(OfflineCacheEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除离线缓存？'),
        content: Text('将删除“${entry.animeTitle} - ${entry.episodeTitle}”及其弹幕文件。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed == true) {
      await _service.delete(entry);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('离线缓存')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<OfflineCacheEntry>>(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final entries = snapshot.data ?? [];
            if (entries.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 180),
                  Icon(Icons.offline_pin_outlined, size: 56, color: Colors.grey),
                  SizedBox(height: 12),
                  Center(child: Text('暂无离线缓存')),
                  SizedBox(height: 8),
                  Center(child: Text('离线缓存仅保存在 AnimePlayer 内，不会出现在系统相册。')),
                ],
              );
            }
            return ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                final exists = File(entry.filePath).existsSync();
                return ListTile(
                  leading: const Icon(Icons.offline_pin),
                  title: Text(entry.animeTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${entry.episodeTitle} · ${_formatBytes(entry.bytes)} · 已缓存弹幕文件'),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(entry),
                  ),
                  enabled: exists,
                  onTap: exists ? () => _play(entry) : null,
                );
              },
            );
          },
        ),
      ),
    );
  }
}
