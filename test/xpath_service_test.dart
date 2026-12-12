import 'package:flutter_test/flutter_test.dart';
import 'package:anime_aggregator/services/kazumi_service.dart';
import 'package:anime_aggregator/services/exceptions.dart';

void main() {
  group('Kazumi rule conversion', () {
    final service = KazumiService();

    test('maps result item and title selectors independently', () {
      final converted = service.convertKazumiRule({
        'name': 'test source',
        'searchURL': 'https://example.com/search?wd=@keyword',
        'searchList': '//div[@class="result-list"]',
        'chapterRoads': '//div[@class="episode-roads"]',
        'searchResult': './/a[@class="result-item"]',
        'searchName': './/span[@class="title"]',
        'chapterResult': '//div[@class="episodes"]',
        'episodeLink': '//video',
      });
      expect(converted['searchUrl'], 'https://example.com/search?wd={keyword}');
      expect(converted['searchSelector'], '//div[@class="result-list"]');
      expect(converted['chapterRoadsSelector'], '//div[@class="episode-roads"]');
      expect(converted['animeLinkSelector'], './/a[@class="result-item"]');
      expect(converted['searchNameSelector'], './/span[@class="title"]');
      expect(converted['episodeListSelector'], '//div[@class="episodes"]');
    });

    test('rejects a rule missing the result item selector', () {
      expect(() => service.convertKazumiRule({
        'searchURL': 'https://example.com/search',
        'searchList': '//div',
        'searchName': './/span',
      }), throwsA(isA<RuleFormatException>()));
    });
  });
}
