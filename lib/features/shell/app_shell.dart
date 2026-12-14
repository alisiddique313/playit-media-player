import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/formats.dart';
import '../../core/state/providers.dart';
import '../../shared/widgets/sidebar.dart';
import '../../shared/widgets/window_title_bar.dart';
import '../../shared/widgets/top_bar.dart';
import '../converter/converter_view.dart';
import '../companion/companion_view.dart';
import '../history/history_view.dart';
import '../home/home_view.dart';
import '../library/media_collection_view.dart';
import '../player/now_playing_bar.dart';
import '../player/player_controller.dart';
import '../playlists/playlists_view.dart';
import '../settings/settings_view.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final section = ref.watch(selectedSectionProvider);
    final query = ref.watch(searchQueryProvider);
    final playback = ref.watch(playbackProvider);
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: DropTarget(
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        onDragDone: (details) async {
          setState(() => _dragging = false);
          for (final file in details.files) {
            final path = file.path;
            if (!MediaFormats.isMedia(path)) continue;
            final item = await ref.read(libraryProvider.notifier).addSingleFile(path);
            if (details.files.length == 1) await ref.read(playbackProvider.notifier).open(item);
          }
        },
        child: Stack(
          children: [
            Row(
              children: [
                const AppSidebar(),
                Expanded(
                  child: Column(
                    children: [
                      const WindowTitleBar(),
                      const AppTopBar(),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: KeyedSubtree(
                            key: ValueKey(query.isNotEmpty ? 'search' : section),
                            child: query.isNotEmpty ? _SearchView(query: query) : _section(section),
                          ),
                        ),
                      ),
                      if (playback.current != null) const NowPlayingBar(),
                    ],
                  ),
                ),
              ],
            ),
            if (_dragging)
              Positioned.fill(
                child: ColoredBox(
                  color: colors.scrim.withValues(alpha: .62),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 42, vertical: 30),
                      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: colors.primary, width: 2)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [Icon(Icons.file_download_outlined, color: colors.primary, size: 42), const SizedBox(height: 12), Text('Drop media to add and play', style: Theme.of(context).textTheme.titleLarge)],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(AppSection section) => switch (section) {
        AppSection.home => const HomeView(),
        AppSection.videos => MediaCollectionView(title: 'Videos', subtitle: 'Movies, shows, and clips', items: ref.watch(videosProvider), emptyIcon: Icons.video_library_outlined, emptyTitle: 'No videos found'),
        AppSection.music => MediaCollectionView(title: 'Music', subtitle: 'Albums, artists, and audio', items: ref.watch(musicProvider), emptyIcon: Icons.library_music_outlined, emptyTitle: 'No music found'),
        AppSection.playlists => const PlaylistsView(),
        AppSection.favorites => MediaCollectionView(title: 'Favorites', subtitle: 'The media you love', items: ref.watch(favoritesProvider), emptyIcon: Icons.favorite_border_rounded, emptyTitle: 'No favorites yet'),
        AppSection.history => const HistoryView(),
        AppSection.converter => const ConverterView(),
        AppSection.companion => const CompanionView(),
        AppSection.settings => const SettingsView(),
      };
}

class _SearchView extends ConsumerWidget {
  const _SearchView({required this.query});
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MediaCollectionView(
      title: 'Search results',
      subtitle: 'Matches for “$query”',
      items: ref.watch(searchResultsProvider),
      emptyIcon: Icons.search_off_rounded,
      emptyTitle: 'No matching media',
    );
  }
}
