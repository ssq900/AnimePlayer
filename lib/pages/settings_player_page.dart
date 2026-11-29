import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_settings_provider.dart';

class SettingsPlayerPage extends ConsumerWidget {
  const SettingsPlayerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('播放设置')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('硬件解码'),
            value: settings.hardwareDecode,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(hardwareDecode: v)),
          ),
          SwitchListTile(
            title: const Text('自动跳转'),
            subtitle: const Text('跳转到上次播放位置'),
            value: settings.autoResume,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(autoResume: v)),
          ),
          SwitchListTile(
            title: const Text('自动连播'),
            subtitle: const Text('当前视频播放完毕后自动播放下一集'),
            value: settings.autoPlayNext,
            onChanged: (v) => notifier.updateSettings(settings.copyWith(autoPlayNext: v)),
          ),
          ListTile(
            title: const Text('默认倍速'),
            subtitle: Slider(
              value: settings.defaultSpeed,
              min: 0.5, max: 3.0, divisions: 10,
              label: '${settings.defaultSpeed}x',
              onChanged: (v) => notifier.updateSettings(settings.copyWith(defaultSpeed: v)),
            ),
            trailing: Text('${settings.defaultSpeed}x'),
          ),
          ListTile(
            title: const Text('跳过时长'),
            subtitle: const Text('顶栏跳过按钮的秒数'),
            trailing: Text('${settings.skipTime} 秒', style: const TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }
}
