import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/selector_engine.dart';
import '../services/storage_service.dart';
import '../services/kazumi_service.dart';
import '../services/repository_impls.dart';
import '../services/danmaku_provider.dart';
import '../features/search/search_repository.dart';
import '../domain/rule_repository.dart';
import '../domain/sync_repository.dart';
import '../domain/danmaku_repository.dart';

// 1. 基础服务层
final selectorEngineProvider = Provider<SelectorEngine>((ref) => SelectorEngine());
final storageServiceProvider = Provider<StorageService>((ref) => StorageService());
final kazumiServiceProvider = Provider<KazumiService>((ref) => KazumiService());

// 2. Domain 仓储层（UI 以后只依赖这几个）
final ruleRepositoryProvider = Provider<RuleRepository>((ref) {
  return RuleRepositoryImpl(
    ref.watch(storageServiceProvider),
    ref.watch(kazumiServiceProvider),
  );
});

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return SyncRepositoryImpl();
});

final danmakuRepositoryProvider = Provider<DanmakuRepository>((ref) {
  return DanmakuRepositoryImpl([
    LocalJsonProvider(),
    DandanplayProvider(),
  ]);
});

// 3. 聚合搜索层（保持原有逻辑）
final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(
    ref.watch(selectorEngineProvider),
    ref.watch(storageServiceProvider),
  );
});
