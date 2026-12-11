import 'package:flutter/material.dart';
import '../models/playback_record.dart';
import '../services/storage_service.dart';
import 'player_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _storage = StorageService();
  List<PlaybackRecord> _records = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final records = await _storage.loadPlaybackRecords();
    if (mounted) {
      setState(() {
        _records = records;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('历史记录')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
              ? const Center(child: Text('暂无观看记录', style: TextStyle(color: Colors.grey)))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _records.length,
                  itemBuilder: (context, index) {
                    final record = _records[index];
                    return Card(
                      color: colorScheme.surfaceContainerHigh,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.play_circle_outline, size: 36),
                        title: Text(record.animeTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${record.episodeTitle} - 观看至 ${record.formattedProgress}',
                          style: TextStyle(color: colorScheme.primary),
                        ),
                        onTap: () async {
                          // 重新获取规则，进入播放页
                          final rules = await _storage.loadRules();
                          final rule = rules.firstWhere((r) => r.id == record.ruleId, orElse: () => rules.first);
                          if (mounted) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PlayerPage(
                                  videoUrl: record.url,
                                  animeTitle: record.animeTitle,
                                  episodeTitle: record.episodeTitle,
                                  rule: rule,
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
