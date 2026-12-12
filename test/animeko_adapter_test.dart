import 'package:flutter_test/flutter_test.dart';
import 'package:anime_aggregator/utils/animeko_adapter.dart';

void main() {
  group('AnimekoAdapter', () {
    test('parses exportedMediaSourceDataList and indexed CSS selectors', () {
      final rules = AnimekoAdapter.convertMany({
        'exportedMediaSourceDataList': {
          'mediaSources': [
            {
              'factoryId': 'web-selector',
              'version': 2,
              'arguments': {
                'name': '示例动漫源',
                'searchConfig': {
                  'searchUrl': 'https://example.com/search?wd={keyword}',
                  'rawBaseUrl': '',
                  'subjectFormatId': 'indexed',
                  'selectorSubjectFormatIndexed': {
                    'selectNames': '.result .title',
                    'selectLinks': '.result a.cover'
                  },
                  'selectorChannelFormatNoChannel': {
                    'selectEpisodes': '.episodes a'
                  }
                }
              }
            }
          ]
        }
      });

      expect(rules, hasLength(1));
      expect(rules.single.name, '示例动漫源');
      expect(rules.single.baseUrl, 'https://example.com');
      expect(rules.single.searchUrl, 'https://example.com/search?wd={keyword}');
      expect(rules.single.searchSelectorCss, '.result a.cover');
      expect(rules.single.searchNameSelectorCss, '.result .title');
      expect(rules.single.episodeListSelectorCss, '.episodes a');
      expect(rules.single.isCssBased, isTrue);
    });

    test('parses a collection of multiple media sources', () {
      final rules = AnimekoAdapter.convertMany({
        'exportedMediaSourceDataList': {
          'mediaSources': [
            {
              'factoryId': 'web-selector',
              'arguments': {
                'name': 'one',
                'searchConfig': {
                  'searchUrl': 'https://one.example/search?q={keyword}',
                  'subjectFormatId': 'a',
                  'selectorSubjectFormatA': {'selectLists': '.items a'}
                }
              }
            },
            {
              'factoryId': 'web-selector',
              'arguments': {
                'name': 'two',
                'searchConfig': {
                  'searchUrl': 'https://two.example/search?q={keyword}',
                  'subjectFormatId': 'a',
                  'selectorSubjectFormatA': {'selectLists': '.items a'}
                }
              }
            }
          ]
        }
      });
      expect(rules.map((e) => e.name), ['one', 'two']);
    });
  });
}
