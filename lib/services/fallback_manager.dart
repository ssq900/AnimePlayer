import 'dart:async';
import '../models/rule.dart';

class FailureRecord {
  final String url;
  final String reason;
  final DateTime at;
  FailureRecord(this.url, this.reason, this.at);
}

class FallbackManager {
  final List<SearchResult> _candidates;
  final Set<String> _triedUrls = {};
  final Map<String, List<FailureRecord>> _failureLog = {};
  final int maxRetries;

  FallbackManager(List<SearchResult> candidates, {this.maxRetries = 2}) : _candidates = List.from(candidates) {
    // 🔥 核心改进：排序规则从 "只看 TrustScore" 变为 "Tier 优先，TrustScore 次之"
    _candidates.sort((a, b) {
      final tierCmp = a.rule.tier.compareTo(b.rule.tier);
      if (tierCmp != 0) return tierCmp;
      return b.rule.trustScore.compareTo(a.rule.trustScore);
    });
  }

  Future<SearchResult?> getNextCandidate(String currentUrl) async {
    for (var result in _candidates) {
      if (result.link == currentUrl) continue; // 不换回当前源
      if (_triedUrls.contains(result.link)) continue;

      // 检查近期失败记录，如果 5 分钟内连续失败 2 次，直接跳过
      final failures = _failureLog[result.link] ?? [];
      final recentFailures = failures.where((f) => DateTime.now().difference(f.at).inMinutes < 5).length;
      if (recentFailures >= 2) {
        _triedUrls.add(result.link);
        continue; 
      }

      // 简单探活
      if (_isDirectLink(result.link)) {
        final isAlive = await _probeLink(result.link);
        if (!isAlive) {
          _recordFailure(result.link, '探活失败');
          _triedUrls.add(result.link);
          continue;
        }
      }

      return result;
    }
    return null; // 没有候选源了
  }

  void _recordFailure(String url, String reason) {
    _failureLog.putIfAbsent(url, () => []).add(FailureRecord(url, reason, DateTime.now()));
  }

  bool _isDirectLink(String url) {
    return url.contains('.m3u8') || url.contains('.mp4');
  }

  Future<bool> _probeLink(String url) async {
    try {
      final resp = await http.head(Uri.parse(url)).timeout(const Duration(seconds: 5));
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
