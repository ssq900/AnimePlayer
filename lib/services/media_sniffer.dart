import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'exceptions.dart';

class MediaSniffer {
  // 匹配常见的视频流特征
  static final _videoRegex = RegExp(r'\.(m3u8|mp4|flv|avi|mkv)(\?|$)', caseSensitive: false);

  /// 嗅探网页中的真实视频流地址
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
          // 🔥 修复：开启请求拦截
          useShouldInterceptRequest: true,
          userAgent: 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        ),
        // 🔥 修复：将拦截逻辑移到构造参数中
        shouldInterceptRequest: (controller, request) async {
          final url = request.url.toString();
          
          // 排除图片、样式、脚本
          if (url.contains('.css') || url.contains('.js') || url.contains('.png') || url.contains('.jpg')) {
            return null;
          }

          // 检查是否为媒体流
          if (_videoRegex.hasMatch(url)) {
            debugPrint('[MediaSniffer] 🎯 捕获到媒体流: $url');
            
            if (!completer.isCompleted) {
              completer.complete(url);
              disposeWebView(); // 拿到后立即销毁，防止内存泄漏
            }
          }
          return null; // 放行请求
        },
        onReceivedError: (controller, request, error) {
          if (request.isForMainFrame == true && !completer.isCompleted) {
            completer.completeError(NetworkException('网页加载失败: ${error.description}'));
            disposeWebView();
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
