import 'package:flutter/material.dart';
import '../services/bangumi_service.dart';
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

  @override
  void initState() {
    super.initState();
    _loadPopular();
  }

  Future<void> _loadPopular() async {
    try {
      final data = await _service.fetchPopular();
      if (mounted) setState(() { _popular = data; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: CustomScrollView(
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
                children: ['日常', '原创', '校园', '搞笑', '热血', '悬疑'].map((tag) {
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer, // 主题色同步
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      tag, 
                      style: TextStyle(color: colorScheme.onPrimaryContainer),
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
                        builder: (_) => BangumiDetailPage(subjectId: subject.id),
                      ));
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(subject.imageUrl, fit: BoxFit.cover, width: double.infinity),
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
    );
  }
}
