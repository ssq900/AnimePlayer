import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/errors/app_failure.dart'; // 🔥 确保引入
import '../../core/providers.dart';
import '../../models/rule.dart';
import '../../services/xpath_service.dart'; // SearchResult 模型在这里
import 'search_repository.dart';

final searchProvider = AsyncNotifierProvider<SearchNotifier, List<SearchResult>>(SearchNotifier.new);

// 用于在 UI 上展示错误面板
final searchErrorsProvider = StateProvider<List<String>>((ref) => []);

class SearchNotifier extends AsyncNotifier<List<SearchResult>> {
  @override
  Future<List<SearchResult>> build() async => [];

  Future<void> search(String keyword, List<AnimeRule> rules) async {
    state = const AsyncLoading();
    ref.read(searchErrorsProvider.notifier).state = [];

    final repo = ref.read(searchRepositoryProvider);
    final responses = await repo.searchAll(keyword, rules);

    final uniqueResults = <SearchResult>[];
    final seenTitles = <String>{};
    final errors = <String>[];

    for (int i = 0; i < responses.length; i++) {
      final resp = responses[i];
      final ruleName = rules[i].name;

      // 去重
      for (final res in resp.results) {
        final cleanTitle = res.title.replaceAll(RegExp(r'\s+'), '').toLowerCase();
        if (!seenTitles.contains(cleanTitle)) {
          seenTitles.add(cleanTitle);
          uniqueResults.add(res);
        }
      }

      // 收集错误信息
      if (resp.failure != null) {
        if (resp.failure is ChallengeFailure) {
          errors.add('[$ruleName] 需要人机验证或防爬拦截');
        } else {
          errors.add('[$ruleName] ${resp.failure!.message}');
        }
      }
    }

    ref.read(searchErrorsProvider.notifier).state = errors;

    if (uniqueResults.isEmpty && errors.isNotEmpty) {
      state = AsyncError(errors.join('\n'), StackTrace.current);
    } else {
      state = AsyncData(uniqueResults);
    }
  }
}
