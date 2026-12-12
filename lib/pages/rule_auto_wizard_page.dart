import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;

import '../models/rule.dart';
import 'rule_edit_page.dart';

class RuleAutoWizardPage extends StatefulWidget {
  const RuleAutoWizardPage({super.key});

  @override
  State<RuleAutoWizardPage> createState() => _RuleAutoWizardPageState();
}

class _RuleAutoWizardPageState extends State<RuleAutoWizardPage> {
  final _urlController = TextEditingController();
  bool _working = false;
  String? _diagnostic;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    final input = _urlController.text.trim();
    final uri = Uri.tryParse(input);
    if (uri == null || !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      setState(() => _diagnostic = '请输入完整网址，例如 https://example.com');
      return;
    }
    setState(() {
      _working = true;
      _diagnostic = '正在分析网页结构…';
    });
    try {
      final response = await http.get(uri, headers: const {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
      }).timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 400) {
        throw Exception('网站返回 HTTP ${response.statusCode}');
      }
      final document = html_parser.parse(response.body);
      final forms = document.querySelectorAll('form');
      dynamic selectedInput;
      dynamic selectedForm;
      for (final form in forms) {
        final inputs = form.querySelectorAll('input[name]');
        for (final input in inputs) {
          final name = (input.attributes['name'] ?? '').toLowerCase();
          final hint = '${input.attributes['placeholder'] ?? ''} ${input.attributes['aria-label'] ?? ''}'.toLowerCase();
          if (['wd', 'q', 'keyword', 'key', 'search', 's'].contains(name) ||
              hint.contains('搜索') || hint.contains('search')) {
            selectedInput = input;
            selectedForm = form;
            break;
          }
        }
        if (selectedInput != null) break;
      }

      var searchUrl = '${uri.origin}${uri.path}';
      var confidence = '低';
      if (selectedForm != null && selectedInput != null) {
        final action = (selectedForm.attributes['action'] ?? '').trim();
        final formUri = uri.resolve(action.isEmpty ? uri.toString() : action);
        final method = (selectedForm.attributes['method'] ?? 'get').toLowerCase();
        final name = selectedInput.attributes['name'] as String;
        if (method == 'get') {
          final query = Map<String, String>.from(formUri.queryParameters);
          query[name] = '{keyword}';
          final pairs = query.entries.map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${e.value == '{keyword}' ? '{keyword}' : Uri.encodeQueryComponent(e.value)}').join('&');
          searchUrl = '${formUri.origin}${formUri.path}?$pairs';
          confidence = '中';
        }
      }

      final anchors = document.querySelectorAll('a[href]');
      final usefulAnchors = anchors.where((a) =>
        a.text.trim().length >= 2 &&
        !a.attributes['href']!.startsWith('#') &&
        !a.attributes['href']!.startsWith('javascript:')).length;

      final draft = AnimeRule(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: uri.host.replaceFirst('www.', ''),
        baseUrl: uri.origin,
        searchUrl: searchUrl.contains('{keyword}')
            ? searchUrl
            : '${uri.origin}/?wd={keyword}',
        searchSelector: '//a[@href]',
        searchSelectorCss: 'a[href]',
        searchNameSelector: '',
        searchResultSelector: '',
        animeLinkSelector: '',
        episodeListSelector: '',
        episodeListSelectorCss: 'a[href]',
        episodeLinkSelector: '',
        isCssBased: true,
        fetchStrategy: 'direct',
      );
      if (!mounted) return;
      setState(() => _diagnostic =
        '网页可访问；发现 $usefulAnchors 个可用链接。搜索表单识别置信度：$confidence。自动生成的是待验证草稿，网站若使用 JavaScript 动态搜索或反爬验证，需要手动补充。');
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => RuleEditPage(rule: draft)),
      );
      if (saved == true && mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _diagnostic = '自动分析失败：$error\n可尝试使用网站的搜索结果页网址，或手动创建规则。');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('网址智能生成规则')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.auto_awesome, size: 48),
          const SizedBox(height: 16),
          const Text('输入资源站网址', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const Text(
            '自动识别搜索表单、链接结构并生成规则草稿。生成后会进入规则编辑页，建议先测试搜索和剧集解析再启用。',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: '网站首页网址',
              hintText: 'https://example.com',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.link),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _working ? null : _analyze,
            icon: _working
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_fix_high),
            label: Text(_working ? '分析中…' : '分析并生成规则草稿'),
          ),
          if (_diagnostic != null) ...[
            const SizedBox(height: 16),
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_diagnostic!))),
          ],
          const SizedBox(height: 16),
          const Text(
            '说明：不同网站的搜索接口、分页、剧集页和播放器实现差异很大。此工具不会承诺“一键适配所有网站”，而是尽量减少手工填写选择器的步骤，并保留可编辑、可测试的规则草稿。',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}
