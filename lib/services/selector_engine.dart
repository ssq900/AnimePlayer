import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:html/dom.dart' as dom;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart' as xml;
import 'package:xml/xpath.dart';
import '../models/rule.dart';
import '../utils/json_path_util.dart';
import 'exceptions.dart';
import 'media_sniffer.dart';

extension XmlNodeExt on xml.XmlNode {
  String get textContent {
    return descendants.whereType<xml.XmlText>().map((n) => n.value).join();
  }
}

class SelectorEngine {
  // 使用更真实的移动端 User-Agent
  static const _httpHeaders = {
    'User-Agent': 'Mozilla/5.0 (Linux; Android 13; SM-G998B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
  };

  Future<String> fetchHtml(
    String url, {
    String? waitForSelector,
    Duration timeout = const Duration(seconds: 25),
    String strategy = 'direct',
  }) async {
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      throw NetworkException('非法的协议请求: 仅支持 HTTP/HTTPS');
    }

    if (strategy == 'webview' || strategy == 'iframe') {
      return _fetchWithWebView(url, waitForSelector: waitForSelector, timeout: timeout);
    }

    try {
      final resp = await http.get(Uri.parse(url), headers: _httpHeaders).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final body = utf8.decode(resp.bodyBytes, allowMalformed: true);
        if (!body.contains('cf-browser-verification') && body.length > 1000) {
          return body;
        }
      }
    } catch (e) {
      debugPrint('[SelectorEngine] HTTP probe failed: $e');
    }

    return _fetchWithWebView(url, waitForSelector: waitForSelector, timeout: timeout);
  }

  Future<String> _fetchWithWebView(
    String url, {
    String? waitForSelector,
    required Duration timeout,
  }) async {
    final completer = Completer<String>();
    HeadlessInAppWebView? webView;
    bool isDisposed = false;

    try {
      webView = HeadlessInAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(url)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          mixedContentMode: MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
          userAgent: _httpHeaders['User-Agent'],
        ),
        onLoadStop: (controller, pageUrl) async {
          if (completer.isCompleted) return;
          try {
            if (waitForSelector != null && waitForSelector.isNotEmpty) {
              final safeSelector = jsonEncode(waitForSelector.startsWith('//') ? 'body' : waitForSelector);
              for (int i = 0; i < 10; i++) {
                if (completer.isCompleted) return;
                final hasElement = await controller.evaluateJavascript(source: "document.querySelector($safeSelector) != null");
                if (hasElement == true) break;
                await Future.delayed(const Duration(milliseconds: 500));
              }
            } else {
              await Future.delayed(const Duration(milliseconds: 1500));
            }
            if (completer.isCompleted) return;
            final html = await controller.evaluateJavascript(source: "document.documentElement.outerHTML");
            if (html != null && !completer.isCompleted) completer.complete(html.toString());
          } catch (e) {
            if (!completer.isCompleted) completer.completeError(NetworkException("提取HTML失败: $e"));
          }
        },
        onReceivedError: (controller, request, error) {
          if (!completer.isCompleted && request.isForMainFrame == true) {
            completer.completeError(NetworkException("网页加载失败: ${error.description}"));
          }
        },
      );

      await webView.run();
      return await completer.future.timeout(
        timeout,
        onTimeout: () => throw NetworkException('网页加载超时 (>${timeout.inSeconds}s)'),
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw NetworkException('网络请求异常: $e');
    } finally {
      if (webView != null && !isDisposed) {
        isDisposed = true;
        try { await webView.dispose(); } catch (_) {}
      }
    }
  }

  Future<List<SearchResult>> search(AnimeRule rule, String keyword) async {
    if (rule.searchSelector.trim().isEmpty && rule.searchSelectorCss.trim().isEmpty && rule.searchUrl.trim().isEmpty) {
      throw ParseException('规则错误: 搜索URL或容器选择器为空');
    }

    final encoded = Uri.encodeComponent(keyword);
    String searchUrl = rule.searchUrl.isNotEmpty ? rule.searchUrl : rule.baseUrl;
    
    if (searchUrl.contains('{keyword}')) {
      searchUrl = searchUrl.replaceAll('{keyword}', encoded);
    } else {
      searchUrl = '$searchUrl${searchUrl.contains('?') ? '&' : '?'}wd=$encoded';
    }

    final rawHtml = await fetchHtml(searchUrl, strategy: rule.fetchStrategy);

    if (rule.isJsonBased) return _searchWithJson(rawHtml, rule, keyword);
    if (rule.isCssBased && rule.searchSelectorCss.isNotEmpty) return _searchWithCss(rawHtml, rule, keyword);
    return _searchWithXPath(rawHtml, rule, keyword);
  }

  List<SearchResult> _searchWithJson(String rawJson, AnimeRule rule, String keyword) {
    try {
      final data = jsonDecode(rawJson);
      final listData = JsonPathUtil.extractList(data, rule.searchSelectorCss);
      if (listData.isEmpty) throw ParseException('JSON 列表中未找到数据');
      final results = <SearchResult>[];
      for (final item in listData) {
        final title = JsonPathUtil.extractString(item, rule.animeLinkSelectorCss);
        final link = JsonPathUtil.extractString(item, rule.episodeListSelectorCss);
        if (title.isEmpty || link.isEmpty) continue;
        results.add(SearchResult(title: title.replaceAll(RegExp(r'\s+'), ' ').trim(), link: _absolute(rule.baseUrl, link), rule: rule));
      }
      return results;
    } catch (e) {
      throw ParseException('JSON 解析失败: $e');
    }
  }

  List<SearchResult> _searchWithCss(String rawHtml, AnimeRule rule, String keyword) {
    final doc = html_parser.parse(rawHtml);
    final containers = doc.querySelectorAll(rule.searchSelectorCss);
    if (containers.isEmpty) throw ParseException('未找到搜索容器 (CSS)');

    final items = <dom.Element>[];
    if (rule.animeLinkSelectorCss.isNotEmpty) {
      for (final c in containers) {
        items.addAll(c.querySelectorAll(rule.animeLinkSelectorCss));
      }
    } else {
      items.addAll(containers);
    }
    return _filterAndMapCssResults(items, rule, keyword);
  }

  List<SearchResult> _searchWithXPath(String rawHtml, AnimeRule rule, String keyword) {
    final doc = _parseHtmlToXmlDoc(rawHtml);
    final containerNodes = doc.xpath(_normalizeXpath(rule.searchSelector));
    if (containerNodes.isEmpty) throw ParseException('未找到搜索容器 (XPath: ${rule.searchSelector})');

    List<xml.XmlNode> items = [];
    
    // 🔥 核心修复：正确处理相对路径
    String itemSelector = rule.searchResultSelector.isNotEmpty ? rule.searchResultSelector : rule.animeLinkSelector;
    
    if (itemSelector.isNotEmpty) {
      // 如果是以 / 或 // 开头，转为相对路径 ./
      String relativeSelector = itemSelector;
      if (relativeSelector.startsWith('//')) {
        relativeSelector = '.$relativeSelector'; // '//div' -> './/div'
      } else if (relativeSelector.startsWith('/')) {
        relativeSelector = '.$relativeSelector'; // '/div' -> './div'
      }
      
      try {
        final linkXpath = _normalizeXpath(relativeSelector);
        for (var node in containerNodes) {
          items.addAll(node.xpath(linkXpath));
        }
      } catch (e) {
        debugPrint('[SelectorEngine] 相对路径查询失败，降级为全局查询: $e');
        final linkXpath = _normalizeXpath(itemSelector);
        for (var node in containerNodes) {
          items.addAll(node.xpath(linkXpath));
        }
      }
    }
    if (items.isEmpty) items = containerNodes.toList();

    return _filterAndMapXmlResults(items, rule, keyword);
  }

  Future<List<EpisodeItem>> fetchEpisodes(AnimeRule rule, String detailUrl) async {
    if (rule.isJsonBased) return [];

    final rawHtml = await fetchHtml(detailUrl, strategy: rule.fetchStrategy);

    if (rule.isCssBased && rule.episodeListSelectorCss.isNotEmpty) {
      final doc = html_parser.parse(rawHtml);
      final nodes = doc.querySelectorAll(rule.episodeListSelectorCss);
      if (nodes.isEmpty) throw ParseException('未找到剧集列表 (CSS)');
      return nodes.map((el) => EpisodeItem(title: el.text.replaceAll(RegExp(r'\s+'), ' ').trim(), link: _absolute(rule.baseUrl, el.attributes['href'] ?? ''))).where((e) => e.link.isNotEmpty).toList();
    } else {
      String epSelector = rule.chapterResultSelector.isNotEmpty ? rule.chapterResultSelector : rule.episodeListSelector;
      if (epSelector.trim().isEmpty) throw ParseException('剧集列表选择器为空');
      final doc = _parseHtmlToXmlDoc(rawHtml);
      
      // 🔥 剧集同样处理相对路径
      final relativeEpSelector = epSelector.startsWith('/') ? '.$epSelector' : epSelector;
      
      if (rule.chapterRoadsSelector.isNotEmpty) {
        try {
          final roadNodes = doc.xpath(_normalizeXpath(rule.chapterRoadsSelector));
          if (roadNodes.isNotEmpty) {
            List<xml.XmlNode> eps = [];
            for (var road in roadNodes) {
              eps.addAll(road.xpath(_normalizeXpath(relativeEpSelector)));
            }
            if (eps.isNotEmpty) {
              return eps.whereType<xml.XmlElement>().map((el) => EpisodeItem(title: el.textContent.trim(), link: _absolute(rule.baseUrl, el.getAttribute('href') ?? ''))).where((e) => e.link.isNotEmpty).toList();
            }
          }
        } catch (_) {}
      }

      final nodes = doc.xpath(_normalizeXpath(epSelector));
      if (nodes.isEmpty) throw ParseException('未找到剧集列表');
      return nodes.whereType<xml.XmlElement>().map((el) => EpisodeItem(title: el.textContent.trim(), link: _absolute(rule.baseUrl, el.getAttribute('href') ?? ''))).where((e) => e.link.isNotEmpty).toList();
    }
  }

  Future<String> resolveEpisodeLink(AnimeRule rule, String episodeUrl) async {
    if (rule.episodeLinkSelector.trim().isNotEmpty || rule.episodeLinkSelectorCss.trim().isNotEmpty) {
      try {
        final rawHtml = await fetchHtml(episodeUrl, strategy: rule.fetchStrategy);
        String extractedUrl = episodeUrl;

        if (rule.isCssBased && rule.episodeLinkSelectorCss.isNotEmpty) {
          final doc = html_parser.parse(rawHtml);
          final el = doc.querySelector(rule.episodeLinkSelectorCss);
          if (el != null) extractedUrl = el.attributes['href'] ?? el.attributes['src'] ?? episodeUrl;
        } else {
          final doc = _parseHtmlToXmlDoc(rawHtml);
          final nodes = doc.xpath(_normalizeXpath(rule.episodeLinkSelector));
          final el = nodes.whereType<xml.XmlElement>().firstOrNull;
          if (el != null) extractedUrl = el.getAttribute('href') ?? el.getAttribute('src') ?? episodeUrl;
        }

        if (extractedUrl.contains('.m3u8') || extractedUrl.contains('.mp4')) {
          return _absolute(rule.baseUrl, extractedUrl);
        }
        episodeUrl = _absolute(rule.baseUrl, extractedUrl);
      } catch (e) {
        debugPrint('[SelectorEngine] 规则解析失败，降级嗅探: $e');
      }
    }

    final sniffer = MediaSniffer();
    return await sniffer.sniffMediaUrl(episodeUrl);
  }

  xml.XmlDocument parseHtml(String rawHtml) => _parseHtmlToXmlDoc(rawHtml);

  List<xml.XmlElement> findElements(xml.XmlNode context, String expr) {
    if (expr.trim().isEmpty) return [];
    try {
      return context.xpath(_normalizeXpath(expr)).whereType<xml.XmlElement>().toList();
    } catch (e) {
      return [];
    }
  }

  xml.XmlDocument _parseHtmlToXmlDoc(String rawHtml) {
    final htmlDoc = html_parser.parse(rawHtml);
    htmlDoc.querySelectorAll('script, style, iframe, noscript').forEach((e) => e.remove());
    String cleaned = htmlDoc.outerHtml;

    cleaned = cleaned
        .replaceAll('&nbsp;', '&#160;')
        .replaceAllMapped(RegExp(r'&(?!(amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);)'), (match) => '&amp;');

    final voidTags = r'img|br|hr|meta|link|input|source|area|base|col|embed|param|track|wbr';
    cleaned = cleaned.replaceAllMapped(
      RegExp('<$voidTags\\b([^>]*?)(?<!/)>', caseSensitive: false),
      (match) {
        String tag = match.group(0)!;
        if (tag.endsWith('/>')) return tag;
        return tag.substring(0, tag.length - 1) + ' />';
      },
    );

    try {
      return xml.XmlDocument.parse(cleaned);
    } catch (e) {
      throw ParseException('网页 HTML 标签不规范 (XML解析崩溃)，建议改用 CSS 规则或切换 WebView');
    }
  }

  String _normalizeXpath(String xpath) {
    String res = xpath.trim();
    // 如果是相对路径 .//，不强制加 //
    if (!res.startsWith('//') && !res.startsWith('/') && !res.startsWith('./') && !res.startsWith('.')) {
      res = '//$res';
    }
    final reg = RegExp(r"""\[@class\s*=\s*['"]([^'"]+)['"]\]""");
    res = res.replaceAllMapped(reg, (m) => "[contains(@class, '${m.group(1)!.trim()}')]");
    return res;
  }

  List<SearchResult> _filterAndMapCssResults(List<dom.Element> items, AnimeRule rule, String keyword) {
    return items.map((el) {
      final href = el.attributes['href'] ?? el.attributes['src'] ?? '';
      final title = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      return SearchResult(title: title, link: _absolute(rule.baseUrl, href), rule: rule);
    }).where((r) {
      if (r.link.isEmpty || r.title.isEmpty) return false;
      return r.title.contains(keyword) || keyword.contains(r.title);
    }).toList();
  }

  List<SearchResult> _filterAndMapXmlResults(List<xml.XmlNode> items, AnimeRule rule, String keyword) {
    return items.whereType<xml.XmlElement>().map((el) {
      String href = el.getAttribute('href') ?? el.getAttribute('src') ?? '';
      if (el.name.local != 'a' && href.isEmpty) {
        final innerA = el.findAllElements('a').firstOrNull;
        if (innerA != null) href = innerA.getAttribute('href') ?? '';
      }

      String title = el.textContent.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (rule.searchNameSelector.isNotEmpty) {
        try {
          final nameNodes = el.xpath(_normalizeXpath(rule.searchNameSelector));
          if (nameNodes.isNotEmpty) {
             title = nameNodes.first.textContent.replaceAll(RegExp(r'\s+'), ' ').trim();
          }
        } catch (_) {}
      }

      return SearchResult(title: title, link: _absolute(rule.baseUrl, href), rule: rule);
    }).where((r) {
      if (r.link.isEmpty || r.title.isEmpty) return false;
      final cleanKeyword = keyword.toLowerCase().trim();
      final cleanTitle = r.title.toLowerCase().trim();
      return cleanTitle.contains(cleanKeyword) || cleanKeyword.contains(cleanTitle);
    }).toList();
  }

  String _absolute(String baseUrl, String href) {
    if (href.isEmpty) return '';
    try {
      if (href.startsWith('//')) return '${Uri.parse(baseUrl).scheme}:$href';
      final resolved = Uri.parse(baseUrl).resolve(href).toString();
      final scheme = Uri.parse(resolved).scheme.toLowerCase();
      return (scheme == 'http' || scheme == 'https') ? resolved : '';
    } catch (_) {
      return '';
    }
  }
}
