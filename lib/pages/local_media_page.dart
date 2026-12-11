import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'player_page.dart';

class LocalMediaPage extends StatefulWidget {
  const LocalMediaPage({super.key});
  @override
  State<LocalMediaPage> createState() => _LocalMediaPageState();
}

class _LocalMediaPageState extends State<LocalMediaPage> {
  static const _key = 'local_video_paths_v1';
  List<String> _paths = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_key) ?? [];
    final existing = saved.where((p) => File(p).existsSync()).toList();
    if (mounted) setState(() { _paths = existing; _loading = false; });
    if (existing.length != saved.length) await prefs.setStringList(_key, existing);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, _paths);
  }

  Future<void> _addVideos() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video, allowMultiple: true, withData: false,
    );
    if (result == null) return;
    final added = result.files.where((f) => f.path != null).map((f) => f.path!).toList();
    setState(() => _paths = {..._paths, ...added}.toList());
    await _persist();
  }

  Future<void> _openSubtitleHelp() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入字幕'),
        content: const Text('打开本地视频后，在播放器右上角菜单选择“导入本地字幕”，支持 .srt 和 .vtt 文件。字幕仅在本机读取。'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了'))],
      ),
    );
  }

  Future<void> _remove(String path) async {
    setState(() => _paths.remove(path));
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('本地媒体')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addVideos, icon: const Icon(Icons.add), label: const Text('导入视频'),
      ),
      body: _loading ? const Center(child: CircularProgressIndicator()) : _paths.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.video_library_outlined, size: 64, color: scheme.primary),
                  const SizedBox(height: 16),
                  Text('还没有本地视频', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  const Text('导入设备中的视频文件，建立自己的本地播放列表。', textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  FilledButton.icon(onPressed: _addVideos, icon: const Icon(Icons.folder_open), label: const Text('选择视频文件')),
                ]),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.subtitles_outlined),
                    title: const Text('本地字幕'),
                    subtitle: const Text('播放视频后可导入 SRT / VTT 字幕'),
                    trailing: const Icon(Icons.info_outline),
                    onTap: _openSubtitleHelp,
                  ),
                ),
                const SizedBox(height: 8),
                ..._paths.map((path) {
                  final name = path.split(Platform.pathSeparator).last;
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.movie_outlined),
                      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(path, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => PlayerPage(videoUrl: path, title: name, animeTitle: '本地视频', episodeTitle: name),
                      )),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) { if (v == 'remove') _remove(path); },
                        itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('从列表移除'))],
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
