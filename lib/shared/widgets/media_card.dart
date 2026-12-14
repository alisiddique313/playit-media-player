import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/state/providers.dart';
import '../../core/utils/formatters.dart';
import '../../features/player/player_controller.dart';
import '../../features/player/player_screen.dart';
import '../models/media_item.dart';

class MediaCard extends ConsumerWidget {
  const MediaCard({required this.item, this.compact = false, super.key});

  final MediaItem item;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          final controller = ref.read(playbackProvider.notifier);
          await controller.open(item);
          if (!context.mounted) return;
          if (item.kind == MediaKind.video) {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PlayerScreen()),
            );
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Thumbnail(item: item),
                  Positioned.fill(
                    child: ColoredBox(color: colors.surface.withValues(alpha: .05)),
                  ),
                  Center(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: .92,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
                        child: Icon(Icons.play_arrow_rounded, color: colors.onPrimary, size: 27),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: IconButton.filledTonal(
                      tooltip: item.isFavorite ? 'Remove from favorites' : 'Add to favorites',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(item.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 18),
                      onPressed: () => ref.read(libraryProvider.notifier).toggleFavorite(item),
                    ),
                  ),
                  if (item.durationMs > 0)
                    Positioned(
                      right: 9,
                      bottom: 9,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: colors.surface.withValues(alpha: .86), borderRadius: BorderRadius.circular(6)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          child: Text(formatDuration(Duration(milliseconds: item.durationMs)), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  if (item.progress > 0)
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(value: item.progress, minHeight: 3, backgroundColor: colors.onSurface.withValues(alpha: .12)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    item.artist ?? (item.kind == MediaKind.video ? _videoMeta(item) : 'Unknown artist'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _videoMeta(MediaItem item) {
    final resolution = item.height == null ? null : '${item.height}p';
    return [item.codec?.toUpperCase(), resolution].whereType<String>().join(' • ').trim().isEmpty
        ? 'Video'
        : [item.codec?.toUpperCase(), resolution].whereType<String>().join(' • ');
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.item});
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final thumbnail = item.thumbnailPath;
    if (!kIsWeb && thumbnail != null && File(thumbnail).existsSync()) {
      return Image.file(File(thumbnail), fit: BoxFit.cover, errorBuilder: (_, __, ___) => _fallback(context));
    }
    return _fallback(context);
  }

  Widget _fallback(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.onSurface.withValues(alpha: .055),
      child: Center(
        child: Icon(item.kind == MediaKind.audio ? Icons.graphic_eq_rounded : Icons.movie_outlined, size: 42, color: colors.onSurfaceVariant.withValues(alpha: .55)),
      ),
    );
  }
}
