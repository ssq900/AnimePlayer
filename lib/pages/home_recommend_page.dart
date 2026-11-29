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
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    return Scaffold(
      appBar: AppBar(title: const Text('热门推荐')),
      body: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          childAspectRatio: 0.6, // 调整比例，留出文字空间
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: _popular.length,
        itemBuilder: (context, index) {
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
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(subject.imageUrl, fit: BoxFit.cover, width: double.infinity),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subject.nameCn.isNotEmpty ? subject.nameCn : subject.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                Text(
                  '⭐ ${subject.score.toStringAsFixed(1)}',
                  style: const TextStyle(fontSize: 12, color: Colors.orange),
                )
              ],
            ),
          );
        },
      ),
    );
  }
}
