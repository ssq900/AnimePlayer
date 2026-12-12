import 'media_sniffer.dart';

abstract class MediaResolver {
  Future<ResolvedMedia> resolve(String pageUrl);
}

// 默认实现，内部调用 WebView 嗅探
class WebViewMediaResolver implements MediaResolver {
  @override
  Future<ResolvedMedia> resolve(String pageUrl) async {
    final sniffer = MediaSniffer();
    return await sniffer.sniffMediaUrl(pageUrl);
  }
}
