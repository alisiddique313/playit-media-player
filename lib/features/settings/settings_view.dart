import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/settings_service.dart';
import '../../core/state/providers.dart';
import '../../core/theme/app_theme.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(settingsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Could not load settings: $error')),
      data: (settings) => ListView(
        padding: const EdgeInsets.all(28),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text('Tune playback, appearance, and tools', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 24),
          _Section(
            title: 'Appearance',
            icon: Icons.palette_outlined,
            children: [
              DropdownButtonFormField<AppThemeMode>(
                value: settings.themeMode,
                decoration: const InputDecoration(labelText: 'Theme'),
                items: AppThemeMode.values.map((mode) => DropdownMenuItem(value: mode, child: Text(_themeName(mode)))).toList(),
                onChanged: (mode) { if (mode != null) _save(ref, settings.copyWith(themeMode: mode)); },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: Text('Accent color')),
                  for (final color in [AppColors.teal, AppColors.amber, const Color(0xFF5AA9E6)])
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => _save(ref, settings.copyWith(accent: color)),
                        child: Container(width: 32, height: 32, decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: settings.accent.toARGB32() == color.toARGB32() ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3) : null)),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Section(
            title: 'Playback',
            icon: Icons.play_circle_outline_rounded,
            children: [
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Hardware acceleration'), subtitle: const Text('Use GPU decoding when available'), value: settings.hardwareAcceleration, onChanged: (value) => _save(ref, settings.copyWith(hardwareAcceleration: value))),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Resume playback'), subtitle: const Text('Continue from your last position'), value: settings.resumePlayback, onChanged: (value) => _save(ref, settings.copyWith(resumePlayback: value))),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Autoplay next item'), value: settings.autoplayNext, onChanged: (value) => _save(ref, settings.copyWith(autoplayNext: value))),
              const SizedBox(height: 8),
              Text('Subtitle size: ${settings.subtitleFontSize.round()} px'),
              Slider(value: settings.subtitleFontSize, min: 12, max: 32, divisions: 10, onChanged: (value) => _save(ref, settings.copyWith(subtitleFontSize: value))),
            ],
          ),
          const SizedBox(height: 16),
          _Section(
            title: 'Files and tools',
            icon: Icons.folder_open_rounded,
            children: [
              _FolderField(label: 'Conversion output folder', value: settings.outputDirectory, onChanged: (value) => _save(ref, settings.copyWith(outputDirectory: value))),
              const SizedBox(height: 14),
              _FolderField(label: 'Screenshot folder', value: settings.screenshotDirectory, onChanged: (value) => _save(ref, settings.copyWith(screenshotDirectory: value))),
              const SizedBox(height: 6),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.check_circle_outline_rounded),
                title: Text('FFmpeg is bundled with Playit'),
                subtitle: Text('Nothing to install or configure.'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _Section(
            title: 'Keyboard shortcuts',
            icon: Icons.keyboard_rounded,
            children: [
              _Shortcut(keys: 'Space', action: 'Play / pause'),
              _Shortcut(keys: '←  →', action: 'Seek 10 seconds'),
              _Shortcut(keys: '↑  ↓', action: 'Change volume'),
              _Shortcut(keys: 'Ctrl + K', action: 'Focus search'),
              _Shortcut(keys: 'Esc', action: 'Leave full player'),
            ],
          ),
          const SizedBox(height: 24),
          Center(child: Text('Playit 0.1.0 • Flutter desktop', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
        ],
      ),
    );
  }

  static String _themeName(AppThemeMode mode) => switch (mode) { AppThemeMode.dark => 'Dark', AppThemeMode.light => 'Light', AppThemeMode.amoled => 'AMOLED' };
  void _save(WidgetRef ref, AppSettings settings) => ref.read(settingsProvider.notifier).update(settings);
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.icon, required this.children});
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Icon(icon, color: colors.primary, size: 21), const SizedBox(width: 10), Text(title, style: Theme.of(context).textTheme.titleMedium)]),
            const SizedBox(height: 18),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _FolderField extends StatelessWidget {
  const _FolderField({required this.label, required this.value, required this.onChanged});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(child: InputDecorator(decoration: InputDecoration(labelText: label), child: Text(value.isEmpty ? 'System default' : value, maxLines: 1, overflow: TextOverflow.ellipsis))),
      const SizedBox(width: 10),
      OutlinedButton.icon(
        onPressed: () async { final path = await FilePicker.getDirectoryPath(); if (path != null) onChanged(path); },
        icon: const Icon(Icons.folder_open_rounded, size: 18),
        label: const Text('Browse'),
      ),
    ]);
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.keys, required this.action});
  final String keys;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [SizedBox(width: 110, child: Text(keys, style: const TextStyle(fontWeight: FontWeight.w600))), Text(action)]),
    );
  }
}
