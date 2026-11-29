import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/errors/app_failure.dart';
import '../../core/providers.dart';
import '../../models/rule.dart'; // SearchResult 模型已集中在这里
import 'search_repository.dart';

final searchProvider = AsyncNotifierProvider<SearchNotifier, List<SearchResult>>(SearchNotifier.new);

// 用于在 UI 上展示错误面板的 Provider
final searchErrorsProvider = StateProvider<List<String>>((ref) => []);

class SearchNotifier extends AsyncNotifier<List<SearchResult>> {
  @override
  Future<List<SearchResult>> build() async => [];

  Future<void> search(String keyword, List<AnimeRule> rules) async {
    state = const AsyncLoading();
    ref.read(searchErrorsProvider.notifier).state = [];

    final repo = ref.read(searchRepositoryProvider);
    
    // 获取并发搜索的所有结果与错误
    final responses = await repo.searchAll(keyword, rules);

    final uniqueResults = <SearchResult>[];
    final seenTitles = <String>{};
    final errors = <String>[];

    for (int i = 0; i < responses.length; i++) {
      final resp = responses[i];
      // 因为 Future.wait 保证了顺序，这里的索引与 rules 一一对应
      final ruleName = rules[i].name;

      // 1. 收集去重后的结果
      for (final res in resp.results) {
        final cleanTitle = res.title.replaceAll(RegExp(r'\s+'), '').toLowerCase();
        if (!seenTitles.contains(cleanTitle)) {
          seenTitles.add(cleanTitle);
          uniqueResults.add(res);
        }
      }

      // 2. 收集结构化的错误信息
      if (resp.failure != null) {
        if (resp.failure is ChallengeFailure) {
          errors.add('[$ruleName] 需要人机验证或防爬拦截');
        } else {
          errors.add('[$ruleName] ${resp.failure!.message}');
        }
      }
    }

    // 3. 更新错误状态供 UI 展示
    ref.read(searchErrorsProvider.notifier).state = errors;

    // 🔥 核心优化：即使全部失败，也返回空列表，将错误信息交给顶部的折叠面板展示
    // 避免整个屏幕铺满红色的 AsyncError 报错
    state = AsyncData(uniqueResults);
  }
}
