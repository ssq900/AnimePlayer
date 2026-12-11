import 'package:flutter/material.dart';
import '../services/bangumi_service.dart';
import '../widgets/cute_error_widget.dart'; // 🔥 引入可爱组件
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
    setState(() {
      _isLoading = _calendar.isEmpty; // 如果有旧数据就不全屏转圈
      _error = null;
    });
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
    final now = DateTime.now();
    final season = (now.month / 3).ceil();
    final seasonStr = ['冬', '春', '夏', '秋'][season - 1];

    if (_isLoading) return const Center(child: CircularProgressIndicator());

    // 🔥 错误兜底（配合下拉刷新）
    if (_error != null && _calendar.isEmpty) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: AppBar(title: Text('${now.year}年$seasonStr季新番'), backgroundColor: colorScheme.surface),
        body: RefreshIndicator(
          onRefresh: _loadCalendar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              SizedBox(height: MediaQuery.of(context).size.height * 0.15),
              CuteErrorWidget(errorMessage: _error!, onRetry: _loadCalendar),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text('${now.year}年$seasonStr季新番', style: const TextStyle(fontWeight: FontWeight.normal)),
        backgroundColor: colorScheme.surface,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: _loadCalendar,
        child: Column(
          children: [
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
                            color: isSelected ? colorScheme.primary : Colors.transparent,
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
            Expanded(
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(), // 保证下拉刷新生效
                padding: const EdgeInsets.all(12),
                itemCount: _calendar[_selectedDayIndex].items.length,
                itemBuilder: (context, index) {
                  final subject = _calendar[_selectedDayIndex].items[index];
                  return GestureDetector(
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(
                        builder: (_) => BangumiDetailPage(subjectId: subject.id, subjectSource: subject.source),
                      ));
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(subject.imageUrl, width: 90, height: 126, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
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
      ),
    );
  }
}
