import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../core/state/providers.dart';
import '../../shared/models/media_item.dart';

class PlaybackState {
  const PlaybackState({
    this.current,
    this.queue = const [],
    this.queueIndex = -1,
    this.playing = false,
    this.buffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 80,
    this.rate = 1,
    this.muted = false,
    this.shuffle = false,
    this.repeat = PlaylistMode.none,
  });

  final MediaItem? current;
  final List<MediaItem> queue;
  final int queueIndex;
  final bool playing;
  final bool buffering;
  final Duration position;
  final Duration duration;
  final double volume;
  final double rate;
  final bool muted;
  final bool shuffle;
  final PlaylistMode repeat;

  PlaybackState copyWith({
    MediaItem? current,
    bool clearCurrent = false,
    List<MediaItem>? queue,
    int? queueIndex,
    bool? playing,
    bool? buffering,
    Duration? position,
    Duration? duration,
    double? volume,
    double? rate,
    bool? muted,
    bool? shuffle,
    PlaylistMode? repeat,
  }) => PlaybackState(
        current: clearCurrent ? null : (current ?? this.current),
        queue: queue ?? this.queue,
        queueIndex: queueIndex ?? this.queueIndex,
        playing: playing ?? this.playing,
        buffering: buffering ?? this.buffering,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        volume: volume ?? this.volume,
        rate: rate ?? this.rate,
        muted: muted ?? this.muted,
        shuffle: shuffle ?? this.shuffle,
        repeat: repeat ?? this.repeat,
      );
}

final playbackProvider = StateNotifierProvider<PlaybackController, PlaybackState>((ref) {
  return PlaybackController(ref);
});

class PlaybackController extends StateNotifier<PlaybackState> {
  PlaybackController(this._ref)
      : player = Player(
          configuration: const PlayerConfiguration(
            title: 'Playit',
            libass: true,
          ),
        ),
        super(const PlaybackState()) {
    video = VideoController(player);
    _bindStreams();
  }

  final Ref _ref;
  final Player player;
  late final VideoController video;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _progressTimer;

  void _bindStreams() {
    _subscriptions.add(player.stream.playing.listen((value) => state = state.copyWith(playing: value)));
    _subscriptions.add(player.stream.buffering.listen((value) => state = state.copyWith(buffering: value)));
    _subscriptions.add(player.stream.position.listen((value) => state = state.copyWith(position: value)));
    _subscriptions.add(player.stream.duration.listen((value) => state = state.copyWith(duration: value)));
    _subscriptions.add(player.stream.volume.listen((value) => state = state.copyWith(volume: value)));
    _subscriptions.add(player.stream.rate.listen((value) => state = state.copyWith(rate: value)));
    _subscriptions.add(player.stream.playlist.listen((value) {
      if (value.index >= 0 && value.index < state.queue.length) {
        state = state.copyWith(queueIndex: value.index, current: state.queue[value.index]);
      }
    }));
    _subscriptions.add(player.stream.completed.listen((completed) {
      if (completed) _persistProgress(force: true);
    }));

    _progressTimer = Timer.periodic(const Duration(seconds: 10), (_) => _persistProgress());
  }

  Future<void> open(MediaItem item, {List<MediaItem>? queue}) async {
    final list = queue ?? [item];
    var index = list.indexWhere((candidate) => candidate.id == item.id);
    if (index == -1) index = 0;

    state = state.copyWith(
      current: item,
      queue: list,
      queueIndex: index,
      position: Duration.zero,
      duration: Duration(milliseconds: item.durationMs),
    );

    final playlist = Playlist(list.map((m) => Media(m.path)).toList(), index: index);
    await player.open(playlist, play: true);

    final settings = _ref.read(settingsProvider).valueOrNull;
    if ((settings?.resumePlayback ?? true) && item.canResume) {
      await player.seek(Duration(milliseconds: item.lastPositionMs));
    }

    await _ref.read(libraryProvider.notifier).recordProgress(item, state.position, bumpPlayCount: true);
  }

  Future<void> openUrl(String url) async {
    final item = MediaItem(
      id: url,
      path: url,
      title: Uri.tryParse(url)?.host ?? 'Network stream',
      kind: MediaKind.stream,
      addedAt: DateTime.now(),
    );
    state = state.copyWith(current: item, queue: [item], queueIndex: 0);
    await player.open(Media(url), play: true);
  }

  Future<void> toggle() => player.playOrPause();
  Future<void> play() => player.play();
  Future<void> pause() => player.pause();
  Future<void> stop() => player.stop();

  /// Stops playback and removes the mini-player from the app shell.
  Future<void> closePlayback() async {
    await _persistProgress(force: true);
    await player.stop();
    state = state.copyWith(
      clearCurrent: true,
      queue: const [],
      queueIndex: -1,
      playing: false,
      buffering: false,
      position: Duration.zero,
      duration: Duration.zero,
    );
  }
  Future<void> seek(Duration value) => player.seek(value);

  Future<void> skip(Duration delta) async {
    final target = state.position + delta;
    await player.seek(target < Duration.zero ? Duration.zero : target);
  }

  Future<void> next() => player.next();
  Future<void> previous() => player.previous();

  Future<void> setVolume(double value) async {
    state = state.copyWith(muted: value == 0);
    await player.setVolume(value.clamp(0, 100).toDouble());
  }

  Future<void> toggleMute() async {
    if (state.muted) {
      state = state.copyWith(muted: false);
      await player.setVolume(state.volume == 0 ? 80 : state.volume);
    } else {
      state = state.copyWith(muted: true);
      await player.setVolume(0);
    }
  }

  Future<void> setRate(double value) => player.setRate(value);

  Future<void> toggleShuffle() async {
    state = state.copyWith(shuffle: !state.shuffle);
    await player.setShuffle(state.shuffle);
  }

  Future<void> cycleRepeat() async {
    final next = switch (state.repeat) {
      PlaylistMode.none => PlaylistMode.loop,
      PlaylistMode.loop => PlaylistMode.single,
      PlaylistMode.single => PlaylistMode.none,
    };
    state = state.copyWith(repeat: next);
    await player.setPlaylistMode(next);
  }

  Future<void> addSubtitle(String path) async {
    await player.setSubtitleTrack(SubtitleTrack.uri(path, title: 'External subtitle'));
  }

  Future<void> _persistProgress({bool force = false}) async {
    final item = state.current;
    if (item == null || item.kind == MediaKind.stream) return;
    if (!force && !state.playing) return;
    await _ref.read(libraryProvider.notifier).recordProgress(item, state.position);
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    unawaited(_persistProgress(force: true));
    unawaited(player.dispose());
    super.dispose();
  }
}
