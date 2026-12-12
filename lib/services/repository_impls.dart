import '../domain/rule_repository.dart';
import '../domain/sync_repository.dart';
import '../domain/danmaku_repository.dart';
import '../models/rule.dart';
import 'storage_service.dart';
import 'kazumi_service.dart';
import 'sync_service.dart';
import 'danmaku_provider.dart';

// ==================== 规则仓储实现 ====================
class RuleRepositoryImpl implements RuleRepository {
  final StorageService _storage;
  final KazumiService _kazumi;

  RuleRepositoryImpl(this._storage, this._kazumi);

  @override
  Future<List<AnimeRule>> loadRules() => _storage.loadRules();

  @override
  Future<void> saveRules(List<AnimeRule> rules) => _storage.saveRules(rules);

  @override
  Future<bool> upsertRule(AnimeRule rule) => _storage.upsertRule(rule);

  @override
  Future<bool> deleteRule(String ruleId) => _storage.deleteRule(ruleId);

  @override
  Future<List<Map<String, dynamic>>> fetchKazumiIndex() => _kazumi.fetchRuleIndex();

  @override
  Future<AnimeRule> downloadKazumiRule(String fileName, String ruleName) async {
    final detail = await _kazumi.fetchRuleDetail(fileName);
    final converted = _kazumi.convertKazumiRule(detail);
    
    final newRule = AnimeRule(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: converted['name'] ?? ruleName,
      baseUrl: converted['baseUrl'] ?? '',
      searchSelector: converted['searchSelector'] ?? '',
      animeLinkSelector: converted['animeLinkSelector'] ?? '',
      searchNameSelector: converted['searchNameSelector'] ?? '',
      searchResultSelector: converted['searchResultSelector'] ?? '',
      episodeListSelector: converted['episodeListSelector'] ?? '',
      chapterRoadsSelector: converted['chapterRoadsSelector'] ?? '',
      chapterResultSelector: converted['chapterResultSelector'] ?? '',
      episodeLinkSelector: converted['episodeLinkSelector'] ?? '',
      searchUrl: converted['searchUrl'] ?? '',
    );
    newRule.validate();
    return newRule;
  }
}

// ==================== 同步仓储实现 ====================
class SyncRepositoryImpl implements SyncRepository {
  @override
  Future<void> backup({bool force = false}) => SyncService.backupData(force: force);

  @override
  Future<void> restore() => SyncService.restoreData();
}

// ==================== 弹幕仓储实现 ====================
class DanmakuRepositoryImpl implements DanmakuRepository {
  final List<DanmakuProvider> _providers;

  DanmakuRepositoryImpl(this._providers);

  @override
  Future<List<DanmakuItem>> loadAggregatedDanmaku(String animeTitle, int episode) async {
    final futures = _providers.map((p) => p.fetch(animeTitle, episode)).toList();
    final results = await Future.wait(futures);

    final allItems = <DanmakuItem>[];
    final seenTexts = <String>{};

    for (final list in results) {
      if (list == null) continue;
      for (final item in list.items) {
        final key = '${item.time.toInt()}_${item.text}';
        if (!seenTexts.contains(key)) {
          seenTexts.add(key);
          allItems.add(item);
        }
      }
    }
    allItems.sort((a, b) => a.time.compareTo(b.time));
    return allItems;
  }
}
