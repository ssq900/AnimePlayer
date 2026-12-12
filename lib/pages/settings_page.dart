import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/rule.dart';
import '../core/providers.dart'; // 🔥 引入统一注入的 Provider
import '../services/bangumi_service.dart';
import '../services/exceptions.dart';
import '../services/sync_service.dart'; // 保留以捕获 SyncConflictException
import '../utils/animeko_adapter.dart';
import '../utils/rule_migrator.dart';
import 'rule_edit_page.dart';
import 'rule_auto_wizard_page.dart';
import 'plugin_center_page.dart';
import 'debugger_page.dart';
import 'source_health_page.dart';
import 'history_page.dart';
import 'download_page.dart';
import 'settings_player_page.dart';
import 'settings_danmaku_page.dart';
import 'settings_appearance_page.dart';
import 'local_media_page.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  List<AnimeRule> _rules = [];

  final _urlController = TextEditingController();
  final _userController = TextEditingController();
  final _passController = TextEditingController();
  final _bgmUrlController = TextEditingController();
  final _bgmTokenController = TextEditingController();
  bool _bgmLoggedIn = false;
  String _bgmAccountName = '';
  bool _syncing = false;
  bool _obscurePass = true;

  Map<String, bool> _healthStatus = {};
  Map<String, bool> _checkingStatus = {};
  bool _checkingAll = false;

  @override
  void initState() {
    super.initState();
    _loadRules();
    _loadWebdavSettings();
    _loadBgmSettings();
  }

  Future<void> _loadRules() async {
    // 🔥 通过 RuleRepository 获取规则
    final rules = await ref.read(ruleRepositoryProvider).loadRules();
    if (mounted) setState(() => _rules = rules);
  }

  Future<void> _loadWebdavSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _urlController.text = prefs.getString('webdav_url') ?? '';
        _userController.text = prefs.getString('webdav_user') ?? '';
        _passController.text = prefs.getString('webdav_pass') ?? '';
      });
    }
  }

  Future<void> _loadBgmSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final token = await BangumiService().readAccessToken();
    if (mounted) {
      setState(() {
        _bgmUrlController.text = prefs.getString('bangumi_api_url') ?? BangumiService.defaultBaseUrl;
        _bgmTokenController.text = token ?? '';
        _bgmLoggedIn = token != null && token.isNotEmpty;
      });
    }
  }

  Future<void> _loginBangumi() async {
    try {
      final profile = await BangumiService().validateAccessToken(_bgmTokenController.text);
      if (!mounted) return;
      setState(() {
        _bgmLoggedIn = true;
        _bgmAccountName = (profile['nickname'] ?? profile['username'] ?? profile['id']).toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bangumi 登录成功：$_bgmAccountName')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bangumi 登录失败：$e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _logoutBangumi() async {
    await BangumiService().logout();
    if (!mounted) return;
    setState(() {
      _bgmLoggedIn = false;
      _bgmAccountName = '';
      _bgmTokenController.clear();
    });
  }

  Future<void> _saveWebdavSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('webdav_url', _urlController.text.trim());
    await prefs.setString('webdav_user', _userController.text.trim());
    await prefs.setString('webdav_pass', _passController.text.trim());
  }

  // ==================== 一键转换 ====================
  Future<void> _convertXPathToCss() async {
    if (_rules.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('一键转换规则'),
        content: const Text('这会将所有源里的 XPath 规则尝试转换为容错率更高的 CSS 规则，转换后可解决大部分 XML 解析崩溃问题。是否继续？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('开始转换')),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final migrated = RuleMigrator.migrateAll(_rules);
      // 🔥 通过 RuleRepository 保存
      await ref.read(ruleRepositoryProvider).saveRules(migrated);
      await _loadRules();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ 转换成功！所有 XPath 已尝试转换为 CSS'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('转换失败: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ==================== Animeko JSON 粘贴导入 ====================
  Future<void> _importAnimekoJson() async {
    final controller = TextEditingController();
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      controller.text = clipboard?.text ?? '';
      if (!mounted) return;
      final raw = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('导入 Animeko JSON 订阅源'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('直接粘贴 Animeko 规则 JSON 内容。支持单条规则、规则数组，以及 rules / sources / items / data 包装结构。'),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  minLines: 8,
                  maxLines: 14,
                  keyboardType: TextInputType.multiline,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    hintText: '在此粘贴完整 JSON 内容…',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (data?.text != null) controller.text = data!.text!;
              },
              child: const Text('重新粘贴剪贴板'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('解析 JSON'),
            ),
          ],
        ),
      );
      if (raw == null || raw.trim().isEmpty || !mounted) return;
      final decoded = jsonDecode(raw);
      final dynamic candidates;
      if (decoded is List) {
        candidates = decoded;
      } else if (decoded is Map<String, dynamic>) {
        candidates = decoded['rules'] ?? decoded['sources'] ??
            decoded['items'] ?? decoded['data'] ?? decoded;
      } else {
        throw const FormatException('JSON 顶层必须是对象或数组');
      }
      final entries = candidates is List ? candidates : [candidates];
      final unique = <String, AnimeRule>{};
      final errors = <String>[];
      for (final entry in entries) {
        if (entry is! Map<String, dynamic>) continue;
        final rule = AnimekoAdapter.convert(entry);
        if (rule == null || rule.baseUrl.trim().isEmpty) {
          errors.add('有一条规则缺少可识别的搜索配置');
          continue;
        }
        unique['${rule.name}|${rule.baseUrl}'] = rule;
      }
      final rules = unique.values.toList();
      if (rules.isEmpty) {
        throw FormatException(errors.isEmpty ? '没有识别到可用的 Animeko 搜索源' : errors.join('；'));
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('确认导入 Animeko 规则'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('识别到 ${rules.length} 条规则。确认后将添加到本地规则列表，不会覆盖其他规则。'),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: rules.map((rule) => ListTile(
                      dense: true,
                      leading: const Icon(Icons.rule_folder_outlined),
                      title: Text(rule.name),
                      subtitle: Text(rule.baseUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                    )).toList(),
                  ),
                ),
                if (errors.isNotEmpty)
                  Text('跳过 ${errors.length} 条无法识别的规则：${errors.join('；')}',
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确认导入')),
          ],
        ),
      );
      if (confirmed != true) return;
      var success = 0;
      for (final rule in rules) {
        if (await ref.read(ruleRepositoryProvider).upsertRule(rule)) success++;
      }
      await _loadRules();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导入 $success / ${rules.length} 条 Animeko 规则')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Animeko JSON 解析失败：$e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      controller.dispose();
    }
  }

  // ==================== 智能剪贴板导入 ====================
  Future<void> _importFromClipboard() async {
    final clipboardData = await Clipboard.getData(Clipboard.kTextPlain);
    if (clipboardData == null || clipboardData.text == null || clipboardData.text!.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('剪贴板为空，请先复制规则 JSON 字符串'), backgroundColor: Colors.orange),
        );
      }
      return;
    }

    final jsonStr = clipboardData.text!;
    try {
      final cleanJsonStr = jsonStr.replaceAll('```json', '').replaceAll('```', '').trim();
      final jsonMap = jsonDecode(cleanJsonStr) as Map<String, dynamic>;
      
      AnimeRule? newRule;
      if (jsonMap.containsKey('factoryId') || jsonMap.containsKey('searchConfig') || jsonMap.containsKey('arguments')) {
        newRule = AnimekoAdapter.convert(jsonMap);
      } else {
        newRule = AnimeRule.fromJson(jsonMap);
      }

      if (newRule != null && newRule.baseUrl.isNotEmpty) {
        // 🔥 通过 RuleRepository 写入
        await ref.read(ruleRepositoryProvider).upsertRule(newRule);
        await _loadRules();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('✅ 成功导入规则: ${newRule.name}'), backgroundColor: Colors.green),
          );
        }
      } else {
        throw Exception('解析后规则为空或缺少 BaseUrl');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败: 格式不正确 ($e)'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ==================== WebDAV 同步 ====================
  Future<void> _doBackup({bool force = false}) async {
    setState(() => _syncing = true);
    await _saveWebdavSettings();
    try {
      // 🔥 通过 SyncRepository 执行备份
      await ref.read(syncRepositoryProvider).backup(force: force);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ 云端备份成功'), backgroundColor: Colors.green),
        );
      }
    } on SyncConflictException catch (e) {
      if (!mounted) return;
      setState(() => _syncing = false);
      final overwrite = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('发现云端数据冲突'),
          content: Text('远端备份已被其他设备更新（${e.remoteLastModified}）。\n继续上传会用本地数据覆盖远端，是否继续？'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('强制覆盖')),
          ],
        ),
      );
      if (overwrite == true) {
        await _doBackup(force: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('备份失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _doRestore() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认恢复'),
        content: const Text('此操作将覆盖本地的规则、历史和日历，确定继续吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定恢复')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _syncing = true);
    await _saveWebdavSettings();
    try {
      // 🔥 通过 SyncRepository 执行恢复
      await ref.read(syncRepositoryProvider).restore();
      await _loadRules();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ 恢复成功，数据已同步'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('恢复失败: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  // ==================== 规则测活 ====================
  Future<void> _checkRuleHealth(AnimeRule rule) async {
    setState(() => _checkingStatus[rule.id] = true);
    try {
      final engine = ref.read(selectorEngineProvider);
      final url = rule.baseUrl.replaceAll('{keyword}', '');
      await engine.fetchHtml(url, timeout: const Duration(seconds: 10), strategy: "direct");
      if (mounted) setState(() => _healthStatus[rule.id] = true);
    } catch (_) {
      if (mounted) setState(() => _healthStatus[rule.id] = false);
    } finally {
      if (mounted) setState(() => _checkingStatus[rule.id] = false);
    }
  }

  Future<void> _checkAllHealth() async {
    setState(() {
      _checkingAll = true;
      _healthStatus.clear();
    });
    for (var rule in _rules) {
      if (!mounted) break;
      await _checkRuleHealth(rule);
    }
    if (mounted) setState(() => _checkingAll = false);
  }

  // ==================== 规则拉取 ====================
  Future<void> _showKazumiRules() async {
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    try {
      // 🔥 通过 RuleRepository 拉取索引
      final indexList = await ref.read(ruleRepositoryProvider).fetchKazumiIndex();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (_, scrollController) {
              return Column(
                children: [
                  AppBar(
                    title: const Text('选择要导入的规则'),
                    automaticallyImplyLeading: false,
                    actions: [IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(sheetContext))],
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: indexList.length,
                      itemBuilder: (_, index) {
                        final item = indexList[index];
                        final name = item['name'] ?? '未知规则';
                        final fileName = item['file'] ?? '${item['name']}.json';
                        return ListTile(
                          title: Text(name),
                          subtitle: Text(item['baseUrl'] ?? ''),
                          trailing: const Icon(Icons.download_for_offline_outlined),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _downloadAndSave(fileName, name);
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('拉取异常: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _downloadAndSave(String fileName, String ruleName) async {
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    try {
      // 🔥 通过 RuleRepository 下载并解析
      final newRule = await ref.read(ruleRepositoryProvider).downloadKazumiRule(fileName, ruleName);
      await ref.read(ruleRepositoryProvider).upsertRule(newRule);
      
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      
      await _loadRules();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导入: ${newRule.name}'), backgroundColor: Colors.green));
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.cloud_off_outlined),
            title: const Text('规则下载失败'),
            content: Text('无法连接 Kazumi 规则仓库。应用已自动尝试备用镜像和重试。请检查网络连接，切换 Wi-Fi / 移动网络，或稍后再试。\n\n详细信息：$e'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
              FilledButton(onPressed: () { Navigator.pop(ctx); _downloadAndSave(fileName, ruleName); }, child: const Text('重试')),
            ],
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _passController.dispose();
    _bgmUrlController.dispose();
    _bgmTokenController.dispose();
    super.dispose();
  }

  // ==================== 构建 UI ====================
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('我的', style: TextStyle(fontSize: 24)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.transform),
            tooltip: '一键转换 XPath 为 CSS',
            onPressed: _convertXPathToCss,
          ),
          IconButton(
            icon: _checkingAll
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.network_check),
            tooltip: '一键检测源健康',
            onPressed: _checkingAll ? null : _checkAllHealth,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(Icons.video_library_outlined, color: colorScheme.primary),
              title: const Text('本地媒体库'),
              subtitle: const Text('导入并管理本地视频，播放时可加载 SRT / VTT 字幕'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LocalMediaPage())),
            ),
          ),
          const SizedBox(height: 12),
          // ==================== 1. 播放历史与视频源 ====================
          _buildSectionTitle('播放历史与视频源'),
          _buildCardGroup(
            colorScheme,
            [
              ListTile(
                leading: const Icon(Icons.history),
                title: const Text('历史记录'),
                subtitle: const Text('查看播放历史记录'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryPage()));
                },
              ),
              ListTile(
                leading: const Icon(Icons.download),
                title: const Text('下载管理'),
                subtitle: const Text('查看下载队列与进度 (IDM多线程)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const DownloadPage()));
                },
              ),
              ExpansionTile(
                leading: const Icon(Icons.extension),
                title: const Text('规则管理'),
                subtitle: const Text('管理番剧资源规则'),
                children: [
                  if (_rules.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('暂无规则，请从下方导入', style: TextStyle(color: Colors.grey)),
                    ),
                  ..._rules.map((r) => ListTile(
                        leading: _checkingStatus[r.id] == true
                            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                            : Icon(
                                _healthStatus[r.id] == null ? Icons.circle_outlined : (_healthStatus[r.id]! ? Icons.check_circle : Icons.error),
                                color: _healthStatus[r.id] == null ? Colors.grey : (_healthStatus[r.id]! ? Colors.green : Colors.red),
                                size: 20,
                              ),
                        title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(r.baseUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, size: 20),
                              onPressed: () async {
                                await Navigator.push(context, MaterialPageRoute(builder: (_) => RuleEditPage(rule: r)));
                                _loadRules();
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: () async {
                                await ref.read(ruleRepositoryProvider).deleteRule(r.id);
                                _loadRules();
                              },
                            ),
                          ],
                        ),
                      )),
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.cloud_download, size: 16),
                          label: const Text('Kazumi 仓库'),
                          onPressed: _showKazumiRules,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.folder_open, size: 16),
                          label: const Text('Animeko JSON 粘贴导入'),
                          onPressed: _importAnimekoJson,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.auto_awesome, size: 16),
                          label: const Text('网址智能生成'),
                          onPressed: () async {
                            await Navigator.push(context, MaterialPageRoute(
                              builder: (_) => const RuleAutoWizardPage(),
                            ));
                            _loadRules();
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.extension, size: 16),
                          label: const Text('插件中心'),
                          onPressed: () => Navigator.push(context, MaterialPageRoute(
                            builder: (_) => const PluginCenterPage(),
                          )),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.paste, size: 16),
                          label: const Text('JSON 剪贴板导入'),
                          onPressed: _importFromClipboard,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.add, size: 16),
                          label: const Text('手动添加'),
                          onPressed: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => RuleEditPage(rule: AnimeRule.empty())));
                            _loadRules();
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.bug_report, size: 16),
                          label: const Text('调试器'),
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DebuggerPage())),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.health_and_safety, size: 16),
                          label: const Text('播放源健康检测'),
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SourceHealthPage())),
                        ),
                      ],
                    ),
                  )
                ],
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ==================== 2. 播放器设置 ====================
          _buildSectionTitle('播放器设置'),
          _buildCardGroup(
            colorScheme,
            [
              ListTile(
                leading: const Icon(Icons.settings_suggest),
                title: const Text('播放设置'),
                subtitle: const Text('设置播放器相关参数'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPlayerPage())),
              ),
              ListTile(
                leading: const Icon(Icons.comment),
                title: const Text('弹幕设置'),
                subtitle: const Text('设置弹幕相关参数'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsDanmakuPage())),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ==================== 3. 应用与外观 ====================
          _buildSectionTitle('应用与外观'),
          _buildCardGroup(
            colorScheme,
            [
              ListTile(
                leading: const Icon(Icons.palette),
                title: const Text('外观设置'),
                subtitle: const Text('设置应用主题和刷新率'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsAppearancePage())),
              ),
              ExpansionTile(
                leading: const Icon(Icons.cloud),
                title: const Text('同步设置'),
                subtitle: const Text('WebDAV 备份与恢复'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        TextField(
                          controller: _urlController,
                          decoration: const InputDecoration(labelText: 'WebDAV 地址', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _userController,
                          decoration: const InputDecoration(labelText: '账号', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _passController,
                          obscureText: _obscurePass,
                          decoration: InputDecoration(
                            labelText: '密码',
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setState(() => _obscurePass = !_obscurePass),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: _syncing ? null : _doBackup,
                                child: _syncing ? const CircularProgressIndicator() : const Text('备份'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _syncing ? null : _doRestore,
                                child: _syncing ? const CircularProgressIndicator() : const Text('恢复'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ExpansionTile(
                leading: const Icon(Icons.api),
                title: const Text('Bangumi API 镜像'),
                subtitle: const Text('自定义元数据节点'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        TextField(
                          controller: _bgmUrlController,
                          decoration: const InputDecoration(labelText: 'API 镜像地址', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _bgmTokenController,
                          obscureText: true,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            labelText: 'Bangumi Access Token',
                            helperText: '在 Bangumi 授权后粘贴 Access Token；令牌加密保存在设备安全存储中。',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(_bgmLoggedIn
                                  ? '已登录：${_bgmAccountName.isEmpty ? 'Access Token 已验证' : _bgmAccountName}'
                                  : '未登录 Bangumi 账号'),
                            ),
                            if (_bgmLoggedIn)
                              TextButton(onPressed: _logoutBangumi, child: const Text('退出登录'))
                            else
                              FilledButton(onPressed: _loginBangumi, child: const Text('验证并登录')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.save),
                          label: const Text('保存 API 节点'),
                          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                          onPressed: () async {
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setString('bangumi_api_url', _bgmUrlController.text.trim());
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ 节点已更新')));
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ==================== 4. 其他 ====================
          _buildSectionTitle('其他'),
          _buildCardGroup(
            colorScheme,
            [
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('关于'),
                onTap: () => showAboutDialog(context: context, applicationName: 'AnimePlayer', applicationVersion: '1.0.0'),
              ),
            ],
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.grey),
      ),
    );
  }

  Widget _buildCardGroup(ColorScheme colorScheme, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: children,
      ),
    );
  }
}
