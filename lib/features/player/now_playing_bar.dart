import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../../shared/models/media_item.dart';
import 'player_controller.dart';
import 'player_screen.dart';

class NowPlayingBar extends ConsumerWidget {
  const NowPlayingBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playbackProvider);
    final controller = ref.read(playbackProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final current = state.current;
    if (current == null) return const SizedBox.shrink();

    final total = state.duration.inMilliseconds == 0 ? current.durationMs : state.duration.inMilliseconds;
    final position = state.position.inMilliseconds.clamp(0, total).toDouble();

    return Container(
      height: 84,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.onSurface.withValues(alpha: .08))),
      ),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5)),
            child: Slider(
              value: position,
              max: total.toDouble().clamp(1, double.infinity),
              onChanged: (value) => controller.seek(Duration(milliseconds: value.round())),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(child: _TrackInfo(item: current)),
                  _Controls(state: state, controller: controller),
                  Expanded(child: _VolumeAndExpand(state: state, controller: controller)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackInfo extends StatelessWidget {
  const _TrackInfo({required this.item});
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: colors.primary.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
          child: Icon(item.kind == MediaKind.audio ? Icons.music_note_rounded : Icons.movie_rounded, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
              Text(item.artist ?? item.kind.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.state, required this.controller});
  final PlaybackState state;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(tooltip: 'Shuffle', onPressed: controller.toggleShuffle, icon: Icon(Icons.shuffle_rounded, color: state.shuffle ? colors.primary : null, size: 20)),
        IconButton(tooltip: 'Previous', onPressed: controller.previous, icon: const Icon(Icons.skip_previous_rounded)),
        Container(
          decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
          child: IconButton(
            tooltip: state.playing ? 'Pause' : 'Play',
            onPressed: controller.toggle,
            color: colors.onPrimary,
            icon: Icon(state.buffering ? Icons.hourglass_top_rounded : (state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded)),
          ),
        ),
        IconButton(tooltip: 'Next', onPressed: controller.next, icon: const Icon(Icons.skip_next_rounded)),
        IconButton(
          tooltip: 'Repeat',
          onPressed: controller.cycleRepeat,
          icon: Icon(
            state.repeat.name == 'single' ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            color: state.repeat.name == 'none' ? null : colors.primary,
            size: 20,
          ),
        ),
      ],
    );
  }
}

class _VolumeAndExpand extends StatelessWidget {
  const _VolumeAndExpand({required this.state, required this.controller});
  final PlaybackState state;
  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text('${formatDuration(state.position)} / ${formatDuration(state.duration)}', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], fontSize: 12)),
        const SizedBox(width: 12),
        IconButton(
          tooltip: state.muted ? 'Unmute' : 'Mute',
          onPressed: controller.toggleMute,
          icon: Icon(state.muted || state.volume == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded, size: 20),
        ),
        SizedBox(
          width: 110,
          child: Slider(value: state.muted ? 0 : state.volume, max: 100, onChanged: controller.setVolume),
        ),
        IconButton(
          tooltip: 'Open player',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlayerScreen())),
          icon: const Icon(Icons.open_in_full_rounded, size: 20),
        ),
        IconButton(
          tooltip: 'Close player and stop playback',
          onPressed: controller.closePlayback,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
      ],
    );
  }
}
