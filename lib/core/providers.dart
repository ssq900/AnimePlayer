import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/selector_engine.dart';
import '../services/storage_service.dart';
import '../services/webview_engine.dart';
import '../services/media_resolver.dart'; // 🔥 引入解耦的嗅探接口
import '../features/search/search_repository.dart';

// ==================== 基础服务层 ====================

// WebView 引擎（用于普通的 HTML 抓取降级）
final webViewEngineProvider = Provider<WebViewEngine>((ref) => InAppWebViewEngine());

// 媒体嗅探器（用于深度的视频流拦截）
final mediaResolverProvider = Provider<MediaResolver>((ref) => WebViewMediaResolver());

// 核心解析引擎，注入 WebView 引擎和媒体嗅探器
final selectorEngineProvider = Provider<SelectorEngine>((ref) {
  return SelectorEngine(
    resolver: ref.watch(mediaResolverProvider),
  );
});

// 本地存储服务
final storageServiceProvider = Provider<StorageService>((ref) => StorageService());


// ==================== Repository 层 ====================

// 🔥 核心修复：将 storageServiceProvider 注入进 SearchRepository
final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(
    ref.watch(selectorEngineProvider),
    ref.watch(storageServiceProvider), // 传入 Storage 用来记录源的健康度
  );
});
