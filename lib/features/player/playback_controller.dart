import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../../services/storage_service.dart';
import '../../models/playback_record.dart';
import '../../utils/episode_sort.dart';
import '../../services/subtitle_service.dart';
import '../../services/media_sniffer.dart';
import 'package:flutter/foundation.dart';

enum GestureMode { brightness, volume, seek }

class PlaybackState {
  final VideoPlayerController? controller;
  final bool isInitialized;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final double playbackSpeed;
  final GestureMode gestureMode;
  final double brightness;
  final double volume;
  
  final bool useSoftwareDecoder;
  final List<SubtitleItem> subtitles;
  final String? activeSubtitleText;
  final String errorMessage;

  const PlaybackState({
    this.controller,
    this.isInitialized = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.playbackSpeed = 1.0,
    this.gestureMode = GestureMode.seek,
    this.brightness = 1.0,
    this.volume = 1.0,
    this.useSoftwareDecoder = false,
    this.subtitles = const [],
    this.activeSubtitleText,
    this.errorMessage = '',
  });

  PlaybackState copyWith({
    VideoPlayerController? controller,
    bool? isInitialized,
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    double? playbackSpeed,
    GestureMode? gestureMode,
    double? brightness,
    double? volume,
    bool? useSoftwareDecoder,
    List<SubtitleItem>? subtitles,
    String? activeSubtitleText,
    String? errorMessage,
    bool clearController = false,
  }) {
    return PlaybackState(
      controller: clearController ? null : controller ?? this.controller,
      isInitialized: isInitialized ?? this.isInitialized,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isPlaying: isPlaying ?? this.isPlaying,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      gestureMode: gestureMode ?? this.gestureMode,
      brightness: brightness ?? this.brightness,
      volume: volume ?? this.volume,
      useSoftwareDecoder: useSoftwareDecoder ?? this.useSoftwareDecoder,
      subtitles: subtitles ?? this.subtitles,
      activeSubtitleText: activeSubtitleText ?? this.activeSubtitleText,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

final playbackControllerProvider = NotifierProvider<PlaybackController, PlaybackState>(PlaybackController.new);

class PlaybackController extends Notifier<PlaybackState> {
  final _storage = StorageService();
  Timer? _saveTimer;
  bool _saveInFlight = false;

  String _currentUrl = '';
  String _animeTitle = '';
  String _episodeTitle = '';
  String _ruleId = '';

  @override
  PlaybackState build() {
    ref.onDispose(() {
      _saveTimer?.cancel();
      _saveProgressToLocal();
      state.controller?.dispose();
    });
    return const PlaybackState();
  }

  Future<void> initialize(
    String url, {
    String animeTitle = '未知番剧',
    String episodeTitle = '未知剧集',
    String ruleId = '',
    bool useSoftwareDecoder = false,
  }) async {
    // Persist the previous episode before changing the URL/context.
    await _saveProgressToLocal();
    _currentUrl = url;
    _animeTitle = animeTitle;
    _episodeTitle = episodeTitle;
    _ruleId = ruleId;

    _saveTimer?.cancel();
    final previous = state.controller;
    state = state.copyWith(clearController: true, isInitialized: false,
        errorMessage: '', useSoftwareDecoder: useSoftwareDecoder);
    await previous?.dispose();

    final isLocal = !url.startsWith('http://') && !url.startsWith('https://');
    final options = VideoPlayerOptions(mixWithOthers: true);
    final headers = isLocal ? <String, String>{} : MediaSniffer.takeHeadersFor(url);
    final controller = isLocal
        ? VideoPlayerController.file(File(url), videoPlayerOptions: options)
        : VideoPlayerController.networkUrl(Uri.parse(url),
            httpHeaders: headers, videoPlayerOptions: options);

    state = state.copyWith(controller: controller);
    try {
      await controller.initialize();
      if (!isLocal) {
        final record = await _storage.getPlaybackRecord(url);
        if (record != null && record.progress > 0) {
          await controller.seekTo(Duration(milliseconds: record.progress));
        }
      }
      if (state.controller != controller) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      state = state.copyWith(isInitialized: true,
          duration: controller.value.duration, errorMessage: '');
      await controller.play();
      state = state.copyWith(isPlaying: true);
    } catch (error, stackTrace) {
      debugPrint('[PlaybackController] 初始化失败: $error\n$stackTrace');
      await controller.dispose();
      if (state.controller == controller) {
        state = state.copyWith(clearController: true, isInitialized: false,
            isPlaying: false, errorMessage: '视频初始化失败：$error');
      }
    }
  }

  Future<void> loadSubtitle(String filePath) async {
    final subtitles = await SubtitleService.loadFromFile(filePath);
    state = state.copyWith(subtitles: subtitles);
  }

  void _onTick() {
    final c = state.controller;
    if (c == null) return;

    final pos = c.value.position;

    String? activeText;
    for (final sub in state.subtitles) {
      if (pos >= sub.start && pos <= sub.end) {
        activeText = sub.text;
        break;
      }
    }

    state = state.copyWith(
      position: pos,
      duration: c.value.duration,
      isPlaying: c.value.isPlaying,
      playbackSpeed: c.value.playbackSpeed,
      activeSubtitleText: activeText,
    );

    if (c.value.isPlaying && _currentUrl.startsWith('http')) {
      _saveTimer ??= Timer.periodic(const Duration(seconds: 5), (_) => _saveProgressToLocal());
    } else {
      _saveTimer?.cancel();
      _saveTimer = null;
      _saveProgressToLocal();
    }
  }

  Future<void> _saveProgressToLocal() async {
    final c = state.controller;
    if (_saveInFlight || c == null || !c.value.isInitialized || _currentUrl.isEmpty) return;
    _saveInFlight = true;
    try {
      final record = PlaybackRecord(
        animeTitle: _animeTitle, episodeTitle: _episodeTitle,
        episodeSort: EpisodeSort.parse(_episodeTitle).episodeNumber,
        url: _currentUrl, ruleId: _ruleId,
        progress: c.value.position.inMilliseconds,
        duration: c.value.duration.inMilliseconds,
        lastUpdated: DateTime.now().millisecondsSinceEpoch,
      );
      await _storage.upsertPlaybackRecord(record);
    } catch (error, stackTrace) {
      debugPrint('[PlaybackController] 保存播放进度失败: $error\n$stackTrace');
    } finally {
      _saveInFlight = false;
    }
  }

  void updateGestureMode(GestureMode mode) => state = state.copyWith(gestureMode: mode);
  void setBrightness(double v) => state = state.copyWith(brightness: v.clamp(0.0, 1.0));
  void setVolume(double v) {
    final clamped = v.clamp(0.0, 1.0);
    state = state.copyWith(volume: clamped);
    state.controller?.setVolume(clamped);
  }
}
