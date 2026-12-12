import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_settings_provider.dart';
import '../services/dandanplay_service.dart';

class SettingsDanmakuPage extends ConsumerStatefulWidget {
  const SettingsDanmakuPage({super.key});

  @override
  ConsumerState<SettingsDanmakuPage> createState() => _SettingsDanmakuPageState();
}

class _SettingsDanmakuPageState extends ConsumerState<SettingsDanmakuPage> {
  final _appIdController = TextEditingController();
  final _secretController = TextEditingController();
  bool _loadingCredentials = true;
  bool _savingCredentials = false;
  bool _obscureSecret = true;

  @override
  void initState() {
    super.initState();
    _loadCredentials();
  }

  @override
  void dispose() {
    _appIdController.dispose();
    _secretController.dispose();
    super.dispose();
  }

  Future<void> _loadCredentials() async {
    final credentials = await DandanplayService().readCredentials();
    if (!mounted) return;
    setState(() {
      _appIdController.text = credentials.$1;
      _secretController.text = credentials.$2;
      _loadingCredentials = false;
    });
  }

  Future<void> _saveCredentials() async {
    setState(() => _savingCredentials = true);
    try {
      await DandanplayService().saveCredentials(
        appId: _appIdController.text,
        appSecret: _secretController.text,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('弹弹play凭证已安全保存到系统密钥存储')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$error'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _savingCredentials = false);
    }
  }

  Future<void> _clearCredentials() async {
    await DandanplayService().clearCredentials();
    _appIdController.clear();
    _secretController.clear();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已清除弹弹play凭证')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('弹幕设置')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('BiliBili 弹幕源'),
            value: settings.danmakuBilibili,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(danmakuBilibili: v)),
          ),
          SwitchListTile(
            title: const Text('跟随视频倍速'),
            value: settings.danmakuFollowSpeed,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(danmakuFollowSpeed: v)),
          ),
          ListTile(
            title: const Text('字体大小'),
            subtitle: Slider(
              value: settings.danmakuFontSize,
              min: 12, max: 30, divisions: 9,
              label: '${settings.danmakuFontSize.toInt()}',
              onChanged: (v) => notifier.updateSettings(settings.copyWith(danmakuFontSize: v)),
            ),
            trailing: Text('${settings.danmakuFontSize.toInt()}'),
          ),
          SwitchListTile(
            title: const Text('弹幕描边'),
            value: settings.danmakuStroke,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(danmakuStroke: v)),
          ),
          const Divider(height: 32),
          const ListTile(
            title: Text('弹弹play开放弹幕网络'),
            subtitle: Text('无需凭证即可尝试使用弹弹play新番和热播数据；配置 AppId / AppSecret 后，播放器还可按番剧名和集数自动匹配并下载弹幕。凭证使用系统安全存储，不写入普通设置文件。'),
          ),
          if (_loadingCredentials)
            const Center(child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ))
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: _appIdController,
                decoration: const InputDecoration(
                  labelText: 'AppId',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: TextField(
                controller: _secretController,
                obscureText: _obscureSecret,
                decoration: InputDecoration(
                  labelText: 'AppSecret',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscureSecret = !_obscureSecret),
                    icon: Icon(_obscureSecret ? Icons.visibility : Icons.visibility_off),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: _savingCredentials ? null : _saveCredentials,
                      child: Text(_savingCredentials ? '保存中…' : '安全保存凭证'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: _clearCredentials, child: const Text('清除')),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                '请从弹弹play开放平台申请应用凭证。不要把 AppSecret 提交到 GitHub，也不要与他人分享。',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
