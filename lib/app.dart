import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/services/settings_service.dart';
import 'core/state/providers.dart';
import 'core/theme/app_theme.dart';
import 'features/shell/app_shell.dart';

class PlayitApp extends ConsumerWidget {
  const PlayitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    return MaterialApp(
      title: 'Playit',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(AppThemeMode.light, settings.accent),
      darkTheme: buildAppTheme(settings.themeMode == AppThemeMode.amoled ? AppThemeMode.amoled : AppThemeMode.dark, settings.accent),
      themeMode: settings.themeMode == AppThemeMode.light ? ThemeMode.light : ThemeMode.dark,
      home: const AppShell(),
    );
  }
}
