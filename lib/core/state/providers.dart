import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../database/media_repository.dart';
import '../services/ffmpeg_service.dart';
import '../services/library_scanner.dart';
import '../services/settings_service.dart';
import '../../shared/models/media_item.dart';
import '../../shared/models/playlist.dart';

/// Navigation sections in the sidebar.
enum AppSection {
  home,
  videos,
  music,
  playlists,
  favorites,
  history,
  converter,
  companion,
  settings,
}

final selectedSectionProvider =
    StateProvider<AppSection>((ref) => AppSection.home);

final searchQueryProvider =
    StateProvider<String>((ref) => '');

final sidebarCollapsedProvider =
    StateProvider<bool>((ref) => false);

/// Database
final databaseProvider =
    FutureProvider<AppDatabase>((ref) => AppDatabase.open());

/// Media repository
final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  final db = ref.watch(databaseProvider).valueOrNull;

  if (db == null) {
    throw StateError('Database not ready');
  }

  return MediaRepository(db);
});

/// Settings service
final settingsServiceProvider =
    Provider<SettingsService>((ref) => SettingsService());

/// FFmpeg service
///
/// FFmpeg and FFprobe binaries ship with the app via ffmpeg_kit_flutter_new,
/// so there is nothing to install or configure.
final ffmpegServiceProvider = Provider<FfmpegService>((ref) {
  return FfmpegService();
});

/// Settings provider
final settingsProvider = StateNotifierProvider<
    SettingsController,
    AsyncValue<AppSettings>
>((ref) {
  return SettingsController(
    ref.watch(settingsServiceProvider),
  );
});

