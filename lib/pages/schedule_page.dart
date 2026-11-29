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
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text('加载失败: $_error'));

    final now = DateTime.now();
    final season = (now.month / 3).ceil();
    final seasonStr = ['冬', '春', '夏', '秋'][season - 1];

    return Scaffold(
      backgroundColor: colorScheme.surface, // 跟随主题背景
      appBar: AppBar(
        title: Text('${now.year}年$seasonStr季新番', style: const TextStyle(fontWeight: FontWeight.normal)),
        backgroundColor: colorScheme.surface,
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
                final isSelected = index == _selectedDayIndex;
                return GestureDetector(
                  onTap: () => setState(() => _selectedDayIndex = index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: isSelected ? colorScheme.primary : Colors.transparent, // 跟随主题高亮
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
                        color: isSelected ? colorScheme.primary : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Divider(height: 1, color: colorScheme.outlineVariant),
          
          // 番剧列表（改成上下结构的卡片，更接近你截图的图2）
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _calendar[_selectedDayIndex].items.length,
              itemBuilder: (context, index) {
                final subject = _calendar[_selectedDayIndex].items[index];
                return GestureDetector(
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => BangumiDetailPage(subjectId: subject.id),
                    ));
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh, // 卡片主题色
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            subject.imageUrl,
                            width: 90, height: 126, fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                subject.nameCn.isNotEmpty ? subject.nameCn : subject.name,
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${subject.eps > 0 ? "${subject.eps}话 / " : ""}${subject.airDate}',
                                style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(Icons.star, color: colorScheme.primary, size: 16),
                                  const SizedBox(width: 4),
                                  Text(subject.score.toStringAsFixed(1), style: TextStyle(color: colorScheme.primary, fontWeight: FontWeight.bold)),
                                  const Spacer(),
                                  Text('Rank ${subject.rank > 0 ? subject.rank : "暂无"}', style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
