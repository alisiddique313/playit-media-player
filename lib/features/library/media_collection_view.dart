import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../shared/models/media_item.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/media_card.dart';

class MediaCollectionView extends ConsumerWidget {
  const MediaCollectionView({
    required this.title,
    required this.subtitle,
    required this.items,
    required this.emptyIcon,
    required this.emptyTitle,
    super.key,
  });

  final String title;
  final String subtitle;
  final List<MediaItem> items;
  final IconData emptyIcon;
  final String emptyTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(searchQueryProvider).trim().toLowerCase();
    final visible = query.isEmpty
        ? items
        : items.where((item) => item.title.toLowerCase().contains(query) || (item.artist?.toLowerCase().contains(query) ?? false)).toList();

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 24),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(icon: emptyIcon, title: emptyTitle, description: query.isEmpty ? 'Open a file or add a folder to get started.' : 'Try a different search term.')
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final count = (constraints.maxWidth / 230).floor().clamp(2, 6);
                      return GridView.builder(
                        itemCount: visible.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: count, childAspectRatio: 1.2, crossAxisSpacing: 16, mainAxisSpacing: 16),
                        itemBuilder: (context, index) => MediaCard(item: visible[index]),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
