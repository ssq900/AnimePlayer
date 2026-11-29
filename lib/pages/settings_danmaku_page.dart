import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_settings_provider.dart';

class SettingsDanmakuPage extends ConsumerWidget {
  const SettingsDanmakuPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
        ],
      ),
    );
  }
}
