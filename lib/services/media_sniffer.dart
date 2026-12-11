import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'exceptions.dart';

class ResolvedMedia {
  final String url;
  final Map<String, String> headers;

  const ResolvedMedia({required this.url, this.headers = const {}});
}

class MediaSniffer {
  static final _videoRegex = RegExp(r'\.(m3u8|mp4|flv|avi|mkv)(\?|$)', caseSensitive: false);

  Future<ResolvedMedia> sniffMediaUrl(String pageUrl, {Duration timeout = const Duration(seconds: 25)}) async {
    final completer = Completer<ResolvedMedia>();
    HeadlessInAppWebView? webView;
    bool isDisposed = false;

    void safeDispose() {
      if (webView != null && !isDisposed) {
        isDisposed = true;
        try { webView.dispose(); } catch (_) {}
      }
    }

    try {
      webView = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(pageUrl)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          mediaPlaybackRequiresUserGesture: false,
          useShouldInterceptRequest: true,
          userAgent: 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        ),
        onWebViewCreated: (controller) {
          controller.addJavaScriptHandler(
            handlerName: 'interceptUrl',
            callback: (args) {
              final url = args[0].toString();
              if (_videoRegex.hasMatch(url) && !completer.isCompleted) {
                debugPrint('[MediaSniffer] 🎯 捕获到媒体流，立即销毁 WebView: $url');
                completer.complete(ResolvedMedia(
                  url: url,
                  headers: {
                    'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
                    'Referer': pageUrl,
                  },
                ));
                safeDispose(); // 🔥 抓到瞬间就杀
              }
              return null;
            },
          );
        },
        shouldInterceptRequest: (controller, request) async {
          final url = request.url.toString();
          if (_videoRegex.hasMatch(url) && !completer.isCompleted) {
            debugPrint('[MediaSniffer] 🎯 网络拦截到媒体流，立即销毁 WebView: $url');
            final headers = <String, String>{};
            const forwardedHeaders = {
              'user-agent', 'referer', 'origin', 'cookie',
              'authorization', 'accept', 'accept-language',
            };
            request.headers?.forEach((key, value) {
              if (forwardedHeaders.contains(key.toLowerCase()) && value.isNotEmpty) {
                headers[key] = value;
              }
            });
            headers.putIfAbsent('User-Agent', () =>
                'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36');
            headers.putIfAbsent('Referer', () => pageUrl);
            completer.complete(ResolvedMedia(url: url, headers: headers));
            safeDispose(); // 🔥 抓到瞬间就杀
          }
          return null;
        },
        onLoadStop: (controller, url) async {
          // 注入劫持脚本
          const jsCode = """
            (function() {
              var originalFetch = window.fetch;
              window.fetch = function() {
                var url = arguments[0];
                if (typeof url === 'string') window.flutter_inappwebview.callHandler('interceptUrl', url);
                return originalFetch.apply(this, arguments);
              };
              var originalOpen = XMLHttpRequest.prototype.open;
              XMLHttpRequest.prototype.open = function(method, url) {
                if (typeof url === 'string') window.flutter_inappwebview.callHandler('interceptUrl', url);
                return originalOpen.apply(this, arguments);
              };
            })();
          """;
          try {
            await controller.evaluateJavascript(source: jsCode);
          } catch (e) {}
        },
      );

      await webView.run();

      return await completer.future.timeout(
        timeout,
        onTimeout: () {
          safeDispose();
          throw NetworkException('嗅探超时，未找到有效的视频流');
        },
      );
    } catch (e) {
      safeDispose();
      if (e is AppException) rethrow;
      throw NetworkException('嗅探异常: $e');
    } finally {
      safeDispose(); // 保底：无论如何，最后都要销毁
    }
  }
}
