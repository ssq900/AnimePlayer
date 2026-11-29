import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/selector_engine.dart';
import '../models/rule.dart';

class DebuggerPage extends ConsumerStatefulWidget {
  const DebuggerPage({super.key});

  @override
  ConsumerState<DebuggerPage> createState() => _DebuggerPageState();
}

class _DebuggerPageState extends ConsumerState<DebuggerPage> {
  final _urlController = TextEditingController();
  final _xpathController = TextEditingController();
  final _engine = SelectorEngine();

  String _selectedStep = 'step1'; // 默认是第一步：搜索
  bool _isLoading = false;
  String? _error;
  List<String> _matchedResults = [];
  int _totalMatched = 0;

  @override
  void dispose() {
    _urlController.dispose();
    _xpathController.dispose();
    super.dispose();
  }

  Future<void> _runTest() async {
    final url = _urlController.text.trim();
    final xpath = _xpathController.text.trim();

    if (url.isEmpty || xpath.isEmpty) {
      setState(() => _error = '请输入 URL 和 选择器表达式');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _matchedResults.clear();
      _totalMatched = 0;
    });

    try {
      final html = await _engine.fetchHtml(url);
      final doc = _engine.parseHtml(html);
      
      // 根据当前选择的步骤执行不同的提取逻辑
      final elements = _engine.findElements(doc, xpath);

      setState(() {
        _totalMatched = elements.length;
        _matchedResults = elements.take(10).map((e) {
          final text = e.descendants.whereType<dynamic>().map((n) => n.value).join().trim().replaceAll('\n', ' ');
          final href = e.getAttribute('href')?.trim() ?? '无 href 属性';
          final shortText = text.length > 30 ? '${text.substring(0, 30)}...' : text;
          return '文本: $shortText\n链接: $href';
        }).toList();
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(title: const Text('规则分步调试器 (Animeko 模式)')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 步骤选择器
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'step1', label: Text('搜索页')),
                ButtonSegment(value: 'step2', label: Text('详情页')),
                ButtonSegment(value: 'step3', label: Text('剧集页')),
              ],
              selected: {_selectedStep},
              onSelectionChanged: (Set<String> newSelection) {
                setState(() => _selectedStep = newSelection.first);
              },
            ),
            const SizedBox(height: 16),
            
            TextField(
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: '目标网页 URL',
                hintText: '填入要测试的网址，如 https://example.com/search?wd=xxx',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _xpathController,
              decoration: const InputDecoration(
                labelText: '当前步骤的选择器',
                hintText: '输入 XPath 或 CSS 表达式',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _runTest,
              icon: _isLoading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.play_arrow),
              label: Text(_isLoading ? '正在解析...' : '开始测试'),
            ),
            const SizedBox(height: 24),

            if (_error != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  border: Border.all(color: colorScheme.error),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('❌ 测试失败:\n$_error', style: TextStyle(color: colorScheme.onErrorContainer)),
              ),

            if (_totalMatched > 0) ...[
              Text(
                '✅ 匹配成功！共找到 $_totalMatched 个节点（仅展示前 10 个）',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: colorScheme.primary),
              ),
              const SizedBox(height: 12),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _matchedResults.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  return Container(
                    padding: const EdgeInsets.all(8),
                    color: colorScheme.surfaceContainerHighest,
                    child: Text(
                      '节点 ${index + 1}:\n${_matchedResults[index]}',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: colorScheme.onSurface),
                    ),
                  );
                },
              ),
            ] else if (!_isLoading && _error == null && _urlController.text.isNotEmpty) ...[
              const Text('⚠️ 没有匹配到任何节点，请检查选择器是否正确', style: TextStyle(color: Colors.orange)),
            ]
          ],
        ),
      ),
    );
  }
}
