# Player engine decisions

## Web rendering

On Android, the existing `flutter_inappwebview` backend wraps Android's
`android.webkit.WebView`, which is Chromium-based. Replacing it with a separate
CEF runtime on Android would not replace the system WebView engine and would
increase APK size and maintenance cost. The app therefore keeps Android's
Chromium WebView and should expose its version/User-Agent in diagnostics.
Desktop CEF support is a separate platform project, not part of this Android
engine selection.

## 4K upscaling

The current playback renderer is Flutter's `video_player` texture backed by
the platform player. It does not expose a shader-chain API to Dart, so an
Anime4K/AI super-resolution toggle would be cosmetic rather than real.
A real implementation needs a GPU frame-processing backend (for example
Media3 video effects on Android or an MPV/Anime4K renderer on supported desktop
targets), capability detection, thermal/performance limits, and device tests.
Do not label ordinary texture scaling as AI super-resolution.
