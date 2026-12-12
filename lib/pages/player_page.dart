import 'dart:async';
import 'dart:io';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:file_picker/file_picker.dart';
import 'package:android_pip/android_pip.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/gallery_export_service.dart';
import '../features/player/playback_controller.dart';
import '../models/rule.dart';
import '../widgets/danmaku_overlay.dart';
import '../services/danmaku_provider.dart';
import '../services/download_service.dart';
import '../services/hls_mp4_service.dart';
import '../services/offline_cache_service.dart';
import '../services/dandanplay_service.dart';
import '../utils/episode_sort.dart';
import 'offline_cache_page.dart';

class PlayerPage extends ConsumerStatefulWidget {
  final String? videoUrl;
  final Map<String, String>? httpHeaders;
  final String? episodeUrl;
  final String? title;
  final String? animeTitle;
  final String? episodeTitle;
  final AnimeRule? rule;
  final List<EpisodeItem>? episodes;
  final List<DanmakuItem>? initialDanmakus;

  const PlayerPage({
    super.key,
    this.videoUrl,
    this.httpHeaders,
    this.episodeUrl,
    this.title,
    this.animeTitle,
    this.episodeTitle,
    this.rule,
    this.episodes,
    this.initialDanmakus,
  });

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  List<DanmakuItem> _currentDanmakus = [];
  bool _isLoadingDanmaku = false;

  bool _showControls = true;
  Timer? _hideControlsTimer;

  double _brightness = 1.0;
  double _volume = 0.5;
  double _seekPosition = 0.0;
  double _subtitleFontSize = 18.0;
  String _activeGesture = '';
  bool _isGestureActive = false;
  double _gestureStartX = 0;
  double _gestureStartY = 0;
  Duration _gestureStartPosition = Duration.zero;
  double _doubleTapX = 0;

  @override
  void initState() {
    super.initState();
    _currentDanmakus = widget.initialDanmakus ?? [];
    _initPlayer();
    final initialUrl = widget.videoUrl ?? widget.episodeUrl ?? '';
    if (_currentDanmakus.isEmpty &&
        (initialUrl.startsWith('http://') || initialUrl.startsWith('https://'))) {
      _loadRemoteDanmaku();
    }
    _startHideControlsTimer();
  }

  Future<void> _loadRemoteDanmaku() async {
    final anime = (widget.animeTitle ?? widget.title ?? '').trim();
    final episode = EpisodeSort.parse(widget.episodeTitle ?? '').episodeNumber;
    if (anime.length < 2 || episode == null || episode <= 0) return;
    if (mounted) setState(() => _isLoadingDanmaku = true);
    try {
      final items = await DandanplayService().fetchForEpisode(
        animeTitle: anime,
        episodeNumber: episode,
      );
      if (mounted) setState(() => _currentDanmakus = items);
    } catch (error) {
      debugPrint('[PlayerPage] DanDanPlay 弹幕加载失败: $error');
    } finally {
      if (mounted) setState(() => _isLoadingDanmaku = false);
    }
  }

