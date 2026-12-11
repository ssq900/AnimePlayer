import '../models/rule.dart';

abstract class RuleRepository {
  Future<List<AnimeRule>> loadRules();
  Future<void> saveRules(List<AnimeRule> rules);
  Future<bool> upsertRule(AnimeRule rule);
  Future<bool> deleteRule(String ruleId);
  
  /// 从 Kazumi 仓库拉取索引
  Future<List<Map<String, dynamic>>> fetchKazumiIndex();
  
  /// 下载并转换指定的 Kazumi 规则
  Future<AnimeRule> downloadKazumiRule(String fileName, String ruleName);
}
