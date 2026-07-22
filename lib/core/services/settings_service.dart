import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';

class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.dark,
    this.accent = AppColors.teal,
    this.hardwareAcceleration = true,
    this.resumePlayback = true,
    this.autoplayNext = true,
    this.subtitleFontSize = 18,
    this.ffmpegDirectory = '',
    this.outputDirectory = '',
    this.screenshotDirectory = '',
  });

  final AppThemeMode themeMode;
  final Color accent;
  final bool hardwareAcceleration;
  final bool resumePlayback;
  final bool autoplayNext;
  final double subtitleFontSize;
  final String ffmpegDirectory;
  final String outputDirectory;
  final String screenshotDirectory;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    Color? accent,
    bool? hardwareAcceleration,
    bool? resumePlayback,
    bool? autoplayNext,
    double? subtitleFontSize,
    String? ffmpegDirectory,
    String? outputDirectory,
    String? screenshotDirectory,
  }) => AppSettings(
        themeMode: themeMode ?? this.themeMode,
        accent: accent ?? this.accent,
        hardwareAcceleration: hardwareAcceleration ?? this.hardwareAcceleration,
        resumePlayback: resumePlayback ?? this.resumePlayback,
        autoplayNext: autoplayNext ?? this.autoplayNext,
        subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
        ffmpegDirectory: ffmpegDirectory ?? this.ffmpegDirectory,
        outputDirectory: outputDirectory ?? this.outputDirectory,
        screenshotDirectory: screenshotDirectory ?? this.screenshotDirectory,
      );
}

class SettingsService {
  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeName = prefs.getString('theme_mode') ?? AppThemeMode.dark.name;
    return AppSettings(
      themeMode: AppThemeMode.values.firstWhere(
        (mode) => mode.name == themeName,
        orElse: () => AppThemeMode.dark,
      ),
      accent: Color(prefs.getInt('accent') ?? AppColors.teal.toARGB32()),
      hardwareAcceleration: prefs.getBool('hardware_acceleration') ?? true,
      resumePlayback: prefs.getBool('resume_playback') ?? true,
      autoplayNext: prefs.getBool('autoplay_next') ?? true,
      subtitleFontSize: prefs.getDouble('subtitle_font_size') ?? 18,
      ffmpegDirectory: prefs.getString('ffmpeg_directory') ?? '',
      outputDirectory: prefs.getString('output_directory') ?? '',
      screenshotDirectory: prefs.getString('screenshot_directory') ?? '',
    );
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString('theme_mode', settings.themeMode.name),
      prefs.setInt('accent', settings.accent.toARGB32()),
      prefs.setBool('hardware_acceleration', settings.hardwareAcceleration),
      prefs.setBool('resume_playback', settings.resumePlayback),
      prefs.setBool('autoplay_next', settings.autoplayNext),
      prefs.setDouble('subtitle_font_size', settings.subtitleFontSize),
      prefs.setString('ffmpeg_directory', settings.ffmpegDirectory),
      prefs.setString('output_directory', settings.outputDirectory),
      prefs.setString('screenshot_directory', settings.screenshotDirectory),
    ]);
  }
}