class SettingsController
    extends StateNotifier<AsyncValue<AppSettings>> {
  SettingsController(
    this._service,
  ) : super(const AsyncValue.loading()) {
    _init();
  }

  final SettingsService _service;

  /// Load settings when the app starts.
  Future<void> _init() async {
    try {
      state = AsyncValue.data(await _service.load());
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  /// Update and save settings.
  Future<void> update(AppSettings settings) async {
    state = AsyncValue.data(settings);

    await _service.save(settings);
  }
}

/// Library scanner
final libraryScannerProvider = Provider<LibraryScanner>((ref) {
  return LibraryScanner(
    ref.watch(ffmpegServiceProvider),
  );
});

/// Backing store for the whole media library.
final libraryProvider = StateNotifierProvider<
    LibraryController,
    AsyncValue<List<MediaItem>>
>((ref) {
  return LibraryController(ref);
});

class LibraryController
    extends StateNotifier<AsyncValue<List<MediaItem>>> {
  LibraryController(this._ref)
      : super(const AsyncValue.loading()) {
    _load();
  }

  final Ref _ref;

  bool scanning = false;

  MediaRepository get _repo =>
      _ref.read(mediaRepositoryProvider);

  Future<void> _load() async {
    try {
      await _ref.read(databaseProvider.future);
      await refresh();
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  Future<void> refresh() async {
    try {
      final media = await _repo.allMedia();
      final availableMedia = <MediaItem>[];

      for (final item in media) {
        try {
          final fileExists = await File(item.path).exists();

          if (fileExists) {
            availableMedia.add(item);
          } else {
            // Remove only the stale database entry. Never delete the user's file.
            await _repo.remove(item.id);
          }
        } on FileSystemException {
          // If the path cannot be checked (for example, a permission issue),
          // keep the library entry rather than deleting it incorrectly.
          availableMedia.add(item);
        }
      }

      state = AsyncValue.data(availableMedia);
    } catch (error, stackTrace) {
      state = AsyncValue.error(
        error,
        stackTrace,
      );
    }
  }

  Future<MediaItem> addSingleFile(String path) async {
    final existing = state.valueOrNull
        ?.where((media) => media.path == path)
        .firstOrNull;

    if (existing != null) {
      return existing;
    }

    final item = await _ref
        .read(libraryScannerProvider)
        .buildItem(path);

    await _repo.upsert(item);

    await refresh();

    return item;
  }

  Future<void> addFolder(String path) async {
    scanning = true;

    try {
      await _repo.addFolder(path);

      final items = await _ref
          .read(libraryScannerProvider)
          .scanFolder(path);

      await _repo.upsertAll(items);

      await refresh();
    } finally {
      scanning = false;
    }
  }

  Future<void> toggleFavorite(MediaItem item) async {
    await _repo.toggleFavorite(item);

    await refresh();
  }

  Future<void> recordProgress(
    MediaItem item,
    Duration position, {
    bool bumpPlayCount = false,
  }) async {
    await _repo.updateProgress(
      item.id,
      position,
      incrementPlayCount: bumpPlayCount,
    );

    await refresh();
  }

  Future<void> remove(MediaItem item) async {
    await _repo.remove(item.id);

    await refresh();
  }

  Future<void> clearHistory() async {
    await _repo.clearHistory();

    await refresh();
  }
}

/// Derived views over the library.
final _library = Provider<List<MediaItem>>((ref) {
  return ref
          .watch(libraryProvider)
          .valueOrNull ??
      const [];
});

/// Videos
final videosProvider = Provider<List<MediaItem>>((ref) {
  return ref
      .watch(_library)
      .where((media) => media.kind == MediaKind.video)
      .toList();
});

/// Music
final musicProvider = Provider<List<MediaItem>>((ref) {
  return ref
      .watch(_library)
      .where((media) => media.kind == MediaKind.audio)
      .toList();
});

/// Favorites
final favoritesProvider = Provider<List<MediaItem>>((ref) {
  return ref
      .watch(_library)
      .where((media) => media.isFavorite)
      .toList();
});

/// Continue Watching
final continueWatchingProvider =
    Provider<List<MediaItem>>((ref) {
  final items = ref
      .watch(_library)
      .where((media) => media.canResume)
      .toList()
    ..sort(
      (a, b) => (b.lastPlayedAt ?? DateTime(0))
          .compareTo(
            a.lastPlayedAt ?? DateTime(0),
          ),
    );

  return items.take(12).toList();
});

/// Recently Played
final recentlyPlayedProvider =
    Provider<List<MediaItem>>((ref) {
  final items = ref
      .watch(_library)
      .where(
        (media) => media.lastPlayedAt != null,
      )
      .toList()
    ..sort(
      (a, b) => (b.lastPlayedAt ?? DateTime(0))
          .compareTo(
            a.lastPlayedAt ?? DateTime(0),
          ),
    );

  return items.take(12).toList();
});

/// Full History
final historyProvider = Provider<List<MediaItem>>((ref) {
  final items = ref
      .watch(_library)
      .where(
        (media) => media.lastPlayedAt != null,
      )
      .toList()
    ..sort(
      (a, b) => (b.lastPlayedAt ?? DateTime(0))
          .compareTo(
            a.lastPlayedAt ?? DateTime(0),
          ),
    );

  return items;
});

/// Search results
final searchResultsProvider =
    Provider<List<MediaItem>>((ref) {
  final query = ref
      .watch(searchQueryProvider)
      .trim()
      .toLowerCase();

  if (query.isEmpty) {
    return const [];
  }

  return ref.watch(_library).where((media) {
    return media.title
            .toLowerCase()
            .contains(query) ||
        (media.artist
                ?.toLowerCase()
                .contains(query) ??
            false) ||
        (media.album
                ?.toLowerCase()
                .contains(query) ??
            false);
  }).toList();
});

/// Playlists
final playlistsProvider = StateNotifierProvider<
    PlaylistController,
    List<MediaPlaylist>
>((ref) {
  return PlaylistController(ref);
});

class PlaylistController
    extends StateNotifier<List<MediaPlaylist>> {
  PlaylistController(this._ref)
      : super(const []) {
    _load();
  }

  final Ref _ref;

  MediaRepository get _repo =>
      _ref.read(mediaRepositoryProvider);

  Future<void> _load() async {
    try {
      await _ref.read(databaseProvider.future);

      await refresh();
    } catch (_) {
      state = const [];
    }
  }

  Future<void> refresh() async {
    state = await _repo.playlists();
  }

  Future<void> create(String name) async {
    await _repo.createPlaylist(name);

    await refresh();
  }

  Future<void> rename(
    String id,
    String name,
  ) async {
    await _repo.renamePlaylist(id, name);

    await refresh();
  }

  Future<void> delete(String id) async {
    await _repo.deletePlaylist(id);

    await refresh();
  }

  Future<void> addItem(
    String playlistId,
    String mediaId,
  ) async {
    await _repo.addToPlaylist(
      playlistId,
      mediaId,
    );

    await refresh();
  }

  Future<void> removeItem(
    String playlistId,
    String mediaId,
  ) async {
    await _repo.removeFromPlaylist(
      playlistId,
      mediaId,
    );

    await refresh();
  }
}