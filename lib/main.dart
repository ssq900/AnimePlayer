import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'pages/main_layout.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'providers/app_settings_provider.dart'; // 🔥 引入全局设置
import 'package:shared_preferences/shared_preferences.dart';
import 'pages/onboarding_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  
  // 初始化通知与清理临时文件
  await NotificationService.init();
  await StorageService().init();
  
  // 核心：彻底移除了 HttpOverrides.global
  // 网络代理现在交由 NetworkClient 专属处理，避免污染 video_player 等原生音视频流
  
  // 用 ProviderScope 包裹根组件
  runApp(const ProviderScope(child: AnimeApp()));
}

// 🔥 改为 ConsumerWidget，以便监听全局主题变化
class AnimeApp extends ConsumerWidget {
  const AnimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 监听全局设置的变化
    final settings = ref.watch(appSettingsProvider);

    return MaterialApp(
      title: '番屿 · AniIsle',
      debugShowCheckedModeBanner: false,
      
      // 🔥 动态主题配置
      themeMode: settings.themeMode,
      
      // 浅色主题
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: settings.seedColor,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      
      // 深色主题（截图中默认偏暗就是这套逻辑）
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: settings.seedColor,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      
      home: const AppEntry(),
      routes: {'/home': (_) => const MainLayout()},
    );
  }
}

class AppEntry extends StatefulWidget {
  const AppEntry({super.key});
  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  late final Future<bool> _completed = _readCompleted();

  Future<bool> _readCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('onboarding_completed') ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _completed,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return snapshot.data == true ? const MainLayout() : const OnboardingPage();
      },
    );
  }
}
