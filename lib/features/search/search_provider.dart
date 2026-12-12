import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/errors/app_failure.dart';
import '../../core/providers.dart';
import '../../models/rule.dart';
import 'search_repository.dart';

final searchProvider = AsyncNotifierProvider<SearchNotifier, List<SearchResult>>(SearchNotifier.new);

// 用于在 UI 上展示错误面板
final searchErrorsProvider = StateProvider<List<String>>((ref) => []);

class SearchNotifier extends AsyncNotifier<List<SearchResult>> {
  int _currentSearchToken = 0; // 🔥 防止连续搜索导致的结果错乱

  @override
  Future<List<SearchResult>> build() async => [];

  Future<void> search(String keyword, List<AnimeRule> rules) async {
    _currentSearchToken++;
    final token = _currentSearchToken;
    
    // 重置初始状态
    state = const AsyncLoading();
    ref.read(searchErrorsProvider.notifier).state = [];

    final repo = ref.read(searchRepositoryProvider);
    
    final completedByRule = <String, SearchResultWithFailure>{};
    final errors = <String>[];

    try {
      // 🔥 核心改进：使用 await for 消费流，谁先回谁先展示
      await for (final response in repo.searchAllStream(keyword, rules)) {
        // 如果用户在这期间又发起了新搜索，直接中断旧的流
        if (token != _currentSearchToken) return;

        completedByRule[response.rule.id] = response;
        final orderedResponses = completedByRule.values.toList()
          ..sort((a, b) {
            final tier = a.rule.tier.compareTo(b.rule.tier);
            return tier != 0 ? tier : b.rule.trustScore.compareTo(a.rule.trustScore);
          });
        final uniqueResults = <SearchResult>[];
        final seenTitles = <String>{};
        for (final item in orderedResponses) {
          for (final result in item.results) {
            final cleanTitle = result.title.replaceAll(RegExp(r'\s+'), '').toLowerCase();
            if (seenTitles.add(cleanTitle)) uniqueResults.add(result);
          }
        }

        // 2. 处理错误信息
        if (response.failure != null) {
          if (response.failure is ChallengeFailure) {
            errors.add('[${response.ruleName}] 需要人机验证或防爬拦截');
          } else {
            errors.add('[${response.ruleName}] ${response.failure!.message}');
          }
          ref.read(searchErrorsProvider.notifier).state = List.from(errors);
        }

        // 3. 实时更新 UI（每次只要有新源返回，就刷新列表）
        state = AsyncData(List.from(uniqueResults));
      }
    } catch (e) {
      if (token == _currentSearchToken && completedByRule.isEmpty) {
        state = AsyncError(e.toString(), StackTrace.current);
      }
    } finally {
      if (token == _currentSearchToken && completedByRule.values.every((item) => item.results.isEmpty) && errors.isNotEmpty) {
        // 如果全部失败且没有结果，也保持空列表，让顶部错误面板展示
        state = const AsyncData([]);
      }
    }
  }
}
