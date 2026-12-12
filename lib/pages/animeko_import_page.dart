import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../models/rule.dart';
import '../utils/animeko_adapter.dart';
import 'rule_edit_page.dart';

class AnimekoImportPage extends StatefulWidget {
  const AnimekoImportPage({super.key});
  @override
  State<AnimekoImportPage> createState() => _AnimekoImportPageState();
}

class _AnimekoImportPageState extends State<AnimekoImportPage> {
  final _url = TextEditingController(
    text: 'https://raw.githubusercontent.com/Nier4ever/ani-sub/main/css.json',
  );
  final _json = TextEditingController();
  List<AnimeRule> _rules = [];
  bool _busy = false;
  String _status = '支持 Animeko 导出的 mediaSources JSON 文件或 raw URL';

  @override
  void dispose() {
    _url.dispose();
    _json.dispose();
    super.dispose();
  }

  Future<void> _pickJson() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom, allowedExtensions: ['json'],
    );
    final file = picked?.files.single;
    if (file?.path == null) return;
    _json.text = await File(file!.path!).readAsString();
    if (mounted) setState(() => _status = '已读取：' + file.name);
  }

  Future<void> _parse() async {
    setState(() => _busy = true);
    try {
      var raw = _json.text.trim();
      if (raw.isEmpty && _url.text.trim().isNotEmpty) {
        final uri = Uri.parse(_url.text.trim());
        if (!uri.hasScheme || !['http', 'https'].contains(uri.scheme)) {
          throw const FormatException('只允许 http/https 规则地址');
        }
        final response = await http.get(uri).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) throw HttpException('HTTP ' + response.statusCode.toString());
        raw = utf8.decode(response.bodyBytes);
      }
      if (raw.isEmpty) {
        raw = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
      }
      if (raw.startsWith('```')) {
        final firstNewline = raw.indexOf('\n');
        if (firstNewline >= 0) raw = raw.substring(firstNewline + 1);
        if (raw.endsWith('```')) raw = raw.substring(0, raw.length - 3);
        raw = raw.trim();
      }
      if (raw.isEmpty) throw const FormatException('请填写 URL、粘贴 JSON 或选择 JSON 文件');
      final parsed = AnimekoAdapter.convertMany(jsonDecode(raw));
      if (parsed.isEmpty) throw const FormatException('没有解析出可用规则');
      if (!mounted) return;
      setState(() {
        _rules = parsed;
        _status = '解析成功：发现 ' + parsed.length.toString() + ' 条规则。选择一条进入自定义规则编辑器。';
      });
      if (parsed.length == 1) await _openRule(parsed.first);
    } catch (e) {
      if (mounted) setState(() => _status = '解析失败：' + e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRule(AnimeRule rule) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => RuleEditPage(rule: rule)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Animeko 规则导入')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('规则网址', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'https://raw.githubusercontent.com/.../rules.json',
            ),
          ),
          const SizedBox(height: 16),
          const Text('JSON 内容', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _json,
            minLines: 7,
            maxLines: 14,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '粘贴 Animeko 导出的 JSON；也可以从文件导入',
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickJson,
                icon: const Icon(Icons.file_open),
                label: const Text('选择 JSON 文件'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final clip = await Clipboard.getData(Clipboard.kTextPlain);
                  if (clip?.text != null) setState(() => _json.text = clip!.text!);
                },
                icon: const Icon(Icons.content_paste),
                label: const Text('粘贴剪贴板'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _parse,
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome),
                label: const Text('解析并编辑'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(_status, style: TextStyle(color: Theme.of(context).colorScheme.secondary)),
          if (_rules.length > 1) ...[
            const SizedBox(height: 12),
            ..._rules.map((rule) => Card(
              child: ListTile(
                leading: const Icon(Icons.rule),
                title: Text(rule.name),
                subtitle: Text(rule.baseUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openRule(rule),
              ),
            )),
          ],
        ],
      ),
    );
  }
}
