import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_info.dart';
import '../../core/state/providers.dart';

class AppSidebar extends ConsumerWidget {
  const AppSidebar({super.key});

  static const _destinations = <(AppSection, IconData, String)>[
    (AppSection.home, Icons.home_rounded, 'Home'),
    (AppSection.videos, Icons.smart_display_rounded, 'Videos'),
    (AppSection.music, Icons.music_note_rounded, 'Music'),
    (AppSection.playlists, Icons.queue_music_rounded, 'Playlists'),
    (AppSection.favorites, Icons.favorite_rounded, 'Favorites'),
    (AppSection.history, Icons.history_rounded, 'History'),
    (AppSection.converter, Icons.sync_alt_rounded, 'Converter'),
    (AppSection.companion, Icons.phonelink_rounded, 'Connect phone'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final selected = ref.watch(selectedSectionProvider);
    final colors = Theme.of(context).colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: collapsed ? 76 : 224,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(right: BorderSide(color: colors.onSurface.withValues(alpha: .07))),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 72,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: colors.primary, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.play_arrow_rounded, color: colors.onPrimary, size: 27),
                  ),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(child: Text(AppInfo.name, style: Theme.of(context).textTheme.titleLarge)),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final entry in _destinations)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _SidebarItem(
                      icon: entry.$2,
                      label: entry.$3,
                      collapsed: collapsed,
                      selected: selected == entry.$1,
                      onTap: () => ref.read(selectedSectionProvider.notifier).state = entry.$1,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                _SidebarItem(
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  collapsed: collapsed,
                  selected: selected == AppSection.settings,
                  onTap: () => ref.read(selectedSectionProvider.notifier).state = AppSection.settings,
                ),
                const SizedBox(height: 4),
                _SidebarItem(
                  icon: collapsed ? Icons.keyboard_double_arrow_right_rounded : Icons.keyboard_double_arrow_left_rounded,
                  label: 'Collapse',
                  collapsed: collapsed,
                  selected: false,
                  onTap: () => ref.read(sidebarCollapsedProvider.notifier).state = !collapsed,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({required this.icon, required this.label, required this.collapsed, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: collapsed ? label : '',
      child: Material(
        color: selected ? colors.primary.withValues(alpha: .13) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(
                mainAxisAlignment: collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: selected ? colors.primary : colors.onSurfaceVariant),
                  if (!collapsed) ...[
                    const SizedBox(width: 13),
                    Text(label, style: TextStyle(color: selected ? colors.onSurface : colors.onSurfaceVariant, fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
