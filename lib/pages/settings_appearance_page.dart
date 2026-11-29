import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_settings_provider.dart';

class SettingsAppearancePage extends ConsumerWidget {
  const SettingsAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final notifier = ref.read(appSettingsProvider.notifier);
    final colorScheme = Theme.of(context).colorScheme;

    final colors = [
      ('默认', Colors.green),
      ('青色', Colors.teal),
      ('蓝色', Colors.blue),
      ('靛蓝色', Colors.indigo),
      ('紫罗兰色', Colors.purple),
      ('粉红色', Colors.pink),
      ('黄色', Colors.amber),
      ('橙色', Colors.orange),
      ('深橙色', Colors.deepOrange),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('外观设置')),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('外观', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
          ),
          ListTile(
            title: const Text('深色模式'),
            trailing: DropdownButton<ThemeMode>(
              value: settings.themeMode,
              underline: const SizedBox(),
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('跟随系统')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
              ],
              onChanged: (v) {
                if (v != null) notifier.updateSettings(settings.copyWith(themeMode: v));
              },
            ),
          ),
          ListTile(
            title: const Text('配色方案'),
            trailing: GestureDetector(
              onTap: () => _showColorPicker(context, settings, notifier),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(backgroundColor: settings.seedColor, radius: 10),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
          ListTile(
            title: const Text('屏幕帧率'),
            trailing: const Text('自动', style: TextStyle(color: Colors.grey)),
            onTap: () {},
          ),
        ],
      ),
    );
  }

  void _showColorPicker(BuildContext context, AppSettings settings, AppSettingsNotifier notifier) {
    final colors = [
      ('默认', Colors.green),
      ('青色', Colors.teal),
      ('蓝色', Colors.blue),
      ('靛蓝色', Colors.indigo),
      ('紫罗兰色', Colors.purple),
      ('粉红色', Colors.pink),
      ('黄色', Colors.amber),
      ('橙色', Colors.orange),
      ('深橙色', Colors.deepOrange),
    ];

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('配色方案', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: double.maxFinite,
            child: GridView.builder(
              shrinkWrap: true,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 1.1,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: colors.length,
              itemBuilder: (context, index) {
                final (name, color) = colors[index];
                final isSelected = settings.seedColor.value == color.value;
                return GestureDetector(
                  onTap: () {
                    notifier.updateSettings(settings.copyWith(seedColor: color));
                    Navigator.pop(context);
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 50, height: 50,
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.5),
                          shape: BoxShape.circle,
                          border: isSelected ? Border.all(color: Theme.of(context).colorScheme.primary, width: 3) : null,
                        ),
                        child: isSelected ? const Icon(Icons.check, color: Colors.white) : null,
                      ),
                      const SizedBox(height: 8),
                      Text(name, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
