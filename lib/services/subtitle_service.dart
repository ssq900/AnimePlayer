import 'dart:io';

class SubtitleItem {
  final Duration start;
  final Duration end;
  final String text;

  SubtitleItem({required this.start, required this.end, required this.text});
}

class SubtitleService {
  /// 从本地文件加载并解析字幕
  static Future<List<SubtitleItem>> loadFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return [];
    
    final content = await file.readAsString();
    return parseSubtitleContent(content);
  }

  /// 解析 SRT 或 VTT 格式的字幕
  static List<SubtitleItem> parseSubtitleContent(String content) {
    if (content.contains('[Events]') && content.contains('Dialogue:')) return _parseAss(content);
    final List<SubtitleItem> subtitles = [];
    
    // 将 Windows 换行符统一为 \n
    final normalized = content.replaceAll('\r\n', '\n');
    final blocks = normalized.split('\n\n');

    for (final block in blocks) {
      final lines = block.trim().split('\n');
      if (lines.isEmpty) continue;

      // 寻找包含 "-->" 的时间轴行
      String? timeLine;
      int timeLineIndex = -1;
      for (int i = 0; i < lines.length; i++) {
        if (lines[i].contains('-->')) {
          timeLine = lines[i];
          timeLineIndex = i;
          break;
        }
      }

      if (timeLine == null || timeLineIndex == -1) continue;

      // 解析时间：00:00:01,000 --> 00:00:04,000 或 00:00:01.000 --> 00:00:04.000
      final timeParts = timeLine.split('-->');
      if (timeParts.length != 2) continue;

      final start = _parseTime(timeParts[0].trim());
      final end = _parseTime(timeParts[1].trim());

      // 时间轴之后的所有行都是字幕文本
      final textLines = lines.sublist(timeLineIndex + 1);
      final text = textLines.join('\n').replaceAll(RegExp(r'<[^>]*>'), ''); // 移除 HTML 标签

      if (text.isNotEmpty) {
        subtitles.add(SubtitleItem(start: start, end: end, text: text));
      }
    }

    return subtitles;
  }

  static List<SubtitleItem> _parseAss(String content) {
    final result = <SubtitleItem>[];
    for (final line in content.split('\n')) {
      if (!line.startsWith('Dialogue:')) continue;
      final fields = line.substring('Dialogue:'.length).trim().split(',');
      if (fields.length < 10) continue;
      final start = _parseAssTime(fields[1].trim());
      final end = _parseAssTime(fields[2].trim());
      final text = fields.skip(9).join(',').replaceAll(r'\N', '\n')
          .replaceAll(r'\n', '\n').replaceAll(RegExp(r'\{[^}]*\}'), '').trim();
      if (text.isNotEmpty && end > start) {
        result.add(SubtitleItem(start: start, end: end, text: text));
      }
    }
    return result;
  }

  static Duration _parseAssTime(String value) {
    final parts = value.split(':');
    if (parts.length != 3) return Duration.zero;
    final seconds = parts[2].split('.');
    final centiseconds = seconds.length > 1
        ? int.tryParse(seconds[1].padRight(2, '0').substring(0, 2)) ?? 0
        : 0;
    return Duration(hours: int.tryParse(parts[0]) ?? 0,
      minutes: int.tryParse(parts[1]) ?? 0,
      seconds: int.tryParse(seconds[0]) ?? 0,
      milliseconds: centiseconds * 10);
  }

  static Duration _parseTime(String timeStr) {
    // 兼容逗号和点号
    final cleanStr = timeStr.replaceAll(',', '.');
    final parts = cleanStr.split(':');
    if (parts.length != 3) return Duration.zero;

    final hours = int.tryParse(parts[0]) ?? 0;
    final minutes = int.tryParse(parts[1]) ?? 0;
    
    final secParts = parts[2].split('.');
    final seconds = int.tryParse(secParts[0]) ?? 0;
    final milliseconds = secParts.length > 1 ? int.tryParse(secParts[1].padRight(3, '0').substring(0, 3)) ?? 0 : 0;

    return Duration(hours: hours, minutes: minutes, seconds: seconds, milliseconds: milliseconds);
  }
}
