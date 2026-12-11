import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/storage_service.dart';
import '../../models/playback_record.dart';
import '../../utils/episode_sort.dart';
import '../../services/subtitle_service.dart';

enum GestureMode { brightness, volume, seek }
enum PlaybackStatus { idle, loading, ready, failed }

class PlaybackState {
  final VideoPlayerController? controller;
  final bool isInitialized;
  final PlaybackStatus status;
  final String? errorMessage;
  final Map<String, String> httpHeaders;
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
  final bool loopEnabled;
  final int subtitleOffsetMs;

  const PlaybackState({
    this.controller,
    this.isInitialized = false,
    this.status = PlaybackStatus.idle,
    this.errorMessage,
    this.httpHeaders = const <String, String>{},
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
    this.loopEnabled = false,
    this.subtitleOffsetMs = 0,
  });

  PlaybackState copyWith({
    VideoPlayerController? controller,
    bool? isInitialized,
    PlaybackStatus? status,
    String? errorMessage,
    bool clearError = false,
    bool? clearController,
    Map<String, String>? httpHeaders,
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
    bool? loopEnabled,
    int? subtitleOffsetMs,
  }) {
    return PlaybackState(
      controller: clearController == true ? null : (controller ?? this.controller),
      isInitialized: isInitialized ?? this.isInitialized,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      httpHeaders: httpHeaders ?? this.httpHeaders,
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
      loopEnabled: loopEnabled ?? this.loopEnabled,
      subtitleOffsetMs: subtitleOffsetMs ?? this.subtitleOffsetMs,
    );
  }
}

final playbackControllerProvider = NotifierProvider<PlaybackController, PlaybackState>(PlaybackController.new);

class PlaybackController extends Notifier<PlaybackState> {
  final _storage = StorageService();
  Timer? _saveTimer;
  int _initializationGeneration = 0;
  bool _loopSeekPending = false;

  String _currentUrl = '';
  String _animeTitle = '';
  String _episodeTitle = '';
  String _ruleId = '';

  @override
  PlaybackState build() {
    ref.onDispose(() {
      state.controller?.dispose();
      _saveTimer?.cancel();
    });
    return const PlaybackState();
  }

  Future<void> initialize(
    String url, {
    String animeTitle = '未知番剧',
    String episodeTitle = '未知剧集',
    String ruleId = '',
    bool useSoftwareDecoder = false,
    Map<String, String>? httpHeaders,
  }) async {
    final generation = ++_initializationGeneration;
    _currentUrl = url;
    _animeTitle = animeTitle;
    _episodeTitle = episodeTitle;
    _ruleId = ruleId;

    final previousController = state.controller;
    state = state.copyWith(
      clearController: true,
      isInitialized: false,
      status: PlaybackStatus.loading,
      clearError: true,
      httpHeaders: httpHeaders ?? const <String, String>{},
      isPlaying: false,
      useSoftwareDecoder: useSoftwareDecoder,
    );
    await previousController?.dispose();
    if (generation != _initializationGeneration) return;

    final isLocal = !url.startsWith('http://') && !url.startsWith('https://');
    final options = VideoPlayerOptions(mixWithOthers: true);
    final controller = isLocal
        ? VideoPlayerController.file(File(url), videoPlayerOptions: options)
        : VideoPlayerController.networkUrl(
            Uri.parse(url),
            httpHeaders: httpHeaders ?? const <String, String>{},
            videoPlayerOptions: options,
          );

    state = state.copyWith(controller: controller);
    try {
      await controller.initialize();
      if (generation != _initializationGeneration) {
        await controller.dispose();
        return;
      }

      if (!isLocal) {
        final record = await _storage.getPlaybackRecord(url);
        if (generation != _initializationGeneration) {
          await controller.dispose();
          return;
        }
        if (record != null && record.progress > 0) {
          await controller.seekTo(Duration(milliseconds: record.progress));
        }
      }

      if (generation != _initializationGeneration) {
        await controller.dispose();
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final defaultSpeed = prefs.getDouble('default_playback_speed') ?? 1.0;
      await controller.setPlaybackSpeed(defaultSpeed.clamp(0.25, 3.0));
      controller.addListener(_onTick);
      state = state.copyWith(
        playbackSpeed: defaultSpeed,
        isInitialized: true,
        status: PlaybackStatus.ready,
        duration: controller.value.duration,
      );
      await controller.play();
      if (generation == _initializationGeneration) {
        state = state.copyWith(isPlaying: true);
      }
    } catch (e) {
      await controller.dispose();
      if (generation == _initializationGeneration) {
        state = state.copyWith(
          clearController: true,
          isInitialized: false,
          status: PlaybackStatus.failed,
          errorMessage: e.toString(),
          isPlaying: false,
        );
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
    final subtitlePosition = pos + Duration(milliseconds: state.subtitleOffsetMs);

    if (state.loopEnabled &&
        c.value.duration > Duration.zero &&
        pos >= c.value.duration - const Duration(milliseconds: 350) &&
        !_loopSeekPending) {
      _loopSeekPending = true;
      c.seekTo(Duration.zero).whenComplete(() => _loopSeekPending = false);
    }

    String? activeText;
    for (final sub in state.subtitles) {
      if (subtitlePosition >= sub.start && subtitlePosition <= sub.end) {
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
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(seconds: 5), _saveProgressToLocal);
    }
  }

  Future<void> _saveProgressToLocal() async {
    final c = state.controller;
    if (c == null || !c.value.isInitialized || _currentUrl.isEmpty) return;

    final record = PlaybackRecord(
      animeTitle: _animeTitle,
      episodeTitle: _episodeTitle,
      episodeSort: EpisodeSort.parse(_episodeTitle).episodeNumber,
      url: _currentUrl,
      ruleId: _ruleId,
      progress: c.value.position.inMilliseconds,
      duration: c.value.duration.inMilliseconds,
      lastUpdated: DateTime.now().millisecondsSinceEpoch,
    );

    await _storage.upsertPlaybackRecord(record);
  }

  void toggleLoop() {
    state = state.copyWith(loopEnabled: !state.loopEnabled);
  }

  void setSubtitleOffset(int milliseconds) {
    state = state.copyWith(subtitleOffsetMs: milliseconds.clamp(-10000, 10000).toInt());
    _onTick();
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final safeSpeed = speed.clamp(0.25, 3.0);
    await state.controller?.setPlaybackSpeed(safeSpeed);
    state = state.copyWith(playbackSpeed: safeSpeed);
  }

  void updateGestureMode(GestureMode mode) => state = state.copyWith(gestureMode: mode);
  void setBrightness(double v) => state = state.copyWith(brightness: v.clamp(0.0, 1.0));
  void setVolume(double v) {
    final clamped = v.clamp(0.0, 1.0);
    state = state.copyWith(volume: clamped);
    state.controller?.setVolume(clamped);
  }
}