  void _initPlayer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final url = (widget.videoUrl != null && widget.videoUrl!.isNotEmpty)
          ? widget.videoUrl!
          : (widget.episodeUrl ?? '');
      if (url.isNotEmpty) {
        ref.read(playbackControllerProvider.notifier).initialize(
          url,
          animeTitle: widget.animeTitle ?? widget.title ?? '未知番剧',
          episodeTitle: widget.episodeTitle ?? '未知剧集',
          ruleId: widget.rule?.id ?? '',
          httpHeaders: widget.httpHeaders,
        );
      }
    });
  }


  void _startHideControlsTimer() {
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _startHideControlsTimer();
  }

  Future<void> _pickLocalVideo() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.video);
    if (result != null && result.files.single.path != null) {
      ref.read(playbackControllerProvider.notifier).initialize(
        result.files.single.path!,
        animeTitle: '本地视频',
        episodeTitle: result.files.single.name,
      );
    }
  }

  Future<void> _pickLocalSubtitle() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['srt', 'vtt']);
    if (result != null && result.files.single.path != null) {
      await ref.read(playbackControllerProvider.notifier).loadSubtitle(result.files.single.path!);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ 字幕加载成功')));
    }
  }

  Future<void> _cacheCurrentMedia() async {
    final state = ref.read(playbackControllerProvider);
    final url = state.sourceUrl;
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) return;
    final progress = ValueNotifier<double>(0);
    final message = ValueNotifier<String>('正在准备离线缓存…');
    var closed = false;
    final navigator = Navigator.of(context, rootNavigator: true);
    final cacheTask = OfflineCacheService().cacheMedia(
      url: url,
      animeTitle: widget.animeTitle ?? widget.title ?? '未知番剧',
      episodeTitle: widget.episodeTitle ?? '未知剧集',
      headers: state.httpHeaders,
      danmakus: _currentDanmakus,
      onProgress: (value, detail) {
        progress.value = value;
        message.value = detail;
      },
    );
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('保存到离线缓存'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (_, value, __) => LinearProgressIndicator(value: value > 0 ? value : null),
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<String>(
              valueListenable: message,
              builder: (_, value, __) => Text(value),
            ),
            const SizedBox(height: 8),
            Text('视频与当前已加载的弹幕将保存在应用私有目录；不会出现在系统相册。', style: Theme.of(ctx).textTheme.bodySmall),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (ctx.mounted) Navigator.pop(ctx);
              closed = true;
            },
            child: const Text('后台继续'),
          ),
        ],
      ),
    );
    try {
      final entry = await cacheTask;
      if (mounted) {
        if (!closed && navigator.canPop()) navigator.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('离线缓存完成：${entry.episodeTitle}')),
        );
      }
    } catch (error) {
      if (mounted) {
        if (!closed && navigator.canPop()) navigator.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('离线缓存失败：$error'), backgroundColor: Colors.red),
        );
      }
    } finally {
      progress.dispose();
      message.dispose();
    }
  }

  Future<void> _selectAudioTrack() async {
    final player = ref.read(playbackControllerProvider).player;
    if (player == null) return;
    final tracks = player.state.tracks.audio;
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前视频没有可切换的音轨')));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('选择音轨')),
            ...tracks.map((track) => ListTile(
              title: Text(track.title?.isNotEmpty == true ? track.title! : '音轨 ${track.id}'),
              subtitle: Text([track.language, track.codec, track.channels].where((v) => v != null && v.isNotEmpty).join(' · ')),
              trailing: player.state.track.audio.id == track.id ? const Icon(Icons.check) : null,
              onTap: () async {
                await player.setAudioTrack(track);
                if (ctx.mounted) Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  Future<void> _selectSubtitleTrack() async {
    final player = ref.read(playbackControllerProvider).player;
    if (player == null) return;
    final tracks = player.state.tracks.subtitle;
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('当前视频没有内嵌字幕轨')));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('选择字幕轨')),
            ...tracks.map((track) => ListTile(
              title: Text(track.title?.isNotEmpty == true ? track.title! : '字幕轨 ${track.id}'),
              subtitle: Text([track.language, track.codec].where((v) => v != null && v.isNotEmpty).join(' · ')),
              trailing: player.state.track.subtitle.id == track.id ? const Icon(Icons.check) : null,
              onTap: () async {
                await player.setSubtitleTrack(track);
                if (ctx.mounted) Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  Future<void> _captureCurrentFrame() async {
    final state = ref.read(playbackControllerProvider);
    final player = state.player;
    if (player == null || !state.isInitialized) return;
    try {
      final bytes = await player.screenshot(format: 'image/jpeg');
      if (bytes == null || bytes.isEmpty) throw StateError('播放器未能生成截图');
      if (!mounted) return;
      await Share.shareXFiles(
        [XFile.fromData(bytes, mimeType: 'image/jpeg', name: 'animeplayer_frame.jpg')],
        text: 'AnimePlayer 视频截图',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('截图失败：$e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _enterPictureInPicture() async {
    if (!Platform.isAndroid) return;
    try {
      await AndroidPIP().enterPipMode();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('无法进入画中画：$e')),
        );
      }
    }
  }

  Future<void> _downloadCurrentMedia() async {
    final state = ref.read(playbackControllerProvider);
    final url = state.sourceUrl.isNotEmpty ? state.sourceUrl : (widget.videoUrl ?? widget.episodeUrl ?? '');
    if (!url.startsWith('http://') && !url.startsWith('https://')) return;

    final uri = Uri.tryParse(url);
    final isHls = uri?.path.toLowerCase().endsWith('.m3u8') ?? false;
    final baseName = '${widget.animeTitle ?? '视频'}_${widget.episodeTitle ?? DateTime.now().millisecondsSinceEpoch}';
    final path = uri?.path ?? '';
    final extension = path.contains('.') ? path.split('.').last.toLowerCase() : 'mp4';
    final safeExtension = const {'mp4', 'mkv', 'webm', 'mov', 'avi', '3gp', 'm4v'}.contains(extension)
        ? extension
        : 'mp4';
    if (!isHls) {
      await ref.read(downloadServiceProvider).addDownload(url, '$baseName.$safeExtension');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已加入下载队列')));
      }
      return;
    }

    final service = HlsMp4Service();
    final progress = ValueNotifier<double>(0);
    final detail = ValueNotifier<String>('正在读取 M3U8 播放列表…');
    var dialogClosed = false;
    final navigator = Navigator.of(context, rootNavigator: true);
    final task = service.convert(
      url: url,
      fileName: '$baseName.mp4',
      headers: state.httpHeaders,
      onProgress: (value, message) {
        progress.value = value;
        detail.value = message;
      },
    );
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('M3U8 转 MP4'),
        content: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<double>(
                valueListenable: progress,
                builder: (_, value, __) => LinearProgressIndicator(
                  value: value > 0 ? value : null,
                ),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<String>(
                valueListenable: detail,
                builder: (_, value, __) => Text(value),
              ),
              const SizedBox(height: 8),
              const Text(
                '将优先直接封装音视频流，不重新编码。DRM 加密流或 MP4 不支持的编码可能无法转换。',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await service.cancel();
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              dialogClosed = true;
            },
            child: const Text('取消下载'),
          ),
        ],
      ),
    );

    try {
      final path = await task;
      var gallerySaved = false;
      try {
        gallerySaved = await GalleryExportService().saveVideo(
          name: baseName,
          filePath: path,
          extension: 'mp4',
        );
      } catch (galleryError) {
        debugPrint('[PlayerPage] Gallery export failed: $galleryError');
      }
      if (mounted) {
        if (!dialogClosed && navigator.canPop()) navigator.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(gallerySaved
              ? 'MP4 已保存到相册 / AnimePlayer'
              : 'MP4 转换成功，保存在应用下载目录；无法写入系统相册')),
        );
      }
    } catch (e) {
      if (mounted) {
        if (!dialogClosed && navigator.canPop()) navigator.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('M3U8 下载失败：$e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      progress.dispose();
      detail.dispose();
    }
  }

  Future<void> _openExternalPlayer() async {
    final state = ref.read(playbackControllerProvider);
    final url = state.sourceUrl;
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('当前媒体地址不能交给外部播放器')),
        );
      }
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('没有可用的外部播放器')),
        );
      } else if (mounted && state.httpHeaders.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('提示：外部播放器不会自动继承网页 Cookie/请求头，部分防盗链线路可能无法播放')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('打开外部播放器失败：$error')),
        );
      }
    }
  }

  void _toggleDecoder() {
    final state = ref.read(playbackControllerProvider);
    if (state.player == null) return;
    
    final currentPos = state.position;
    
    ref.read(playbackControllerProvider.notifier).initialize(
      state.sourceUrl,
      animeTitle: widget.animeTitle ?? '未知',
      episodeTitle: widget.episodeTitle ?? '未知',
      ruleId: widget.rule?.id ?? '',
      useSoftwareDecoder: !state.useSoftwareDecoder,
      httpHeaders: state.httpHeaders,
    ).then((_) {
      ref.read(playbackControllerProvider.notifier).seek(currentPos);
    });
  }

  void _onGestureStart(DragStartDetails details) {
    final state = ref.read(playbackControllerProvider);
    if (!state.isInitialized) return;
    
    final width = MediaQuery.of(context).size.width;
    _gestureStartX = details.globalPosition.dx;
    _gestureStartY = details.globalPosition.dy;
    _gestureStartPosition = state.position;

    if (_gestureStartX < width / 3) {
      _activeGesture = 'brightness';
      _brightness = state.brightness;
    } else if (_gestureStartX > width * 2 / 3) {
      _activeGesture = 'volume';
      _volume = state.volume;
    } else {
      _activeGesture = 'seek';
      _seekPosition = state.position.inMilliseconds / (state.duration.inMilliseconds == 0 ? 1 : state.duration.inMilliseconds);
    }
    setState(() => _isGestureActive = true);
  }

  void _onGestureUpdate(DragUpdateDetails details) {
    if (!_isGestureActive) return;
    final state = ref.read(playbackControllerProvider);
    final notifier = ref.read(playbackControllerProvider.notifier);

    final dy = details.globalPosition.dy - _gestureStartY;
    final dx = details.globalPosition.dx - _gestureStartX;

    if (_activeGesture == 'brightness') {
      _brightness -= dy / 200;
      _brightness = _brightness.clamp(0.0, 1.0);
      notifier.setBrightness(_brightness);
      setState(() {});
    } else if (_activeGesture == 'volume') {
      _volume -= dy / 200;
      _volume = _volume.clamp(0.0, 1.0);
      notifier.setVolume(_volume);
      setState(() {});
    } else if (_activeGesture == 'seek') {
      final duration = state.duration;
      if (duration.inMilliseconds == 0) return;
      final deltaMs = (dx / MediaQuery.of(context).size.width) * duration.inMilliseconds * 1.5;
      final newPos = _gestureStartPosition + Duration(milliseconds: deltaMs.toInt());
      _seekPosition = (newPos.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
      setState(() {});
    }
  }

  void _onGestureEnd(DragEndDetails details) {
    final state = ref.read(playbackControllerProvider);
    if (_activeGesture == 'seek' && state.player != null) {
      final duration = state.duration;
      final targetMs = (duration.inMilliseconds * _seekPosition).toInt();
      ref.read(playbackControllerProvider.notifier).seek(Duration(milliseconds: targetMs));
    }
    setState(() => _isGestureActive = false);
    _startHideControlsTimer();
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playbackControllerProvider);
    
    if (state.status == PlaybackStatus.failed) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: Colors.white70, size: 44),
                const SizedBox(height: 12),
                const Text('视频初始化失败', style: TextStyle(color: Colors.white, fontSize: 18)),
                const SizedBox(height: 8),
                Text(
                  state.errorMessage ?? '未知播放错误',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _initPlayer,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!state.isInitialized || state.player == null || state.videoController == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final player = state.player!;
    final isLocal = !state.sourceUrl.startsWith('http');

    return Scaffold(
      backgroundColor: Colors.black,
      endDrawer: _buildEpisodeDrawer(),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        onDoubleTapDown: (details) {
          _doubleTapX = details.globalPosition.dx;
        },
        onDoubleTap: () {
          final width = MediaQuery.of(context).size.width;
          if (_doubleTapX < width * 0.32) {
            _seekBy(const Duration(seconds: -10));
          } else if (_doubleTapX > width * 0.68) {
            _seekBy(const Duration(seconds: 10));
          } else {
            ref.read(playbackControllerProvider.notifier).togglePlayPause();
            _startHideControlsTimer();
          }
        },
        onPanStart: _onGestureStart,
        onPanUpdate: _onGestureUpdate,
        onPanEnd: _onGestureEnd,
        child: Stack(
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: (player.state.width != null && player.state.height != null && player.state.height! > 0)
                    ? player.state.width! / player.state.height!
                    : 16 / 9,
                child: Video(
                  controller: state.videoController!,
                  controls: NoVideoControls,
                  pauseUponEnteringBackgroundMode: !state.backgroundPlaybackEnabled,
                  resumeUponEnteringForegroundMode: true,
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: _isLoadingDanmaku
                    ? const SizedBox()
                    : DanmakuOverlay(
                        danmakus: _currentDanmakus,
                        currentPosition: state.position.inMilliseconds / 1000.0,
                        isPlaying: state.isPlaying,
                        playbackSpeed: state.playbackSpeed,
                      ),
              ),
            ),
            if (state.activeSubtitleText != null)
              Positioned(
                bottom: _showControls ? 100 : 40,
                left: 20, right: 20,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      state.activeSubtitleText!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: _subtitleFontSize,
                        fontWeight: FontWeight.bold,
                        shadows: [Shadow(blurRadius: 2, color: Colors.black)],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showControls) _buildControlsLayer(context, state, isLocal),
            if (_isGestureActive && _activeGesture != 'seek') _buildGestureHUD(),
            if (_isGestureActive && _activeGesture == 'seek') _buildSeekHUD(state),
          ],
        ),
      ),
    );
  }

  void _seekBy(Duration offset) {
    final state = ref.read(playbackControllerProvider);
    if (state.duration.inMilliseconds <= 0) return;
    final target = state.position + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > state.duration ? state.duration : target);
    ref.read(playbackControllerProvider.notifier).seek(clamped);
    _startHideControlsTimer();
  }

  Widget _buildControlsLayer(BuildContext context, PlaybackState state, bool isLocal) {
    final position = state.duration.inMilliseconds <= 0
        ? 0.0
        : (state.position.inMilliseconds / state.duration.inMilliseconds).clamp(0.0, 1.0);
    return Container(
      color: Colors.black12,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xDD000000), Colors.transparent],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: '返回',
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.animeTitle ?? widget.title ?? '本地播放',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                          if ((widget.episodeTitle ?? '').isNotEmpty)
                            Text(
                              widget.episodeTitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                    if (widget.episodes != null && widget.episodes!.isNotEmpty)
                      IconButton(
                        tooltip: '选集',
                        icon: const Icon(Icons.playlist_play_rounded, color: Colors.white),
                        onPressed: () => Scaffold.of(context).openEndDrawer(),
                      ),
                    PopupMenuButton<String>(
                      tooltip: '更多播放工具',
                      icon: const Icon(Icons.more_vert, color: Colors.white),
                      onSelected: (value) {
                        if (value == 'pick_video') _pickLocalVideo();
                        if (value == 'pick_sub') _pickLocalSubtitle();
                        if (value == 'toggle_decoder') _toggleDecoder();
                        if (value == 'external_player') _openExternalPlayer();
                        if (value == 'download') _downloadCurrentMedia();
                        if (value == 'pip') _enterPictureInPicture();
                        if (value == 'capture') _captureCurrentFrame();
                        if (value == 'audio_track') _selectAudioTrack();
                        if (value == 'subtitle_track') _selectSubtitleTrack();
                        if (value == 'offline_cache') _cacheCurrentMedia();
                        if (value == 'open_cache') Navigator.push(context, MaterialPageRoute(builder: (_) => const OfflineCachePage()));
                        if (value == 'loop') ref.read(playbackControllerProvider.notifier).toggleLoop();
                        if (value == 'background') ref.read(playbackControllerProvider.notifier).toggleBackgroundPlayback();
                        if (value == 'subtitle_larger') setState(() => _subtitleFontSize = (_subtitleFontSize + 2).clamp(14, 34).toDouble());
                        if (value == 'subtitle_smaller') setState(() => _subtitleFontSize = (_subtitleFontSize - 2).clamp(14, 34).toDouble());
                        if (value == 'subtitle_delay_plus') {
                          final current = ref.read(playbackControllerProvider).subtitleOffsetMs;
                          ref.read(playbackControllerProvider.notifier).setSubtitleOffset(current + 250);
                        }
                        if (value == 'subtitle_delay_minus') {
                          final current = ref.read(playbackControllerProvider).subtitleOffsetMs;
                          ref.read(playbackControllerProvider.notifier).setSubtitleOffset(current - 250);
                        }
                        _startHideControlsTimer();
                      },
                      itemBuilder: (context) => [
                        if (isLocal) const PopupMenuItem(value: 'pick_video', child: Text('打开其他本地视频')),
                        const PopupMenuItem(value: 'pick_sub', child: Text('导入本地字幕 (SRT/VTT)')),
                        PopupMenuItem(value: 'loop', child: Text(state.loopEnabled ? '关闭单集循环' : '开启单集循环')),
                        const PopupMenuItem(value: 'subtitle_larger', child: Text('字幕放大')),
                        const PopupMenuItem(value: 'subtitle_smaller', child: Text('字幕缩小')),
                        const PopupMenuItem(value: 'subtitle_delay_minus', child: Text('字幕提前 0.25 秒')),
                        const PopupMenuItem(value: 'subtitle_delay_plus', child: Text('字幕延后 0.25 秒')),
                        PopupMenuItem(
                          value: 'toggle_decoder',
                          child: Text(state.useSoftwareDecoder ? '当前：软件解码 (切换硬件)' : '当前：硬件解码 (切换软件)'),
                        ),
                        if (!isLocal) const PopupMenuItem(value: 'external_player', child: Text('用外部播放器打开')),
                        if (!isLocal) const PopupMenuItem(value: 'download', child: Text('下载到本地')),
                        if (Platform.isAndroid) const PopupMenuItem(value: 'pip', child: Text('画中画播放')),
                        const PopupMenuItem(value: 'capture', child: Text('截图当前画面')),
                        const PopupMenuItem(value: 'audio_track', child: Text('切换音轨')),
                        const PopupMenuItem(value: 'subtitle_track', child: Text('切换内嵌字幕轨')),
                        if (!isLocal) const PopupMenuItem(value: 'offline_cache', child: Text('保存到离线缓存')),
                        const PopupMenuItem(value: 'open_cache', child: Text('查看离线缓存')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _roundPlayerButton(
                  icon: Icons.replay_10_rounded,
                  tooltip: '后退 10 秒',
                  onPressed: () => _seekBy(const Duration(seconds: -10)),
                  size: 48,
                ),
                const SizedBox(width: 28),
                _roundPlayerButton(
                  icon: state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  tooltip: state.isPlaying ? '暂停' : '播放',
                  onPressed: () {
                    ref.read(playbackControllerProvider.notifier).togglePlayPause();
                    _startHideControlsTimer();
                  },
                  size: 64,
                  primary: true,
                ),
                const SizedBox(width: 28),
                _roundPlayerButton(
                  icon: Icons.forward_10_rounded,
                  tooltip: '前进 10 秒',
                  onPressed: () => _seekBy(const Duration(seconds: 10)),
                  size: 48,
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xE6000000)],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                        activeTrackColor: Theme.of(context).colorScheme.primary,
                        inactiveTrackColor: Colors.white30,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        value: position,
                        onChanged: state.duration.inMilliseconds <= 0
                            ? null
                            : (value) => ref.read(playbackControllerProvider.notifier).seek(
                                  Duration(milliseconds: (state.duration.inMilliseconds * value).round()),
                                ),
                        onChangeStart: (_) => _hideControlsTimer?.cancel(),
                        onChangeEnd: (_) => _startHideControlsTimer(),
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          '${_formatDuration(state.position)} / ${_formatDuration(state.duration)}',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                        const Spacer(),
                        _compactToolButton(
                          icon: Icons.subtitles_rounded,
                          label: '字幕',
                          onPressed: _selectSubtitleTrack,
                        ),
                        const SizedBox(width: 14),
                        _compactToolButton(
                          icon: Icons.audiotrack_rounded,
                          label: '音轨',
                          onPressed: _selectAudioTrack,
                        ),
                        const SizedBox(width: 14),
                        PopupMenuButton<double>(
                          tooltip: '播放速度',
                          initialValue: state.playbackSpeed,
                          onSelected: (speed) {
                            ref.read(playbackControllerProvider.notifier).setPlaybackSpeed(speed);
                            _startHideControlsTimer();
                          },
                          itemBuilder: (_) => const [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
                              .map((v) => PopupMenuItem(value: v, child: Text('${v}x')))
                              .toList(),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.speed_rounded, color: Colors.white70, size: 17),
                              const SizedBox(width: 4),
                              Text('${state.playbackSpeed}x', style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundPlayerButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    required double size,
    bool primary = false,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: size,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: primary ? Colors.white24 : Colors.black38,
        fixedSize: Size(size + 18, size + 18),
      ),
      icon: Icon(icon),
    );
  }

  Widget _compactToolButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 17),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildGestureHUD() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _activeGesture == 'volume' ? Icons.volume_up : Icons.brightness_6,
              color: Colors.white,
              size: 40,
            ),
            const SizedBox(height: 8),
            Text(
              '${(_activeGesture == 'volume' ? _volume * 100 : _brightness * 100).toInt()}%',
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeekHUD(PlaybackState state) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        margin: const EdgeInsets.only(bottom: 80),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(20)),
        child: Text(
          _formatDuration(Duration(milliseconds: (state.duration.inMilliseconds * _seekPosition).toInt())),
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildEpisodeDrawer() {
    final eps = widget.episodes ?? [];
    return Drawer(
      backgroundColor: const Color(0xFF1E1E1E),
      child: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('选集', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            const Divider(color: Colors.white24),
            Expanded(
              child: eps.isEmpty
                  ? const Center(child: Text('暂无剧集信息', style: TextStyle(color: Colors.white54)))
                  : ListView.builder(
                      itemCount: eps.length,
                      itemBuilder: (context, index) {
                        final ep = eps[index];
                        final isCurrent = ep.title == widget.episodeTitle;
                        return ListTile(
                          title: Text(
                            ep.title,
                            style: TextStyle(color: isCurrent ? Colors.redAccent : Colors.white),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return duration.inHours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}
