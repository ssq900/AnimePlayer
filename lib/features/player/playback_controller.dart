import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/storage_service.dart';
import '../../models/playback_record.dart';
import '../../utils/episode_sort.dart';
import '../../services/subtitle_service.dart';
import '../../services/hls_mp4_service.dart';

enum GestureMode { brightness, volume, seek }
enum PlaybackStatus { idle, loading, ready, failed }

class PlaybackState {
  final Player? player;
  final VideoController? videoController;
  final bool isInitialized;
  final PlaybackStatus status;
  final String? errorMessage;
  final Map<String, String> httpHeaders;
  final String sourceUrl;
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
  final bool backgroundPlaybackEnabled;
  final int subtitleOffsetMs;

  const PlaybackState({
    this.player,
    this.videoController,
    this.isInitialized = false,
    this.status = PlaybackStatus.idle,
    this.errorMessage,
    this.httpHeaders = const {},
    this.sourceUrl = '',
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.playbackSpeed = 1,
    this.gestureMode = GestureMode.seek,
    this.brightness = 1,
    this.volume = 1,
    this.useSoftwareDecoder = false,
    this.subtitles = const [],
    this.activeSubtitleText,
    this.loopEnabled = false,
    this.backgroundPlaybackEnabled = false,
    this.subtitleOffsetMs = 0,
  });

  PlaybackState copyWith({
    Player? player,
    VideoController? videoController,
    bool clearPlayer = false,
    bool clearVideoController = false,
    bool? isInitialized,
    PlaybackStatus? status,
    String? errorMessage,
    bool clearError = false,
    Map<String, String>? httpHeaders,
    String? sourceUrl,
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
    bool clearActiveSubtitle = false,
    bool? loopEnabled,
    bool? backgroundPlaybackEnabled,
    int? subtitleOffsetMs,
  }) => PlaybackState(
    player: clearPlayer ? null : (player ?? this.player),
    videoController: clearVideoController ? null : (videoController ?? this.videoController),
    isInitialized: isInitialized ?? this.isInitialized,
    status: status ?? this.status,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    httpHeaders: httpHeaders ?? this.httpHeaders,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    isPlaying: isPlaying ?? this.isPlaying,
    playbackSpeed: playbackSpeed ?? this.playbackSpeed,
    gestureMode: gestureMode ?? this.gestureMode,
    brightness: brightness ?? this.brightness,
    volume: volume ?? this.volume,
    useSoftwareDecoder: useSoftwareDecoder ?? this.useSoftwareDecoder,
    subtitles: subtitles ?? this.subtitles,
    activeSubtitleText: clearActiveSubtitle ? null : (activeSubtitleText ?? this.activeSubtitleText),
    loopEnabled: loopEnabled ?? this.loopEnabled,
    backgroundPlaybackEnabled: backgroundPlaybackEnabled ?? this.backgroundPlaybackEnabled,
    subtitleOffsetMs: subtitleOffsetMs ?? this.subtitleOffsetMs,
  );
}

final playbackControllerProvider =
    NotifierProvider<PlaybackController, PlaybackState>(PlaybackController.new);

class PlaybackController extends Notifier<PlaybackState> {
  final _storage = StorageService();
  Timer? _saveTimer;
  int _generation = 0;
  bool _loopSeekPending = false;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  String _animeTitle = '';
  String _episodeTitle = '';
  String _ruleId = '';

