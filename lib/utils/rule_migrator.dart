import '../models/rule.dart';

class RuleMigrator {
  static AnimeRule migrateToCss(AnimeRule oldRule) {
    if (oldRule.isCssBased) return oldRule;

    return oldRule.copyWith(
      searchSelectorCss: _xpathToCss(oldRule.searchSelector),
      animeLinkSelectorCss: _xpathToCss(oldRule.animeLinkSelector),
      episodeListSelectorCss: _xpathToCss(oldRule.episodeListSelector),
      episodeLinkSelectorCss: _xpathToCss(oldRule.episodeLinkSelector),
      isCssBased: true, 
    );
  }

  static List<AnimeRule> migrateAll(List<AnimeRule> rules) {
    return rules.map((r) => migrateToCss(r)).toList();
  }

  static String _xpathToCss(String xpath) {
    if (xpath.trim().isEmpty) return '';

    String css = xpath.trim();
    if (css.startsWith('//')) css = css.substring(2);
    if (css.startsWith('/')) css = css.substring(1);

    // 仅转换最基础的 contains(@class) 和 @class
    css = css.replaceAllMapped(
      RegExp(r"""\[contains\(@class,\s*['"]([^'"]+)['"]\)\]"""),
      (match) => '.${match.group(1)!.trim().replaceAll(' ', '.')}',
    );

    css = css.replaceAllMapped(
      RegExp(r"""\[@class\s*=\s*['"]([^'"]+)['"]\]"""),
      (match) => '.${match.group(1)!.trim().replaceAll(' ', '.')}',
    );

    // 如果转换后还包含 [ 或 ]，说明有复杂谓语，直接放弃转换返回空，让引擎走原生 XPath
    if (css.contains('[') || css.contains(']') || css.contains('contains')) {
      return '';
    }

    css = css.replaceAll('/', ' ');
    return css.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
