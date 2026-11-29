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

    // 1. 移除前缀 //
    if (css.startsWith('//')) css = css.substring(2);
    if (css.startsWith('/')) css = css.substring(1);

    // 2. 替换包含谓词 [contains(@class, 'xxx')]
    css = css.replaceAllMapped(
      RegExp(r"\[contains\(@class,\s*['""]([^'""]+)['""]\)\]"),
      (match) {
        final classes = match.group(1)!.trim().split(RegExp(r'\s+'));
        return classes.map((c) => '.$c').join('');
      },
    );

    // 3. 替换严格谓词 [@class='xxx']
    css = css.replaceAllMapped(
      RegExp(r"\[@class\s*=\s*['""]([^'""]+)['""]\]"),
      (match) => '.${match.group(1)!.trim().replaceAll(' ', '.')}',
    );

    // 4. 替换 ID 谓词 [@id='xxx']
    css = css.replaceAllMapped(
      RegExp(r"\[@id\s*=\s*['""]([^'""]+)['""]\]"),
      (match) => '#${match.group(1)!.trim()}',
    );

    // 5. 替换层级分隔符 / 为空格（CSS 后代选择器）
    css = css.replaceAll('/', ' ');

    // 6. 清理多余空格
    css = css.replaceAll(RegExp(r'\s+'), ' ').trim();

    return css;
  }
}
