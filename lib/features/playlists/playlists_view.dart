import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../shared/widgets/empty_state.dart';

class PlaylistsView extends ConsumerWidget {
  const PlaylistsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsProvider);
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
                    Text('Playlists', style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 6),
                    Text('Organize media for every mood', style: TextStyle(color: colors.onSurfaceVariant)),
                  ],
                ),
              ),
              FilledButton.icon(onPressed: () => _create(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('New playlist')),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: playlists.isEmpty
                ? EmptyState(icon: Icons.queue_music_rounded, title: 'No playlists yet', description: 'Create a playlist to collect your favorite media.', actionLabel: 'Create playlist', onAction: () => _create(context, ref))
                : GridView.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 300, mainAxisExtent: 156, crossAxisSpacing: 16, mainAxisSpacing: 16),
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final playlist = playlists[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Container(width: 42, height: 42, decoration: BoxDecoration(color: colors.primary.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)), child: Icon(Icons.queue_music_rounded, color: colors.primary)),
                                const Spacer(),
                                PopupMenuButton<String>(
                                  onSelected: (value) {
                                    if (value == 'rename') _rename(context, ref, playlist.id, playlist.name);
                                    if (value == 'delete') ref.read(playlistsProvider.notifier).delete(playlist.id);
                                  },
                                  itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('Rename')), PopupMenuItem(value: 'delete', child: Text('Delete'))],
                                ),
                              ]),
                              const Spacer(),
                              Text(playlist.name, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 4),
                              Text('${playlist.itemIds.length} items', style: TextStyle(color: colors.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await _nameDialog(context, 'New playlist', 'Road trip');
    if (name != null && name.isNotEmpty) await ref.read(playlistsProvider.notifier).create(name);
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, String id, String current) async {
    final name = await _nameDialog(context, 'Rename playlist', current);
    if (name != null && name.isNotEmpty) await ref.read(playlistsProvider.notifier).rename(id, name);
  }

  Future<String?> _nameDialog(BuildContext context, String title, String initial) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Save'))],
      ),
    );
    controller.dispose();
    return value;
  }
}
