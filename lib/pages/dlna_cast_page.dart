import 'package:flutter/material.dart';
import 'package:media_cast_dlna/media_cast_dlna.dart';

/// Android DLNA casting for directly reachable MP4 URLs.
/// Authenticated/HLS/local resources are deliberately not offered because
/// most renderers cannot reuse the app's cookies or request headers.
class DlnaCastPage extends StatefulWidget {
  final String mediaUrl;
  final String title;

  const DlnaCastPage({
    super.key,
    required this.mediaUrl,
    required this.title,
  });

  @override
  State<DlnaCastPage> createState() => _DlnaCastPageState();
}

class _DlnaCastPageState extends State<DlnaCastPage> {
  final MediaCastDlnaApi _api = MediaCastDlnaApi();
  bool _searching = true;
  bool _casting = false;
  String? _error;
  List<DlnaDevice> _devices = [];

  @override
  void initState() {
    super.initState();
    _discover();
  }

  Future<void> _discover() async {
    if (!mounted) return;
    setState(() {
      _searching = true;
      _error = null;
      _devices = [];
    });
    try {
      await _api.initializeUpnpService();
      await _api.startDiscovery(
        DiscoveryOptions(
          timeout: DiscoveryTimeout(seconds: 8),
          searchTarget: SearchTarget(target: 'upnp:rootdevice'),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 8));
      final devices = await _api.getDiscoveredDevices();
      if (!mounted) return;
      setState(() {
        _devices = devices
            .where((device) => device.deviceType.contains('MediaRenderer'))
            .toList();
        _searching = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _error = '搜索投屏设备失败：$error';
      });
    }
  }

  Future<void> _cast(DlnaDevice device) async {
    if (_casting) return;
    setState(() => _casting = true);
    try {
      await _api.setMediaUri(
        device.udn,
        Url(value: widget.mediaUrl),
        VideoMetadata(
          title: widget.title,
          upnpClass: 'object.item.videoItem.movie',
        ),
      );
      await _api.play(device.udn);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已向 ${device.friendlyName} 发送播放请求')),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('投屏失败：$error')),
      );
    } finally {
      if (mounted) setState(() => _casting = false);
    }
  }

  @override
  void dispose() {
    _api.stopDiscovery();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('投屏到电视'),
        actions: [
          IconButton(
            onPressed: _searching ? null : _discover,
            icon: const Icon(Icons.refresh),
            tooltip: '重新搜索',
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              '请确保手机和电视连接同一个 Wi-Fi。当前版本支持 Android DLNA，且仅支持电视可直接访问的 HTTP/HTTPS MP4 地址；需要 Cookie 的视频、M3U8 和本地文件暂不支持。',
            ),
          ),
          if (_searching) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          if (!_searching && _devices.isEmpty && _error == null)
            const Expanded(
              child: Center(child: Text('没有发现 DLNA 播放设备，请检查同一 Wi-Fi 和电视的投屏设置。')),
            )
          else
            Expanded(
              child: ListView.separated(
                itemCount: _devices.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final device = _devices[index];
                  return ListTile(
                    leading: const Icon(Icons.tv),
                    title: Text(device.friendlyName),
                    subtitle: Text('${device.manufacturerDetails.manufacturer} · ${device.ipAddress.value}'),
                    trailing: _casting
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.cast),
                    onTap: _casting ? null : () => _cast(device),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
