import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'exceptions.dart';

class MediaSniffer {
  static final _videoRegex = RegExp(r'\.(m3u8|mp4|flv|avi|mkv)(\?|$)', caseSensitive: false);

  Future<String> sniffMediaUrl(String pageUrl, {Duration timeout = const Duration(seconds: 25)}) async {
    final completer = Completer<String>();
    HeadlessInAppWebView? webView;
    bool isDisposed = false;

    void disposeWebView() async {
      if (webView != null && !isDisposed) {
        isDisposed = true;
        try { await webView.dispose(); } catch (_) {}
      }
    }

    try {
      webView = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(pageUrl)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          mediaPlaybackRequiresUserGesture: false,
          useShouldInterceptRequest: true,
          userAgent: 'Mozilla/5.0 (Linux; Android 13; SM-G998B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        ),
        onWebViewCreated: (controller) {
          // 🔥 核心注入：注册 JS 通道，接收前端 hook 到的数据
          controller.addJavaScriptHandler(
            handlerName: 'interceptUrl',
            callback: (args) {
              final url = args[0].toString();
              if (_videoRegex.hasMatch(url) && !completer.isCompleted) {
                debugPrint('[MediaSniffer] 🎯 JS Injection 捕获到: $url');
                completer.complete(url);
                disposeWebView();
              }
              return null;
            },
          );
        },
        // 基础网络层拦截
        shouldInterceptRequest: (controller, request) async {
          final url = request.url.toString();
          if (_videoRegex.hasMatch(url) && !completer.isCompleted) {
            debugPrint('[MediaSniffer] 🎯 Network 拦截到: $url');
            completer.complete(url);
            disposeWebView();
          }
          return null;
        },
        // 🔥 核心注入：页面加载完后立即执行劫持代码
        onLoadStop: (controller, url) async {
          const jsCode = """
            (function() {
              // 劫持 Fetch
              var originalFetch = window.fetch;
              window.fetch = function() {
                var url = arguments[0];
                if (typeof url === 'string') {
                  window.flutter_inappwebview.callHandler('interceptUrl', url);
                }
                return originalFetch.apply(this, arguments);
              };
              
              // 劫持 XHR
              var originalOpen = XMLHttpRequest.prototype.open;
              XMLHttpRequest.prototype.open = function(method, url) {
                if (typeof url === 'string') {
                  window.flutter_inappwebview.callHandler('interceptUrl', url);
                }
                return originalOpen.apply(this, arguments);
              };
            })();
          """;
          try {
            await controller.evaluateJavascript(source: jsCode);
            debugPrint('[MediaSniffer] JS 劫持代码注入成功');
          } catch (e) {
            debugPrint('[MediaSniffer] JS 注入失败: $e');
          }
        },
      );

      await webView.run();

      return await completer.future.timeout(
        timeout,
        onTimeout: () {
          disposeWebView();
          throw NetworkException('嗅探超时，未找到有效的视频流');
        },
      );
    } catch (e) {
      disposeWebView();
      if (e is AppException) rethrow;
      throw NetworkException('嗅探异常: $e');
    } finally {
      disposeWebView();
    }
  }
}
