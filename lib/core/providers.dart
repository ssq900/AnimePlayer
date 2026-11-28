import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/selector_engine.dart';
import '../services/storage_service.dart';
import '../features/search/search_repository.dart';

final selectorEngineProvider = Provider<SelectorEngine>((ref) => SelectorEngine());
final storageServiceProvider = Provider<StorageService>((ref) => StorageService());

// 🔥 修复：SearchRepository 只接收 SelectorEngine 这一个参数
final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(ref.watch(selectorEngineProvider));
});
