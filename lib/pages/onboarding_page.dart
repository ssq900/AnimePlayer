import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _page = 0;
  bool _accepted = false;
  double _defaultSpeed = 1.0;

  Future<void> _finish() async {
    if (!_accepted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_completed', true);
    await prefs.setDouble('default_playback_speed', _defaultSpeed);
    if (mounted) Navigator.of(context).pushReplacementNamed('/home');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pages = <Widget>[
      _introPage(context, Icons.video_library_rounded, '欢迎使用 AnimePlayer',
          '聚合多个番剧规则源，搜索、选集并播放。你也可以直接打开设备中的本地视频。'),
      _introPage(context, Icons.tune_rounded, '先了解几个常用操作',
          '播放时点击画面显示控制栏；双击暂停/继续；左右滑动调节进度，左侧上下滑动调节亮度，右侧上下滑动调节音量。字幕可从播放器菜单导入 SRT/VTT。'),
      _settingsPage(context),
      _disclaimerPage(context),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () { _controller.animateToPage(3, duration: const Duration(milliseconds: 250), curve: Curves.easeOut); },
                child: const Text('查看免责声明'),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (v) => setState(() => _page = v),
                children: pages,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 22 : 7, height: 7,
                      decoration: BoxDecoration(color: i == _page ? scheme.primary : scheme.outlineVariant, borderRadius: BorderRadius.circular(8)),
                    )),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _page == 3 ? (_accepted ? _finish : null) : () => _controller.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                      child: Text(_page == 3 ? '同意并开始使用' : '继续'),
                    ),
                  ),
                  if (_page > 0)
                    TextButton(onPressed: () => _controller.previousPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut), child: const Text('上一步')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _introPage(BuildContext context, IconData icon, String title, String body) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(width: 104, height: 104, decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(32)), child: Icon(icon, size: 52, color: scheme.onPrimaryContainer)),
          const SizedBox(height: 28),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          Text(body, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _settingsPage(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 28),
        Text('基础设置', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        const Text('这些选项可在后续设置中调整。'),
        const SizedBox(height: 18),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('默认播放速度'),
          subtitle: const Text('播放时仍可随时调整'),
          trailing: DropdownButton<double>(
            value: _defaultSpeed,
            items: const [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
                .map((v) => DropdownMenuItem(value: v, child: Text('${v}x')))
                .toList(),
            onChanged: (v) { if (v != null) setState(() => _defaultSpeed = v); },
          ),
        ),
        const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('小提示：首次使用建议先导入一个可信规则源，再搜索番剧。网络不稳定时可稍后重试，或在设置中检查网络连接。'))),
      ],
    );
  }

  Widget _disclaimerPage(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 20),
        Icon(Icons.gavel_rounded, size: 48, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text('使用须知与免责声明', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 18),
        const Text('AnimePlayer 是媒体播放与规则解析工具，不提供、托管或保证任何第三方视频内容的合法性、准确性或可用性。'),
        const SizedBox(height: 12),
        const Text('请仅导入和访问你有权使用的内容，遵守所在地法律法规、网站服务条款及版权要求。第三方规则、网站和网络服务由其各自运营者负责，可能随时变更或不可用。'),
        const SizedBox(height: 12),
        const Text('本应用不会要求你上传本地视频或字幕。导入的本地媒体由设备上的播放器读取；使用 WebDAV 等同步功能时，请自行确认账号、远端存储和备份内容的安全性。'),
        const SizedBox(height: 12),
        const Text('继续使用即表示你已阅读并理解上述说明。'),
        const SizedBox(height: 20),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _accepted,
          onChanged: (v) => setState(() => _accepted = v ?? false),
          title: const Text('我已阅读并同意以上使用须知'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
      ],
    );
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }
}
