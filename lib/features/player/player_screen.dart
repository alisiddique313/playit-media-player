import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/utils/formatters.dart';
import '../../shared/models/media_item.dart';
import 'player_controller.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  bool _controlsVisible = true;
  bool _isFullScreen = false;

  Future<void> _toggleFullScreen() async {
    _isFullScreen = !_isFullScreen;
    await windowManager.setFullScreen(_isFullScreen);
    if (mounted) setState(() {});
  }

  Future<void> _leaveFullScreen() async {
    if (_isFullScreen) {
      _isFullScreen = false;
      await windowManager.setFullScreen(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playbackProvider);
    final controller = ref.read(playbackProvider.notifier);
    final current = state.current;

    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.space): _PlayPauseIntent(),
        SingleActivator(LogicalKeyboardKey.arrowLeft): _SkipIntent(-10),
        SingleActivator(LogicalKeyboardKey.arrowRight): _SkipIntent(10),
        SingleActivator(LogicalKeyboardKey.arrowUp): _VolumeIntent(5),
        SingleActivator(LogicalKeyboardKey.arrowDown): _VolumeIntent(-5),
        SingleActivator(LogicalKeyboardKey.escape): _CloseIntent(),
      },
      child: Actions(
        actions: {
          _PlayPauseIntent: CallbackAction<_PlayPauseIntent>(onInvoke: (_) => controller.toggle()),
          _SkipIntent: CallbackAction<_SkipIntent>(onInvoke: (intent) => controller.skip(Duration(seconds: intent.seconds))),
          _VolumeIntent: CallbackAction<_VolumeIntent>(onInvoke: (intent) => controller.setVolume(state.volume + intent.delta)),
          _CloseIntent: CallbackAction<_CloseIntent>(onInvoke: (_) { _leaveFullScreen(); Navigator.of(context).pop(); return null; }),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: MouseRegion(
              onHover: (_) => setState(() => _controlsVisible = true),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _controlsVisible = !_controlsVisible),
                onDoubleTap: _toggleFullScreen,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (current?.kind == MediaKind.video)
                      Video(controller: controller.video, controls: NoVideoControls)
                    else
                      _AudioBackdrop(item: current),
                    if (state.buffering) const Center(child: CircularProgressIndicator()),
                    AnimatedOpacity(
                      opacity: _controlsVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: IgnorePointer(
                        ignoring: !_controlsVisible,
                        child: _PlayerOverlay(
                          state: state,
                          controller: controller,
                          onBack: () async {
                            await _leaveFullScreen();
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AudioBackdrop extends StatelessWidget {
  const _AudioBackdrop({required this.item});
  final MediaItem? item;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF101513),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(color: const Color(0xFF27C7A6).withValues(alpha: .14), borderRadius: BorderRadius.circular(32)),
              child: const Icon(Icons.graphic_eq_rounded, size: 84, color: Color(0xFF27C7A6)),
            ),
            const SizedBox(height: 28),
            Text(item?.title ?? 'Nothing playing', style: const TextStyle(color: Color(0xFFE9F0ED), fontSize: 24, fontWeight: FontWeight.w700)),
            if (item?.artist != null) ...[const SizedBox(height: 8), Text(item!.artist!, style: const TextStyle(color: Color(0xFF93A19B), fontSize: 16))],
          ],
        ),
      ),
    );
  }
}

class _PlayerOverlay extends StatelessWidget {
  const _PlayerOverlay({
    required this.state,
    required this.controller,
    required this.onBack,
  });
  final PlaybackState state;
  final PlaybackController controller;
  final Future<void> Function() onBack;

  @override
  Widget build(BuildContext context) {
    final max = state.duration.inMilliseconds
        .toDouble()
        .clamp(1.0, double.infinity)
        .toDouble();

    final value = state.position.inMilliseconds
        .toDouble()
        .clamp(0.0, max)
        .toDouble();
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(color: Color(0xB0101513)),
          child: Row(
            children: [
              IconButton(
                onPressed: () => onBack(),
                color: Colors.white,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(state.current?.title ?? 'Player', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          color: const Color(0xC0101513),
          child: Column(
            children: [
              Row(children: [
                Text(formatDuration(state.position), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Expanded(child: Slider(value: value, max: max, onChanged: (v) => controller.seek(Duration(milliseconds: v.round())))),
                Text(formatDuration(state.duration), style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(onPressed: () => controller.skip(const Duration(seconds: -10)), color: Colors.white, icon: const Icon(Icons.replay_10_rounded)),
                  const SizedBox(width: 12),
                  IconButton(onPressed: controller.previous, color: Colors.white, iconSize: 30, icon: const Icon(Icons.skip_previous_rounded)),
                  const SizedBox(width: 12),
                  FilledButton.tonalIcon(onPressed: controller.toggle, icon: Icon(state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded), label: Text(state.playing ? 'Pause' : 'Play')),
                  const SizedBox(width: 12),
                  IconButton(onPressed: controller.next, color: Colors.white, iconSize: 30, icon: const Icon(Icons.skip_next_rounded)),
                  const SizedBox(width: 12),
                  IconButton(onPressed: () => controller.skip(const Duration(seconds: 10)), color: Colors.white, icon: const Icon(Icons.forward_10_rounded)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayPauseIntent extends Intent { const _PlayPauseIntent(); }
class _SkipIntent extends Intent { const _SkipIntent(this.seconds); final int seconds; }
class _VolumeIntent extends Intent { const _VolumeIntent(this.delta); final double delta; }
class _CloseIntent extends Intent { const _CloseIntent(); }
