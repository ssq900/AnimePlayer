import 'dart:async';
import '../../core/errors/app_failure.dart';
import '../../models/rule.dart';
import '../../services/selector_engine.dart';
import '../../services/exceptions.dart';
import '../../services/storage_service.dart';

class SearchResultWithFailure {
  final List<SearchResult> results;
  final AppFailure? failure;
  final String ruleName; // 🔥 携带源名称，方便 UI 实时展示
  
  SearchResultWithFailure(this.results, this.ruleName, [this.failure]);
}

class SearchRepository {
  final SelectorEngine _engine;
  final StorageService _storage;
  final _pool = ConcurrentPool(maxConcurrent: 5);

  SearchRepository(this._engine, this._storage);

  /// 🔥 核心改进：返回 Stream，每个源完成时立即发射结果
  Stream<SearchResultWithFailure> searchAllStream(String keyword, List<AnimeRule> rules) async* {
    final now = DateTime.now().millisecondsSinceEpoch;

    // 前置过滤坏源（连续失败 >= 3 次的源直接跳过）
    final activeRules = rules.where((rule) {
      if (rule.failCount >= 3 && (now - rule.lastSuccessTime) > 24 * 60 * 60 * 1000) {
        return false;
      }
      return true;
    }).toList();

    if (activeRules.isEmpty) {
      yield* Stream.empty();
      return;
    }

    final controller = StreamController<SearchResultWithFailure>();
    int pending = activeRules.length;

    for (final rule in activeRules) {
      _pool.run(() async {
        SearchResultWithFailure result;
        try {
          final list = await _engine.search(rule, keyword).timeout(const Duration(seconds: 15));
          await _updateRuleHealth(rule, success: true);
          result = SearchResultWithFailure(list, rule.name);
        } on TimeoutException {
          await _updateRuleHealth(rule, success: false, errorMsg: '搜索超时');
          result = SearchResultWithFailure([], rule.name, NetworkFailure('搜索超时'));
        } on AppException catch (e) {
          await _updateRuleHealth(rule, success: false, errorMsg: e.message);
          result = SearchResultWithFailure([], rule.name, SourceUnavailableFailure(e.message));
        } catch (e) {
          final msg = e.toString();
          await _updateRuleHealth(rule, success: false, errorMsg: msg);
          if (msg.contains('验证') || msg.contains('403')) {
            result = SearchResultWithFailure([], rule.name, ChallengeFailure());
          } else if (msg.contains('解析') || msg.contains('XPath') || msg.contains('CSS')) {
            result = SearchResultWithFailure([], rule.name, ParseFailure(msg, ParseStage.searchItems));
          } else {
            result = SearchResultWithFailure([], rule.name, SourceUnavailableFailure(msg));
          }
        }

        // 完成一个源，推送到流中
        controller.add(result);
        pending--;
        if (pending == 0) {
          await controller.close();
        }
      });
    }

    yield* controller.stream;
  }

  // Health updates are applied to the latest persisted record, never the stale search snapshot.
  Future<void> _updateRuleHealth(AnimeRule rule, {required bool success, String? errorMsg}) async {
    await _storage.updateRuleHealth(
      rule.id,
      success: success,
      errorMsg: errorMsg,
    );
  }
}

class ConcurrentPool {
  final int maxConcurrent;
  int _running = 0;
  final _queue = <void Function()>[];

  ConcurrentPool({this.maxConcurrent = 5});

  Future<T> run<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    void execute() {
      _running++;
      task().then((value) => completer.complete(value))
          .catchError((e, st) => completer.completeError(e, st))
          .whenComplete(() {
        _running--;
        _drain();
      });
    }
    _queue.add(execute);
    _drain();
    return completer.future;
  }

  void _drain() {
    while (_running < maxConcurrent && _queue.isNotEmpty) {
      _queue.removeAt(0)();
    }
  }
}
