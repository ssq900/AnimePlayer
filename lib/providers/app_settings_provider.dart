import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  final ThemeMode themeMode;
  final Color seedColor;
  
  // 播放器设置
  final bool hardwareDecode;
  final bool lowMemoryMode;
  final bool autoResume;
  final bool autoPlayNext;
  final double defaultSpeed;
  final int skipTime;
  
  // 弹幕设置
  final bool danmakuBilibili;
  final bool danmakuGamer;
  final bool danmakuDanDan;
  final double danmakuArea;
  final double danmakuFontSize;
  final bool danmakuStroke;
  final bool danmakuFollowSpeed;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.seedColor = Colors.green, // 默认截图中的绿色
    this.hardwareDecode = true,
    this.lowMemoryMode = false,
    this.autoResume = true,
    this.autoPlayNext = true,
    this.defaultSpeed = 1.0,
    this.skipTime = 80,
    this.danmakuBilibili = true,
    this.danmakuGamer = true,
    this.danmakuDanDan = true,
    this.danmakuArea = 0.8,
    this.danmakuFontSize = 16.0,
    this.danmakuStroke = true,
    this.danmakuFollowSpeed = true,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    Color? seedColor,
    bool? hardwareDecode,
    bool? lowMemoryMode,
    bool? autoResume,
    bool? autoPlayNext,
    double? defaultSpeed,
    int? skipTime,
    bool? danmakuBilibili,
    bool? danmakuGamer,
    bool? danmakuDanDan,
    double? danmakuArea,
    double? danmakuFontSize,
    bool? danmakuStroke,
    bool? danmakuFollowSpeed,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      seedColor: seedColor ?? this.seedColor,
      hardwareDecode: hardwareDecode ?? this.hardwareDecode,
      lowMemoryMode: lowMemoryMode ?? this.lowMemoryMode,
      autoResume: autoResume ?? this.autoResume,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      defaultSpeed: defaultSpeed ?? this.defaultSpeed,
      skipTime: skipTime ?? this.skipTime,
      danmakuBilibili: danmakuBilibili ?? this.danmakuBilibili,
      danmakuGamer: danmakuGamer ?? this.danmakuGamer,
      danmakuDanDan: danmakuDanDan ?? this.danmakuDanDan,
      danmakuArea: danmakuArea ?? this.danmakuArea,
      danmakuFontSize: danmakuFontSize ?? this.danmakuFontSize,
      danmakuStroke: danmakuStroke ?? this.danmakuStroke,
      danmakuFollowSpeed: danmakuFollowSpeed ?? this.danmakuFollowSpeed,
    );
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsNotifier, AppSettings>(AppSettingsNotifier.new);

class AppSettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    _loadFromPrefs();
    return const AppSettings();
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = prefs.getString('theme_mode');
    final colorVal = prefs.getInt('seed_color');
    
    state = state.copyWith(
      themeMode: isDark == 'dark' ? ThemeMode.dark : (isDark == 'light' ? ThemeMode.light : ThemeMode.system),
      seedColor: colorVal != null ? Color(colorVal) : state.seedColor,
      autoResume: prefs.getBool('auto_resume') ?? true,
      autoPlayNext: prefs.getBool('auto_play_next') ?? true,
      defaultSpeed: prefs.getDouble('default_speed') ?? 1.0,
      skipTime: prefs.getInt('skip_time') ?? 80,
    );
  }

  Future<void> updateSettings(AppSettings newSettings) async {
    state = newSettings;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', newSettings.themeMode.name);
    await prefs.setInt('seed_color', newSettings.seedColor.value);
    await prefs.setBool('auto_resume', newSettings.autoResume);
    await prefs.setBool('auto_play_next', newSettings.autoPlayNext);
    await prefs.setDouble('default_speed', newSettings.defaultSpeed);
    await prefs.setInt('skip_time', newSettings.skipTime);
  }
}