  @override
  PlaybackState build() {
    ref.onDispose(() {
      _saveTimer?.cancel();
      for (final subscription in _subscriptions) {
        subscription.cancel();
      }
      state.player?.dispose();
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
    final generation = ++_generation;
    final requestedHeaders = httpHeaders ?? const <String, String>{};
    final isRemoteUrl = url.startsWith('http://') || url.startsWith('https://');
    final safeHeaders = isRemoteUrl
        ? await HlsMp4Service().safeHeadersForPlayback(url, requestedHeaders)
        : const <String, String>{};
    if (generation != _generation) return;
    _animeTitle = animeTitle;
    _episodeTitle = episodeTitle;
    _ruleId = ruleId;
    _saveTimer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();

    final previous = state.player;
    state = state.copyWith(
      clearPlayer: true,
      clearVideoController: true,
      isInitialized: false,
      status: PlaybackStatus.loading,
      clearError: true,
      httpHeaders: safeHeaders,
      sourceUrl: url,
      isPlaying: false,
      useSoftwareDecoder: useSoftwareDecoder,
      position: Duration.zero,
      duration: Duration.zero,
      clearActiveSubtitle: true,
    );
    await previous?.dispose();
    if (generation != _generation) return;

    final player = Player();
    final videoController = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        hwdec: useSoftwareDecoder ? 'no' : 'auto-safe',
        enableHardwareAcceleration: !useSoftwareDecoder,
      ),
    );
    state = state.copyWith(player: player, videoController: videoController);

    try {
      final isLocal = !url.startsWith('http://') && !url.startsWith('https://');
      final media = isLocal
          ? Media(url)
          : Media(url, httpHeaders: safeHeaders);
      await player.open(media, play: false);
      if (generation != _generation) {
        await player.dispose();
        return;
      }

      if (!isLocal) {
        final record = await _storage.getPlaybackRecord(url);
        if (generation != _generation) {
          await player.dispose();
          return;
        }
        if (record != null && record.progress > 0) {
          await player.seek(Duration(milliseconds: record.progress));
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final defaultSpeed = (prefs.getDouble('default_playback_speed') ?? 1.0)
          .clamp(0.25, 3.0).toDouble();
      await player.setRate(defaultSpeed);

      _subscriptions.add(player.stream.position.listen(_onPosition));
      _subscriptions.add(player.stream.duration.listen((duration) {
        if (generation == _generation) {
          state = state.copyWith(duration: duration);
        }
      }));
      _subscriptions.add(player.stream.playing.listen((playing) {
        if (generation == _generation) state = state.copyWith(isPlaying: playing);
      }));
      _subscriptions.add(player.stream.error.listen((error) {
        if (generation == _generation && error.isNotEmpty) {
          state = state.copyWith(status: PlaybackStatus.failed, errorMessage: error);
        }
      }));

      if (generation != _generation) {
        await player.dispose();
        return;
      }
      state = state.copyWith(
        isInitialized: true,
        status: PlaybackStatus.ready,
        playbackSpeed: defaultSpeed,
        duration: player.state.duration,
      );
      await player.play();
    } catch (error) {
      await player.dispose();
      if (generation == _generation) {
        state = state.copyWith(
          clearPlayer: true,
          clearVideoController: true,
          isInitialized: false,
          status: PlaybackStatus.failed,
          errorMessage: error.toString(),
          isPlaying: false,
        );
      }
    }
  }

  void _onPosition(Duration position) {
    final player = state.player;
    if (player == null) return;
    final duration = state.duration > Duration.zero ? state.duration : player.state.duration;
    final subtitlePosition = position + Duration(milliseconds: state.subtitleOffsetMs);
    if (state.loopEnabled && duration > Duration.zero &&
        position >= duration - const Duration(milliseconds: 350) && !_loopSeekPending) {
      _loopSeekPending = true;
      player.seek(Duration.zero).whenComplete(() => _loopSeekPending = false);
    }

    String? activeText;
    for (final subtitle in state.subtitles) {
      if (subtitlePosition >= subtitle.start && subtitlePosition <= subtitle.end) {
        activeText = subtitle.text;
        break;
      }
    }
    state = state.copyWith(
      position: position,
      duration: duration,
      activeSubtitleText: activeText,
      clearActiveSubtitle: activeText == null,
    );
    if (player.state.playing && state.sourceUrl.startsWith('http')) {
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(seconds: 5), _saveProgressToLocal);
    }
  }

  Future<void> _saveProgressToLocal() async {
    final player = state.player;
    if (player == null || state.sourceUrl.isEmpty) return;
    final record = PlaybackRecord(
      animeTitle: _animeTitle,
      episodeTitle: _episodeTitle,
      episodeSort: EpisodeSort.parse(_episodeTitle).episodeNumber,
      url: state.sourceUrl,
      ruleId: _ruleId,
      progress: state.position.inMilliseconds,
      duration: state.duration.inMilliseconds,
      lastUpdated: DateTime.now().millisecondsSinceEpoch,
    );
    await _storage.upsertPlaybackRecord(record);
  }

  Future<void> loadSubtitle(String filePath) async {
    final subtitles = await SubtitleService.loadFromFile(filePath);
    state = state.copyWith(subtitles: subtitles);
  }

  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    await state.player?.setSubtitleTrack(track);
  }

  Future<void> setAudioTrack(AudioTrack track) async {
    await state.player?.setAudioTrack(track);
  }

  void toggleLoop() => state = state.copyWith(loopEnabled: !state.loopEnabled);

  void toggleBackgroundPlayback() => state = state.copyWith(
    backgroundPlaybackEnabled: !state.backgroundPlaybackEnabled,
  );

  void setSubtitleOffset(int milliseconds) {
    state = state.copyWith(subtitleOffsetMs: milliseconds.clamp(-10000, 10000).toInt());
    _onPosition(state.position);
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final safeSpeed = speed.clamp(0.25, 3.0).toDouble();
    await state.player?.setRate(safeSpeed);
    state = state.copyWith(playbackSpeed: safeSpeed);
  }

  Future<void> seek(Duration position) async {
    await state.player?.seek(position);
    _onPosition(position);
  }

  Future<void> togglePlayPause() async {
    final player = state.player;
    if (player == null) return;
    if (player.state.playing) {
      await player.pause();
    } else {
      await player.play();
    }
  }

  void updateGestureMode(GestureMode mode) => state = state.copyWith(gestureMode: mode);
  void setBrightness(double value) => state = state.copyWith(brightness: value.clamp(0.0, 1.0).toDouble());

  void setVolume(double value) {
    final volume = value.clamp(0.0, 1.0).toDouble();
    state = state.copyWith(volume: volume);
    state.player?.setVolume(volume * 100);
  }
}
