import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../features/search/search_provider.dart';
import '../models/rule.dart';
import '../services/xpath_service.dart'; // 如果需要 SearchResult

class SearchPage extends ConsumerStatefulWidget {
  final List<AnimeRule> rules;
  final String? keyword; // 🔥 新增 keyword 参数

  const SearchPage({
    super.key, 
    required this.rules,
    this.keyword,
  });

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    // 🔥 核心修改：如果传入了 keyword，自动填入并触发搜索
    if (widget.keyword != null && widget.keyword!.isNotEmpty) {
      _controller.text = widget.keyword!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _onSearch();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onSearch() {
    final keyword = _controller.text.trim();
    if (keyword.isEmpty) return;
    ref.read(searchProvider.notifier).search(keyword, widget.rules);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchProvider);
    final errors = ref.watch(searchErrorsProvider);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          decoration: const InputDecoration(
            hintText: '输入番剧名称...',
            border: InputBorder.none,
          ),
          onSubmitted: (_) => _onSearch(),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.search), onPressed: _onSearch),
        ],
      ),
      body: Column(
        children: [
          // 显示错误面板
          if (errors.isNotEmpty)
            Container(
              width: double.infinity,
              color: Colors.orange.withOpacity(0.1),
              padding: const EdgeInsets.all(8),
              child: ExpansionTile(
                title: Text('有 ${errors.length} 个源搜索失败', style: const TextStyle(fontSize: 14, color: Colors.orange)),
                children: errors.map((e) => ListTile(
                  title: Text(e, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                )).toList(),
              ),
            ),
          
          Expanded(
            child: state.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('搜索失败:\n$err', style: const TextStyle(color: Colors.red))),
              data: (results) {
                if (results.isEmpty) return const Center(child: Text('暂无结果'));
                return ListView.builder(
                  itemCount: results.length,
                  itemBuilder: (context, i) {
                    final r = results[i];
                    return ListTile(
                      title: Text(r.title),
                      subtitle: Text(r.rule.name),
                      onTap: () {
                        // 接入详情页/播放页导航
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
