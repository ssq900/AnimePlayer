import 'package:flutter/material.dart';
import '../services/bangumi_service.dart';
import '../services/storage_service.dart';
import '../services/selector_engine.dart';
import '../models/rule.dart';
import '../widgets/cute_error_widget.dart'; // 🔥 引入可爱组件
import 'player_page.dart';

class BangumiDetailPage extends StatefulWidget {
  final int subjectId;
  final String subjectSource;
  const BangumiDetailPage({super.key, required this.subjectId, this.subjectSource = 'bangumi'});

  @override
  State<BangumiDetailPage> createState() => _BangumiDetailPageState();
}

class _BangumiDetailPageState extends State<BangumiDetailPage> {
  final _bgmService = BangumiService();
  final _storage = StorageService();
  final _engine = SelectorEngine();

  BangumiSubject? _subject;
  bool _isLoading = true;
  String? _error; // 🔥 新增错误记录

  List<AnimeRule> _rules = [];
  bool _isSearching = false;
  List<SearchResult> _sourceResults = [];

  final Map<String, List<EpisodeItem>> _episodesCache = {};
  String? _activeSourceUrl;
  bool _isLoadingEpisodes = false;
  String? _resolvingEpisodeUrl;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await _bgmService.fetchSubjectDetail(widget.subjectId, source: widget.subjectSource);
      final rules = await _storage.loadRules();
      if (mounted) {
        setState(() {
          _subject = data;
          _rules = rules;
          _isLoading = false;
        });
        if (rules.isNotEmpty) _searchSources();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString(); // 🔥 记录错误
        });
      }
    }
  }

  Future<void> _searchSources() async {
    if (_subject == null || _rules.isEmpty) return;
    setState(() => _isSearching = true);

    final keyword = _subject!.nameCn.isNotEmpty ? _subject!.nameCn : _subject!.name;
    final futures = _rules.map((rule) async {
      try {
        return await _engine.search(rule, keyword);
      } catch (_) {
        return <SearchResult>[];
      }
    }).toList();

    final results = await Future.wait(futures);
    if (mounted) {
      setState(() {
        _sourceResults = results.expand((e) => e).toList();
        _isSearching = false;
      });
    }
  }

  Future<void> _toggleSource(SearchResult result) async {
    if (_activeSourceUrl == result.link) {
      setState(() => _activeSourceUrl = null);
      return;
    }
    setState(() {
      _activeSourceUrl = result.link;
      _isLoadingEpisodes = true;
    });

    if (_episodesCache.containsKey(result.link)) {
      setState(() => _isLoadingEpisodes = false);
      return;
    }

    try {
      final episodes = await _engine.fetchEpisodes(result.rule, result.link);
      if (mounted) {
        setState(() {
          _episodesCache[result.link] = episodes;
          _isLoadingEpisodes = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingEpisodes = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('获取剧集失败: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _playEpisode(AnimeRule rule, EpisodeItem ep) async {
    setState(() => _resolvingEpisodeUrl = ep.link);
    try {
      final finalUrl = await _engine.resolveEpisodeLink(rule, ep.link);
      if (mounted) {
        setState(() => _resolvingEpisodeUrl = null);
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => PlayerPage(
            videoUrl: finalUrl.url,
            httpHeaders: finalUrl.headers,
            animeTitle: _subject?.nameCn ?? _subject?.name ?? '',
            episodeTitle: ep.title,
            rule: rule,
          ),
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _resolvingEpisodeUrl = null);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('解析播放地址失败: $e'), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    
    // 🔥 错误兜底
    if (_error != null || _subject == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('番剧详情')),
        body: CuteErrorWidget(
          errorMessage: _error ?? '未知错误',
          onRetry: _loadDetail,
        ),
      );
    }

    final uniqueSourceNames = _sourceResults.map((e) => e.rule.name).toSet().toList();

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            backgroundColor: colorScheme.surface,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(_subject!.imageUrl, fit: BoxFit.cover),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter, end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black87],
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 16, left: 16, right: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _subject!.nameCn.isNotEmpty ? _subject!.nameCn : _subject!.name,
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.star, color: Colors.orange, size: 20),
                            const SizedBox(width: 4),
                            Text(_subject!.score.toStringAsFixed(1), style: const TextStyle(color: Colors.white, fontSize: 18)),
                            if (_subject!.rank > 0) ...[
                              const SizedBox(width: 16),
                              Text('Rank #${_subject!.rank}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('简介', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: colorScheme.onSurface)),
                  const SizedBox(height: 8),
                  Text(_subject!.summary.isEmpty ? '暂无简介' : _subject!.summary, maxLines: 5, overflow: TextOverflow.ellipsis, style: TextStyle(color: colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 24),
                  Divider(color: colorScheme.outlineVariant),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text('播放源 (选集)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: colorScheme.onSurface)),
                      const SizedBox(width: 16),
                      if (_isSearching) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    ],
                  ),
                  if (uniqueSourceNames.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 20, runSpacing: 8,
                      children: uniqueSourceNames.map((name) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(name, style: TextStyle(fontSize: 14, color: colorScheme.primary, fontWeight: FontWeight.w500)),
                            const SizedBox(width: 4),
                            const Icon(Icons.circle, color: Colors.green, size: 10),
                          ],
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (_rules.isEmpty) const Text('请先在设置中导入规则源', style: TextStyle(color: Colors.grey)),
                  if (_rules.isNotEmpty && _sourceResults.isEmpty && !_isSearching) const Text('未找到该番剧的可用播放源', style: TextStyle(color: Colors.grey)),
                  ..._sourceResults.map((result) {
                    final isExpanded = _activeSourceUrl == result.link;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      color: colorScheme.surfaceContainerHigh,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        children: [
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: colorScheme.primaryContainer,
                              child: Text(result.rule.name.substring(0, 1).toUpperCase(), style: TextStyle(color: colorScheme.onPrimaryContainer)),
                            ),
                            title: Text(result.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colorScheme.onSurface)),
                            subtitle: Text('来源: ${result.rule.name}', style: TextStyle(color: colorScheme.onSurfaceVariant)),
                            trailing: Icon(isExpanded ? Icons.expand_less : Icons.expand_more, color: colorScheme.onSurfaceVariant),
                            onTap: () => _toggleSource(result),
                          ),
                          if (isExpanded)
                            Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: _isLoadingEpisodes && !_episodesCache.containsKey(result.link)
                                  ? const Center(child: CircularProgressIndicator())
                                  : _buildEpisodeGrid(result.rule, _episodesCache[result.link] ?? []),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEpisodeGrid(AnimeRule rule, List<EpisodeItem> episodes) {
    final colorScheme = Theme.of(context).colorScheme;
    if (episodes.isEmpty) return const Text('该源暂无剧集', style: TextStyle(color: Colors.grey));

    return Wrap(
      spacing: 8, runSpacing: 8,
      children: episodes.map((ep) {
        final isResolving = _resolvingEpisodeUrl == ep.link;
        return ActionChip(
          backgroundColor: colorScheme.secondaryContainer,
          label: isResolving 
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(ep.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colorScheme.onSecondaryContainer)),
          onPressed: isResolving ? null : () => _playEpisode(rule, ep),
        );
      }).toList(),
    );
  }
}
