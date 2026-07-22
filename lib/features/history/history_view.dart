import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/utils/formatters.dart';
import '../../shared/models/media_item.dart';
import '../../shared/widgets/empty_state.dart';
import '../player/player_controller.dart';

class HistoryView extends ConsumerWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('History', style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 6),
                    Text('${history.length} recently played items', style: TextStyle(color: colors.onSurfaceVariant)),
                  ],
                ),
              ),
              if (history.isNotEmpty)
                TextButton.icon(
                  onPressed: () => ref.read(libraryProvider.notifier).clearHistory(),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('Clear history'),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: history.isEmpty
                ? const EmptyState(icon: Icons.history_rounded, title: 'No playback history', description: 'Items you play will appear here.')
                : ListView.separated(
                    itemCount: history.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _HistoryTile(item: history[index]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends ConsumerWidget {
  const _HistoryTile({required this.item});
  final MediaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(12),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: colors.onSurface.withValues(alpha: .07))),
        leading: CircleAvatar(
          backgroundColor: colors.primary.withValues(alpha: .14),
          child: Icon(item.kind == MediaKind.audio ? Icons.music_note_rounded : Icons.movie_rounded, color: colors.primary, size: 20),
        ),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('Played ${compactDate(item.lastPlayedAt)} • ${formatDuration(Duration(milliseconds: item.durationMs))}'),
        trailing: IconButton(
          icon: const Icon(Icons.play_arrow_rounded),
          onPressed: () => ref.read(playbackProvider.notifier).open(item),
        ),
        onTap: () => ref.read(playbackProvider.notifier).open(item),
      ),
    );
  }
}
