import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../shared/models/media_item.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/media_card.dart';
import '../../shared/widgets/section_header.dart';

class HomeView extends ConsumerWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final continueWatching = ref.watch(continueWatchingProvider);
    final recent = ref.watch(recentlyPlayedProvider);
    final videos = ref.watch(videosProvider);
    final music = ref.watch(musicProvider);
    final library = ref.watch(libraryProvider).valueOrNull ?? const [];

    if (library.isEmpty) {
      return const Center(
        child: EmptyState(
          icon: Icons.movie_filter_outlined,
          title: 'Your library is empty',
          description: 'Use "Open media" or "Add folder" above to import videos and music.',
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(28),
      children: [
        Text('Welcome back', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text('${library.length} items in your library', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 28),
        if (continueWatching.isNotEmpty) ...[
          const SectionHeader(title: 'Continue watching'),
          const SizedBox(height: 14),
          _Row(items: continueWatching),
          const SizedBox(height: 28),
        ],
        if (recent.isNotEmpty) ...[
          const SectionHeader(title: 'Recently played'),
          const SizedBox(height: 14),
          _Row(items: recent),
          const SizedBox(height: 28),
        ],
        if (videos.isNotEmpty) ...[
          const SectionHeader(title: 'Videos'),
          const SizedBox(height: 14),
          _Row(items: videos.take(12).toList()),
          const SizedBox(height: 28),
        ],
        if (music.isNotEmpty) ...[
          const SectionHeader(title: 'Music'),
          const SizedBox(height: 14),
          _Row(items: music.take(12).toList()),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.items});
  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 210,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (context, index) => SizedBox(width: 240, child: MediaCard(item: items[index])),
      ),
    );
  }
}
