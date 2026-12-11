import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class RuleGeneratorPage extends StatefulWidget {
  final String initialUrl;
  const RuleGeneratorPage({super.key, required this.initialUrl});

  @override
  State<RuleGeneratorPage> createState() => _RuleGeneratorPageState();
}

class _RuleGeneratorPageState extends State<RuleGeneratorPage> {
  InAppWebViewController? _controller;
  String? _pickedSelector;
  String? _pickedText;
  bool _isInjecting = false;

  // 🔥 注入的核心 JS 脚本：监听点击、生成稳健选择器、回传给 Flutter
  static const String _injectScript = """
    (function() {
      if (window._selectorPickingInjected) return;
      window._selectorPickingInjected = true;

      // 生成相对稳健的 CSS 选择器
      function generateSelector(el) {
        if (!el || el.nodeType !== Node.ELEMENT_NODE) return '';
        
        // 1. 优先使用 ID（如果存在且不是随机生成的）
        if (el.id && !/^[0-9]/.test(el.id) && el.id.length < 50) {
          return '#' + CSS.escape(el.id);
        }
        
        // 2. 收集类名（排除随机哈希类名）
        var classes = [];
        if (el.className && typeof el.className === 'string') {
          var rawClasses = el.className.trim().split(/\\s+/);
          rawClasses.forEach(function(c) {
            // 排除包含随机字符的类名（如 tailwind 的 md:flex 或长哈希）
            if (c && !/[a-f0-9]{8,}/i.test(c) && c.indexOf(':') === -1) {
              classes.push('.' + CSS.escape(c));
            }
          });
        }
        
        // 3. 组合 标签 + 类名
        var tag = el.tagName.toLowerCase();
        if (classes.length > 0) {
          var selector = tag + classes.join('');
          // 检查唯一性
          if (document.querySelectorAll(selector).length === 1) {
            return selector;
          }
        }
        
        // 4. 回退：使用父级路径（限制层级，防止选择器过长）
        var parts = [];
        var current = el;
        var depth = 0;
        while (current && current.nodeType === Node.ELEMENT_NODE && depth < 4) {
          var part = current.tagName.toLowerCase();
          if (current.id) {
            parts.unshift('#' + CSS.escape(current.id));
            break;
          }
          if (current.className && typeof current.className === 'string') {
            var firstClass = current.className.trim().split(/\\s+/)[0];
            if (firstClass && !/[a-f0-9]{8,}/i.test(firstClass)) {
              part += '.' + CSS.escape(firstClass);
            }
          }
          parts.unshift(part);
          current = current.parentNode;
          depth++;
        }
        return parts.join(' > ');
      }

      // 监听全页面点击
      document.addEventListener('click', function(e) {
        // 阻止默认导航
        e.preventDefault();
        e.stopPropagation();
        
        var el = e.target;
        var selector = generateSelector(el);
        var text = (el.innerText || '').trim().substring(0, 200);
        
        // 回传给 Flutter
        if (window.flutter_inappwebview) {
          window.flutter_inappwebview.callHandler('onElementPicked', selector, text);
        }
      }, true); // 使用捕获阶段，确保优先处理
    })();
  """;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('可视化抓取选择器'),
        actions: [
          if (_pickedSelector != null)
            TextButton(
              onPressed: () {
                Navigator.pop(context, {'selector': _pickedSelector, 'text': _pickedText});
              },
              child: const Text('确认使用', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_pickedSelector != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Colors.green.withOpacity(0.1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('已捕获选择器：', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                  const SizedBox(height: 4),
                  SelectableText(
                    _pickedSelector!,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  if (_pickedText != null && _pickedText!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('元素文本：$_pickedText', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(widget.initialUrl)),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                mediaPlaybackRequiresUserGesture: false,
                userAgent: 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
              ),
              onWebViewCreated: (controller) {
                _controller = controller;
                // 注册 JS 回调通道
                controller.addJavaScriptHandler(
                  handlerName: 'onElementPicked',
                  callback: (args) {
                    if (args.isNotEmpty) {
                      setState(() {
                        _pickedSelector = args[0]?.toString();
                        _pickedText = args.length > 1 ? args[1]?.toString() : null;
                      });
                    }
                    return null;
                  },
                );
              },
              onLoadStop: (controller, url) async {
                // 页面加载完成后注入脚本
                await controller.evaluateJavascript(source: _injectScript);
                setState(() => _isInjecting = false);
              },
            ),
          ),
          // 底部提示栏
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _pickedSelector == null
                        ? '在网页中点击你想提取的元素，自动生成 CSS 选择器'
                        : '已捕获选择器，点击右上角“确认使用”回填',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
