import 'package:flutter/foundation.dart';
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
/// Your FFmpeg installation:
///
/// E:\ffmpeg\bin\ffmpeg.exe
/// E:\ffmpeg\bin\ffprobe.exe
///
/// The FfmpegService automatically adds .exe on Windows.
final ffmpegServiceProvider = Provider<FfmpegService>((ref) {
  return FfmpegService(
    binaryDir: r'E:\ffmpeg\bin',
  );
});

/// Settings provider
final settingsProvider = StateNotifierProvider<
    SettingsController,
    AsyncValue<AppSettings>
>((ref) {
  return SettingsController(
    ref.watch(settingsServiceProvider),
    ref,
  );
});

class SettingsController
    extends StateNotifier<AsyncValue<AppSettings>> {
  SettingsController(
    this._service,
    this._ref,
  ) : super(const AsyncValue.loading()) {
    _init();
  }

  final SettingsService _service;
  final Ref _ref;

  /// Load settings when the app starts.
  Future<void> _init() async {
    try {
      final settings = await _service.load();

      state = AsyncValue.data(settings);

      // Only override the default FFmpeg path
      // if the user has configured a custom path.
      if (settings.ffmpegDirectory.isNotEmpty) {
        _ref
            .read(ffmpegServiceProvider)
            .binaryDir = settings.ffmpegDirectory;
      }
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  /// Update and save settings.
  Future<void> update(AppSettings settings) async {
    state = AsyncValue.data(settings);

    // Only change the FFmpeg directory if it is not empty.
    //
    // Otherwise the default path remains:
    // E:\ffmpeg\bin
    if (settings.ffmpegDirectory.isNotEmpty) {
      _ref
          .read(ffmpegServiceProvider)
          .binaryDir = settings.ffmpegDirectory;
    }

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
    await _ref.read(databaseProvider.future);
    await refresh();
  }

  Future<void> refresh() async {
    try {
      final media = await _repo.allMedia();

      state = AsyncValue.data(media);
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
    await _ref.read(databaseProvider.future);

    await refresh();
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