import 'package:flutter/material.dart';

import '../models/rule.dart';
import '../services/selector_engine.dart';
import '../services/storage_service.dart';

class _StageResult {
  final String name;
  final bool success;
  final String detail;
  final Duration elapsed;

  const _StageResult({
    required this.name,
    required this.success,
    required this.detail,
    required this.elapsed,
  });
}

class SourceHealthPage extends StatefulWidget {
  const SourceHealthPage({super.key});

  @override
  State<SourceHealthPage> createState() => _SourceHealthPageState();
}

class _SourceHealthPageState extends State<SourceHealthPage> {
  final _keywordController = TextEditingController(text: '葬送的芙莉莲');
  final _engine = SelectorEngine();
  List<AnimeRule> _rules = [];
  final Map<String, List<_StageResult>> _results = {};
  bool _loadingRules = true;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _loadRules();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _loadRules() async {
    final rules = await StorageService().loadRules();
    if (!mounted) return;
    setState(() {
      _rules = rules;
      _loadingRules = false;
    });
  }

  Future<T> _timed<T>(
    String name,
    Future<T> Function() action,
    List<_StageResult> output,
    String Function(T value) describe,
  ) async {
    final watch = Stopwatch()..start();
    try {
      final value = await action().timeout(const Duration(seconds: 35));
      watch.stop();
      output.add(_StageResult(
        name: name,
        success: true,
        detail: describe(value),
        elapsed: watch.elapsed,
      ));
      return value;
    } catch (error) {
      watch.stop();
      output.add(_StageResult(
        name: name,
        success: false,
        detail: error.toString(),
        elapsed: watch.elapsed,
      ));
      rethrow;
    }
  }

  Future<void> _runAll() async {
    if (_running) return;
    final keyword = _keywordController.text.trim();
    if (keyword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入测试关键词')),
      );
      return;
    }
    setState(() {
      _running = true;
      _results.clear();
    });

    for (final rule in _rules) {
      final stages = <_StageResult>[];
      if (mounted) setState(() => _results[rule.id] = stages);
      try {
        final search = await _timed(
          '搜索',
          () => _engine.search(rule, keyword),
          stages,
          (items) => '提取到 ${items.length} 条结果；首条：${items.first.title}',
        );
        if (search.isEmpty) {
          throw StateError('搜索没有返回可用结果');
        }
        final episodes = await _timed(
          '剧集列表',
          () => _engine.fetchEpisodes(rule, search.first.link),
          stages,
          (items) => '提取到 ${items.length} 集',
        );
        if (episodes.isNotEmpty) {
          await _timed(
            '播放地址',
            () => _engine.resolveEpisodeLink(rule, episodes.first.link),
            stages,
            (media) => '解析成功：${media.url}',
          );
        } else {
          stages.add(const _StageResult(
            name: '播放地址',
            success: false,
            detail: '没有剧集可供解析',
            elapsed: Duration.zero,
          ));
        }
      } catch (_) {
        // Keep the first failed stage and continue testing other providers.
      }
      if (mounted) setState(() => _results[rule.id] = List.of(stages));
    }

    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final passed = _results.values
        .expand((items) => items)
        .where((item) => item.success)
        .length;
    final failed = _results.values
        .expand((items) => items)
        .where((item) => !item.success)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('播放源健康检测'),
        actions: [
          IconButton(
            tooltip: '刷新规则',
            onPressed: _running ? null : _loadRules,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loadingRules
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _keywordController,
                  enabled: !_running,
                  decoration: const InputDecoration(
                    labelText: '测试番剧关键词',
                    hintText: '输入一部常见番剧名称',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _running || _rules.isEmpty ? null : _runAll,
                  icon: _running
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.health_and_safety_outlined),
                  label: Text(_running ? '正在逐源检测…' : '检测全部 ${_rules.length} 个播放源'),
                ),
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('阶段统计：成功 $passed · 失败 $failed'),
                  const SizedBox(height: 8),
                ],
                if (_rules.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('尚未添加规则，请先在规则管理中导入播放源。'),
                  ),
                ..._rules.map((rule) {
                  final stages = _results[rule.id] ?? const <_StageResult>[];
                  final allPassed = stages.isNotEmpty && stages.every((s) => s.success);
                  final hasFailure = stages.any((s) => !s.success);
                  return Card(
                    child: ExpansionTile(
                      leading: Icon(
                        stages.isEmpty
                            ? Icons.radio_button_unchecked
                            : allPassed
                                ? Icons.check_circle
                                : hasFailure
                                    ? Icons.error_outline
                                    : Icons.pending_outlined,
                        color: stages.isEmpty
                            ? null
                            : allPassed
                                ? Colors.green
                                : Colors.orange,
                      ),
                      title: Text(rule.name),
                      subtitle: Text(
                        stages.isEmpty
                            ? '尚未检测'
                            : '${stages.where((s) => s.success).length}/${stages.length} 阶段通过',
                      ),
                      children: stages.isEmpty
                          ? const [
                              ListTile(title: Text('点击“检测全部”开始测试此来源')),
                            ]
                          : stages.map((stage) {
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  stage.success ? Icons.check : Icons.close,
                                  color: stage.success ? Colors.green : Colors.red,
                                ),
                                title: Text(stage.name),
                                subtitle: Text(
                                  stage.detail,
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Text('${stage.elapsed.inMilliseconds} ms'),
                              );
                            }).toList(),
                    ),
                  );
                }),
                const SizedBox(height: 16),
                const Text(
                  '检测会依次验证搜索、详情剧集列表和首集播放地址。播放地址阶段可能启动网页嗅探；检测结果受源站网络、登录状态和反爬策略影响。',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
    );
  }
}
