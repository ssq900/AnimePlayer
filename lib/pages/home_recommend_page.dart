import 'package:flutter/material.dart';
import '../services/bangumi_service.dart';
import '../widgets/cute_error_widget.dart'; // 🔥 引入可爱组件
import 'bangumi_detail_page.dart';

class HomeRecommendPage extends StatefulWidget {
  const HomeRecommendPage({super.key});

  @override
  State<HomeRecommendPage> createState() => _HomeRecommendPageState();
}

class _HomeRecommendPageState extends State<HomeRecommendPage> {
  final _service = BangumiService();
  List<BangumiSubject> _popular = [];
  bool _isLoading = true;
  String? _error;
  
  String _selectedTag = '全部';
  final List<String> _tags = ['全部', '日常', '原创', '校园', '搞笑', '热血', '悬疑'];

  @override
  void initState() {
    super.initState();
    _loadPopular();
  }

  Future<void> _loadPopular() async {
    setState(() {
      _isLoading = _popular.isEmpty;
      _error = null;
    });
    try {
      List<BangumiSubject> data;
      if (_selectedTag == '全部') {
        data = await _service.fetchPopular();
      } else {
        data = await _service.fetchByTag(_selectedTag);
      }
      if (mounted) setState(() { _popular = data; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading) return const Center(child: CircularProgressIndicator());

    // 🔥 错误兜底
    if (_error != null && _popular.isEmpty) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: AppBar(title: const Text('热门推荐'), backgroundColor: colorScheme.surface),
        body: RefreshIndicator(
          onRefresh: _loadPopular,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(height: MediaQuery.of(context).size.height * 0.15),
              CuteErrorWidget(errorMessage: _error!, onRetry: _loadPopular),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: RefreshIndicator(
        onRefresh: _loadPopular,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              backgroundColor: colorScheme.surface,
              title: const Text('热门推荐'),
              pinned: true,
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: _tags.map((tag) {
                    final isSelected = _selectedTag == tag;
                    return GestureDetector(
                      onTap: () {
                        if (_selectedTag != tag) {
                          setState(() => _selectedTag = tag);
                          _loadPopular();
                        }
                      },
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? colorScheme.primary : colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            color: isSelected ? colorScheme.onPrimary : colorScheme.onPrimaryContainer,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.55,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 16,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final subject = _popular[index];
                    return GestureDetector(
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => BangumiDetailPage(subjectId: subject.id, subjectSource: subject.source),
                        ));
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.network(subject.imageUrl, fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subject.nameCn.isNotEmpty ? subject.nameCn : subject.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
                          ),
                        ],
                      ),
                    );
                  },
                  childCount: _popular.length,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
