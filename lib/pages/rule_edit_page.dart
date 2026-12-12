import 'package:flutter/material.dart';
import '../models/rule.dart';
import '../services/storage_service.dart';
import 'rule_generator_page.dart';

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
  late TextEditingController _versionCtrl;
  late TextEditingController _baseUrlCtrl;
  late TextEditingController _searchUrlCtrl;
  late TextEditingController _searchListCtrl;
  late TextEditingController _searchNameCtrl;
  late TextEditingController _searchResultCtrl;
  late TextEditingController _chapterRoadsCtrl;
  late TextEditingController _chapterResultCtrl;
  late TextEditingController _episodeLinkCtrl;

  String _fetchStrategy = 'direct';
  bool _useNativePlayer = true;
  bool _isJsonBased = false;
  int _tier = 1;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.rule.name);
    _versionCtrl = TextEditingController(text: widget.rule.version);
    _baseUrlCtrl = TextEditingController(text: widget.rule.baseUrl);
    _searchUrlCtrl = TextEditingController(text: widget.rule.searchUrl);
    _searchListCtrl = TextEditingController(text: widget.rule.searchSelector.isNotEmpty ? widget.rule.searchSelector : widget.rule.searchSelectorCss);
    _searchNameCtrl = TextEditingController(text: widget.rule.searchNameSelector.isNotEmpty ? widget.rule.searchNameSelector : (widget.rule.searchNameSelectorCss.isNotEmpty ? widget.rule.searchNameSelectorCss : widget.rule.animeLinkSelectorCss));
    _searchResultCtrl = TextEditingController(text: widget.rule.searchResultSelector.isNotEmpty ? widget.rule.searchResultSelector : widget.rule.episodeListSelectorCss);
    _chapterRoadsCtrl = TextEditingController(text: widget.rule.chapterRoadsSelector);
    _chapterResultCtrl = TextEditingController(text: widget.rule.chapterResultSelector.isNotEmpty ? widget.rule.chapterResultSelector : widget.rule.episodeListSelector);
    _episodeLinkCtrl = TextEditingController(text: widget.rule.episodeLinkSelector);
    _fetchStrategy = widget.rule.fetchStrategy;
    _useNativePlayer = widget.rule.useNativePlayer;
    _isJsonBased = widget.rule.isJsonBased;
    _tier = widget.rule.tier;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _versionCtrl.dispose();
    _baseUrlCtrl.dispose();
    _searchUrlCtrl.dispose();
    _searchListCtrl.dispose();
    _searchNameCtrl.dispose();
    _searchResultCtrl.dispose();
    _chapterRoadsCtrl.dispose();
    _chapterResultCtrl.dispose();
    _episodeLinkCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final newRule = AnimeRule(
      id: widget.rule.id,
      name: _nameCtrl.text.trim(),
      version: _versionCtrl.text.trim(),
      baseUrl: _baseUrlCtrl.text.trim(),
      searchUrl: _searchUrlCtrl.text.trim(),
      searchSelector: widget.rule.isCssBased ? '' : _searchListCtrl.text.trim(),
      searchNameSelector: widget.rule.searchNameSelectorCss.isNotEmpty ? '' : _searchNameCtrl.text.trim(),
      searchNameSelectorCss: widget.rule.searchNameSelectorCss.isNotEmpty ? _searchNameCtrl.text.trim() : widget.rule.searchNameSelectorCss,
      searchResultSelector: widget.rule.isCssBased ? '' : _searchResultCtrl.text.trim(),
      chapterRoadsSelector: _chapterRoadsCtrl.text.trim(),
      chapterResultSelector: _chapterResultCtrl.text.trim(),
      episodeLinkSelector: _episodeLinkCtrl.text.trim(),
      animeLinkSelector: widget.rule.animeLinkSelector,
      episodeListSelector: widget.rule.episodeListSelector,
      searchSelectorCss: widget.rule.isCssBased || _isJsonBased ? _searchListCtrl.text.trim() : widget.rule.searchSelectorCss,
      animeLinkSelectorCss: _isJsonBased ? _searchNameCtrl.text.trim() : widget.rule.animeLinkSelectorCss,
      episodeListSelectorCss: widget.rule.isCssBased || _isJsonBased ? _searchResultCtrl.text.trim() : widget.rule.episodeListSelectorCss,
      episodeLinkSelectorCss: widget.rule.episodeLinkSelectorCss,
      isCssBased: widget.rule.isCssBased,
      isJsonBased: _isJsonBased,
      fetchStrategy: _fetchStrategy,
      useNativePlayer: _useNativePlayer,
      tier: _tier,
      successCount: widget.rule.successCount,
      failCount: widget.rule.failCount,
      lastSuccessTime: widget.rule.lastSuccessTime,
      lastFailureReason: widget.rule.lastFailureReason,
      lastFailureStage: widget.rule.lastFailureStage,
    );

    try {
      await _storage.upsertRule(newRule);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('保存失败: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickSelector(TextEditingController targetController) async {
    final baseUrl = _baseUrlCtrl.text.trim();
    if (baseUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写 BaseURL'), backgroundColor: Colors.orange),
      );
      return;
    }

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => RuleGeneratorPage(initialUrl: baseUrl)),
    );

    if (result != null && result['selector'] != null) {
      targetController.text = result['selector'];
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ 选择器已回填'), backgroundColor: Colors.green),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('规则编辑器'),
        backgroundColor: colorScheme.surface,
        elevation: 0,
        actions: [
          IconButton(
            icon: _isSaving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save),
            onPressed: _isSaving ? null : _save,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SwitchListTile(
              title: const Text('内置播放器'),
              subtitle: const Text('调试时保持禁用'),
              value: _useNativePlayer,
              onChanged: (v) => setState(() => _useNativePlayer = v),
            ),
            SwitchListTile(
              title: const Text('API / JSON 模式'),
              subtitle: const Text('如果该源直接返回 JSON 数据，开启此项并使用 JSONPath'),
              value: _isJsonBased,
              activeColor: Colors.orange,
              onChanged: (v) => setState(() => _isJsonBased = v),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: DropdownButtonFormField<int>(
                value: _tier,
                decoration: const InputDecoration(
                  labelText: '质量阶级 (Tier)',
                  helperText: '0 = 最优先尝试（稳定高速），3 = 兜底源',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Tier 0 · 首选（高质量）')),
                  DropdownMenuItem(value: 1, child: Text('Tier 1 · 常规（默认）')),
                  DropdownMenuItem(value: 2, child: Text('Tier 2 · 备选')),
                  DropdownMenuItem(value: 3, child: Text('Tier 3 · 兜底')),
                ],
                onChanged: (v) { if (v != null) setState(() => _tier = v); },
              ),
            ),
            const SizedBox(height: 16),

            _buildTextField(_nameCtrl, 'Name', 'LMM', required: true),
            _buildTextField(_versionCtrl, 'Version', '1.2'),
            _buildTextField(_baseUrlCtrl, 'BaseURL', 'https://www.lmm92.com/', required: true),
            _buildTextField(_searchUrlCtrl, 'SearchURL', 'https://www.lmm92.com/vod/search.htm?wd={keyword}'),
            
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: DropdownButtonFormField<String>(
                value: _fetchStrategy,
                decoration: const InputDecoration(
                  labelText: '抓取策略 (防反爬)',
                  border: OutlineInputBorder(),
                  helperText: '遇到搜索全红报错时，尝试切换为 WebView',
                ),
                items: const [
                  DropdownMenuItem(value: 'direct', child: Text('直连 (极速 HTTP)')),
                  DropdownMenuItem(value: 'webview', child: Text('无头浏览器 (WebView)')),
                ],
                onChanged: (v) { if (v != null) setState(() => _fetchStrategy = v); },
              ),
            ),

            const Divider(height: 32),
            Text(
              _isJsonBased 
                ? r'JSONPath 解析规则 (例如: $.data.list, $.name, $.url)'
                : 'XPath/CSS 解析规则 (若该源已被自动转换，则以下内容可留空)', 
              style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),

            _buildTextField(
              _searchListCtrl, 
              _isJsonBased ? 'SearchList (JSONPath)' : 'SearchList (XPath/CSS)', 
              _isJsonBased ? r'$.data.list[*]' : '//div[1]/div/div/section/div//div',
              onPick: _isJsonBased ? null : () => _pickSelector(_searchListCtrl),
            ),
            _buildTextField(
              _searchNameCtrl, 
              _isJsonBased ? 'SearchName (标题字段名)' : 'SearchName', 
              _isJsonBased ? 'name' : '//div/div[2]/h6/a',
              onPick: _isJsonBased ? null : () => _pickSelector(_searchNameCtrl),
            ),
            _buildTextField(
              _searchResultCtrl, 
              _isJsonBased ? 'SearchResult (链接字段名)' : 'SearchResult', 
              _isJsonBased ? 'url' : '//div/div[2]/h6/a',
              onPick: _isJsonBased ? null : () => _pickSelector(_searchResultCtrl),
            ),
            
            _buildTextField(
              _chapterRoadsCtrl, 'ChapterRoads', '//div[1]/div[2]/div/div[1]/section[2]',
              onPick: _isJsonBased ? null : () => _pickSelector(_chapterRoadsCtrl),
            ),
            _buildTextField(
              _chapterResultCtrl, 'ChapterResult (剧集列表)', '//div[2]/div[2]/div/div/div[2]/div[1]//a',
              onPick: _isJsonBased ? null : () => _pickSelector(_chapterResultCtrl),
            ),
            _buildTextField(
              _episodeLinkCtrl, '视频播放链接选择器', '//video/@src',
              onPick: _isJsonBased ? null : () => _pickSelector(_episodeLinkCtrl),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller, 
    String label, 
    String hint, {
    bool required = false,
    VoidCallback? onPick,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          suffixIcon: onPick != null
              ? IconButton(
                  icon: const Icon(Icons.touch_app, color: Colors.blue),
                  tooltip: '可视化抓取选择器',
                  onPressed: onPick,
                )
              : null,
        ),
        validator: required ? (v) => v == null || v.trim().isEmpty ? '此项必填' : null : null,
      ),
    );
  }
}
