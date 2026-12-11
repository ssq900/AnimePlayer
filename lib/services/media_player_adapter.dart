import 'dart:io';
import 'package:video_player/video_player.dart';

/// 🔥 播放器抽象门面
abstract class MediaPlayerAdapter {
  VideoPlayerController get controller;
  Future<void> initialize(String url, bool isLocal);
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);
  void dispose();
}

/// 默认实现：基于 Flutter 官方 video_player
class VideoPlayerAdapter implements MediaPlayerAdapter {
  late VideoPlayerController _controller;

  @override
  VideoPlayerController get controller => _controller;

  @override
  Future<void> initialize(String url, bool isLocal) async {
    if (isLocal) {
      _controller = VideoPlayerController.file(File(url));
    } else {
      _controller = VideoPlayerController.networkUrl(Uri.parse(url));
    }
    await _controller.initialize();
  }

  @override
  Future<void> play() => _controller.play();

  @override
  Future<void> pause() => _controller.pause();

  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);

  @override
  void dispose() {
    _controller.dispose();
  }
}
