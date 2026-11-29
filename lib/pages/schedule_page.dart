import 'package:flutter/material.dart';
import '../services/bangumi_service.dart';
import 'bangumi_detail_page.dart';

class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key});

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  final _service = BangumiService();
  List<BangumiCalendarDay> _calendar = [];
  bool _isLoading = true;
  String? _error;
  int _selectedDayIndex = 0;

  @override
  void initState() {
    super.initState();
    _selectedDayIndex = DateTime.now().weekday - 1;
    _loadCalendar();
  }

  Future<void> _loadCalendar() async {
    try {
      final data = await _service.fetchCalendar();
      if (mounted) {
        setState(() {
          _calendar = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text('加载失败: $_error'));

    // 计算当前季度的显示
    final now = DateTime.now();
    final season = (now.month / 3).ceil();
    final seasonStr = ['冬', '春', '夏', '秋'][season - 1];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text('${now.year}年$seasonStr季新番', style: const TextStyle(fontWeight: FontWeight.normal)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Column(
        children: [
          // 星期 Tab
          SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _calendar.length,
              itemBuilder: (context, index) {
                final day = _calendar[index];
                final isSelected = index == _selectedDayIndex;
                return GestureDetector(
                  onTap: () => setState(() => _selectedDayIndex = index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: isSelected ? Colors.green : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${['一', '二', '三', '四', '五', '六', '日'][index]}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Colors.green : Colors.black87,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          // 番剧列表
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _calendar[_selectedDayIndex].items.length,
              itemBuilder: (context, index) {
                final subject = _calendar[_selectedDayIndex].items[index];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 封面
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          subject.imageUrl,
                          width: 90,
                          height: 126,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 90, height: 126, color: Colors.grey.shade300,
                            child: const Icon(Icons.broken_image),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // 信息区
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              subject.nameCn.isNotEmpty ? subject.nameCn : subject.name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            // 制作人员与时间
                            Text(
                              '${subject.eps > 0 ? "${subject.eps}话 / " : ""}${subject.airDate} / ${subject.staff.isNotEmpty ? subject.staff : "暂无制作信息"}',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 8),
                            // 评分区
                            Row(
                              children: [
                                const Icon(Icons.star, color: Colors.green, size: 16),
                                const SizedBox(width: 4),
                                Text(subject.score.toStringAsFixed(1), style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 8),
                                const Icon(Icons.bar_chart, color: Colors.blue, size: 16),
                                const SizedBox(width: 4),
                                Text('Rank ${subject.rank > 0 ? subject.rank : "暂无"}', style: const TextStyle(color: Colors.blue, fontSize: 12)),
                                const Spacer(),
                                Text('评分人数: ${subject.ratingTotal}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
