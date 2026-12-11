import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/plugin_service.dart';
import 'download_page.dart';
import 'offline_cache_page.dart';
import 'schedule_page.dart';
import 'rule_edit_page.dart';
import '../models/rule.dart';

class PluginCenterPage extends StatefulWidget {
  const PluginCenterPage({super.key});

  @override
  State<PluginCenterPage> createState() => _PluginCenterPageState();
}

class _PluginCenterPageState extends State<PluginCenterPage> {
  final _service = PluginService();
  late Future<List<PluginManifest>> _plugins = _service.load();

  Future<void> _refresh() async {
    setState(() => _plugins = _service.load());
    await _plugins;
  }

  Future<void> _import() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    try {
      final bytes = result.files.single.bytes;
      if (bytes == null || bytes.isEmpty) throw const FormatException('文件为空或不可读取');
      await _service.installFromJson(utf8.decode(bytes));
      await _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('插件清单已安装')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('插件安装失败：$error'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _runAction(PluginAction action) async {
    if (action.type == 'open_builtin' && action.value == 'settings') {
      Navigator.pop(context);
      return;
    }
    switch (action.type) {
      case 'open_url':
        final uri = Uri.parse(action.value);
        if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('无法打开该网址')));
        }
        break;
      case 'open_builtin':
        final Widget? page = switch (action.value) {
          'settings' => null,
          'schedule' => const SchedulePage(),
          'downloads' => const DownloadPage(),
          'offline_cache' => const OfflineCachePage(),
          'rules' => RuleEditPage(rule: AnimeRule.empty()),
          _ => null,
        };
        if (page != null && mounted) {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('插件中心'),
        actions: [IconButton(onPressed: _import, icon: const Icon(Icons.add), tooltip: '导入插件清单')],
      ),
      body: FutureBuilder<List<PluginManifest>>(
        future: _plugins,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final plugins = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      '当前插件采用声明式 JSON 清单，只能添加安全的页面快捷入口和 HTTP/HTTPS 链接，不执行任意 Dart/JavaScript 代码，也不能直接访问文件、Cookie 或账户数据。后续可在权限沙箱内扩展正式插件 API。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
                if (plugins.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('还没有安装插件。点击右上角 + 导入 JSON 插件清单。')),
                  ),
                ...plugins.map((plugin) => Card(
                  child: ExpansionTile(
                    leading: const Icon(Icons.extension),
                    title: Text(plugin.name),
                    subtitle: Text('v${plugin.version} · ${plugin.description}'),
                    trailing: Switch(
                      value: plugin.enabled,
                      onChanged: (value) async {
                        await _service.setEnabled(plugin.id, value);
                        await _refresh();
                      },
                    ),
                    children: [
                      ...plugin.actions.map((action) => ListTile(
                        leading: const Icon(Icons.play_arrow),
                        title: Text(action.label),
                        enabled: plugin.enabled,
                        onTap: plugin.enabled ? () => _runAction(action) : null,
                      )),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () async {
                            await _service.remove(plugin.id);
                            await _refresh();
                          },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('卸载插件'),
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          );
        },
      ),
    );
  }
}
