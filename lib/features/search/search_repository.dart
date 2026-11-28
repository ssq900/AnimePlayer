import 'dart:async';
import '../../core/errors/app_failure.dart'; // 🔥 确保引入
import '../../models/rule.dart';
import '../../services/selector_engine.dart';
import '../../services/exceptions.dart';

class SearchResultWithFailure {
  final List<SearchResult> results;
  final AppFailure? failure;
  
  SearchResultWithFailure(this.results, [this.failure]);
}

class SearchRepository {
  final SelectorEngine _engine;
  final _pool = ConcurrentPool(maxConcurrent: 5);

  SearchRepository(this._engine);

  Future<List<SearchResultWithFailure>> searchAll(String keyword, List<AnimeRule> rules) async {
    final futures = rules.map((rule) {
      return _pool.run(() async {
        try {
          final list = await _engine.search(rule, keyword).timeout(const Duration(seconds: 15));
          return SearchResultWithFailure(list);
        } on TimeoutException {
          return SearchResultWithFailure([], NetworkFailure('搜索超时'));
        } on AppException catch (e) {
          // 捕获底层抛出的异常
          return SearchResultWithFailure([], SourceUnavailableFailure(e.message));
        } catch (e) {
          final msg = e.toString();
          if (msg.contains('验证') || msg.contains('403')) {
            return SearchResultWithFailure([], ChallengeFailure());
          } else if (msg.contains('解析') || msg.contains('XPath') || msg.contains('CSS')) {
            return SearchResultWithFailure([], ParseFailure(msg));
          }
          return SearchResultWithFailure([], SourceUnavailableFailure(msg));
        }
      });
    }).toList();

    return Future.wait(futures);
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
