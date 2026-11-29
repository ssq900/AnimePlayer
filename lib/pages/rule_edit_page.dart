import 'package:flutter/material.dart';
import '../models/rule.dart';
import '../services/storage_service.dart';

class RuleEditPage extends StatefulWidget {
  final AnimeRule rule;
  const RuleEditPage({super.key, required this.rule});

  @override
  State<RuleEditPage> createState() => _RuleEditPageState();
}

class _RuleEditPageState extends State<RuleEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _storage = StorageService();

  late TextEditingController _nameCtrl;
  late TextEditingController _baseUrlCtrl;
  late TextEditingController _searchSelectorCtrl;
  late TextEditingController _animeLinkSelectorCtrl;
  late TextEditingController _episodeListSelectorCtrl;
  late TextEditingController _episodeLinkSelectorCtrl;
  
  String _fetchStrategy = 'direct';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.rule.name);
    _baseUrlCtrl = TextEditingController(text: widget.rule.baseUrl);
    _searchSelectorCtrl = TextEditingController(text: widget.rule.searchSelector);
    _animeLinkSelectorCtrl = TextEditingController(text: widget.rule.animeLinkSelector);
    _episodeListSelectorCtrl = TextEditingController(text: widget.rule.episodeListSelector);
    _episodeLinkSelectorCtrl = TextEditingController(text: widget.rule.episodeLinkSelector);
    _fetchStrategy = widget.rule.fetchStrategy;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _searchSelectorCtrl.dispose();
    _animeLinkSelectorCtrl.dispose();
    _episodeListSelectorCtrl.dispose();
    _episodeLinkSelectorCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final newRule = AnimeRule(
      id: widget.rule.id,
      name: _nameCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      searchSelector: _searchSelectorCtrl.text.trim(),
      animeLinkSelector: _animeLinkSelectorCtrl.text.trim(),
      episodeListSelector: _episodeListSelectorCtrl.text.trim(),
      episodeLinkSelector: _episodeLinkSelectorCtrl.text.trim(),
      // 继承原有的 CSS 和 JSON 配置，防止编辑后丢失
      searchSelectorCss: widget.rule.searchSelectorCss,
      animeLinkSelectorCss: widget.rule.animeLinkSelectorCss,
      episodeListSelectorCss: widget.rule.episodeListSelectorCss,
      episodeLinkSelectorCss: widget.rule.episodeLinkSelectorCss,
      isCssBased: widget.rule.isCssBased,
      isJsonBased: widget.rule.isJsonBased,
      fetchStrategy: _fetchStrategy, // 🔥 保存策略
      successCount: widget.rule.successCount,
      failCount: widget.rule.failCount,
    );

    try {
      await _storage.upsertRule(newRule);
      if (mounted) {
        Navigator.pop(context, true); // 返回 true 通知上一页刷新
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.rule.id.isEmpty ? '添加规则' : '编辑规则'),
        actions: [
          IconButton(
            icon: _isSaving 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save),
            onPressed: _isSaving ? null : _save,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: '规则名称 (必填)',
                border: OutlineInputBorder(),
              ),
              validator: (v) => v == null || v.trim().isEmpty ? '请输入名称' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _baseUrlCtrl,
              decoration: const InputDecoration(
                labelText: 'Base URL (必填)',
                hintText: 'https://example.com/search?q={keyword}',
                border: OutlineInputBorder(),
              ),
              validator: (v) => v == null || v.trim().isEmpty ? '请输入 Base URL' : null,
            ),
            const SizedBox(height: 16),
            
            // 🔥 新增：抓取策略下拉框
            DropdownButtonFormField<String>(
              value: _fetchStrategy,
              decoration: const InputDecoration(
                labelText: '抓取策略 (防反爬)',
                border: OutlineInputBorder(),
                helperText: '遇到搜索全红报错时，尝试切换为 WebView',
              ),
              items: const [
                DropdownMenuItem(value: 'direct', child: Text('直连 (极速 HTTP)')),
                DropdownMenuItem(value: 'webview', child: Text('无头浏览器 (WebView)')),
                DropdownMenuItem(value: 'iframe', child: Text('特殊嵌套页 (iframe)')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _fetchStrategy = v);
              },
            ),
            const SizedBox(height: 16),
            
            const Divider(),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('XPath 解析规则（若该源已被自动转换为 CSS/JSON 模式，则以下内容可留空）', 
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            ),

            TextFormField(
              controller: _searchSelectorCtrl,
              decoration: const InputDecoration(
                labelText: '搜索结果容器选择器',
                hintText: '//div[@class="list"]',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _animeLinkSelectorCtrl,
              decoration: const InputDecoration(
                labelText: '番剧条目选择器',
                hintText: '//a',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _episodeListSelectorCtrl,
              decoration: const InputDecoration(
                labelText: '剧集列表选择器',
                hintText: '//ul[@id="play-list"]//a',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _episodeLinkSelectorCtrl,
              decoration: const InputDecoration(
                labelText: '视频播放链接选择器',
                hintText: '//video/@src',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
