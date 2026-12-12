import 'package:flutter_test/flutter_test.dart';
import 'package:anime_aggregator/services/subtitle_service.dart';

void main() {
  test('parses ASS/SSA dialogue timestamps and text', () {
    const ass = '[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\nDialogue: 0,0:00:01.25,0:00:03.50,Default,,0,0,0,,你好\\N世界';
    final subtitles = SubtitleService.parseSubtitleContent(ass);
    expect(subtitles, hasLength(1));
    expect(subtitles.single.start, const Duration(seconds: 1, milliseconds: 250));
    expect(subtitles.single.end, const Duration(seconds: 3, milliseconds: 500));
    expect(subtitles.single.text, '你好\n世界');
  });
}
