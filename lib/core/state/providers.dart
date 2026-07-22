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
enum AppSection { home, videos, music, playlists, favorites, history, converter, settings }

final selectedSectionProvider = StateProvider<AppSection>((ref) => AppSection.home);
final searchQueryProvider = StateProvider<String>((ref) => '');
final sidebarCollapsedProvider = StateProvider<bool>((ref) => false);

final databaseProvider = FutureProvider<AppDatabase>((ref) => AppDatabase.open());

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  final db = ref.watch(databaseProvider).valueOrNull;
  if (db == null) throw StateError('Database not ready');
  return MediaRepository(db);
});

final settingsServiceProvider = Provider((ref) => SettingsService());

final settingsProvider = StateNotifierProvider<SettingsController, AsyncValue<AppSettings>>((ref) {
  return SettingsController(ref.watch(settingsServiceProvider), ref);
});

class SettingsController extends StateNotifier<AsyncValue<AppSettings>> {
  SettingsController(this._service, this._ref) : super(const AsyncValue.loading()) {
    _init();
  }

  final SettingsService _service;
  final Ref _ref;

  Future<void> _init() async {
    final settings = await _service.load();
    state = AsyncValue.data(settings);
    _ref.read(ffmpegServiceProvider).binaryDir = settings.ffmpegDirectory;
  }

  Future<void> update(AppSettings settings) async {
    state = AsyncValue.data(settings);
    _ref.read(ffmpegServiceProvider).binaryDir = settings.ffmpegDirectory;
    await _service.save(settings);
  }
}

final ffmpegServiceProvider = Provider((ref) => FfmpegService());
final libraryScannerProvider = Provider((ref) => LibraryScanner(ref.watch(ffmpegServiceProvider)));

/// Backing store for the whole media library.
final libraryProvider = StateNotifierProvider<LibraryController, AsyncValue<List<MediaItem>>>((ref) {
  return LibraryController(ref);
});

class LibraryController extends StateNotifier<AsyncValue<List<MediaItem>>> {
  LibraryController(this._ref) : super(const AsyncValue.loading()) {
    _load();
  }

  final Ref _ref;
  bool scanning = false;

  MediaRepository get _repo => _ref.read(mediaRepositoryProvider);

  Future<void> _load() async {
    await _ref.read(databaseProvider.future);
    await refresh();
  }

  Future<void> refresh() async {
    try {
      state = AsyncValue.data(await _repo.allMedia());
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<MediaItem> addSingleFile(String path) async {
    final existing = state.valueOrNull?.where((m) => m.path == path).firstOrNull;
    if (existing != null) return existing;
    final item = await _ref.read(libraryScannerProvider).buildItem(path);
    await _repo.upsert(item);
    await refresh();
    return item;
  }

  Future<void> addFolder(String path) async {
    scanning = true;
    try {
      await _repo.addFolder(path);
      final items = await _ref.read(libraryScannerProvider).scanFolder(path);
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

  Future<void> recordProgress(MediaItem item, Duration position, {bool bumpPlayCount = false}) async {
    await _repo.updateProgress(item.id, position, incrementPlayCount: bumpPlayCount);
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
final _library = Provider<List<MediaItem>>((ref) => ref.watch(libraryProvider).valueOrNull ?? const []);

final videosProvider = Provider<List<MediaItem>>(
    (ref) => ref.watch(_library).where((m) => m.kind == MediaKind.video).toList());

final musicProvider = Provider<List<MediaItem>>(
    (ref) => ref.watch(_library).where((m) => m.kind == MediaKind.audio).toList());

final favoritesProvider = Provider<List<MediaItem>>(
    (ref) => ref.watch(_library).where((m) => m.isFavorite).toList());

final continueWatchingProvider = Provider<List<MediaItem>>((ref) {
  final items = ref.watch(_library).where((m) => m.canResume).toList()
    ..sort((a, b) => (b.lastPlayedAt ?? DateTime(0)).compareTo(a.lastPlayedAt ?? DateTime(0)));
  return items.take(12).toList();
});

final recentlyPlayedProvider = Provider<List<MediaItem>>((ref) {
  final items = ref.watch(_library).where((m) => m.lastPlayedAt != null).toList()
    ..sort((a, b) => (b.lastPlayedAt ?? DateTime(0)).compareTo(a.lastPlayedAt ?? DateTime(0)));
  return items.take(12).toList();
});

final historyProvider = Provider<List<MediaItem>>((ref) {
  final items = ref.watch(_library).where((m) => m.lastPlayedAt != null).toList()
    ..sort((a, b) => (b.lastPlayedAt ?? DateTime(0)).compareTo(a.lastPlayedAt ?? DateTime(0)));
  return items;
});

final searchResultsProvider = Provider<List<MediaItem>>((ref) {
  final query = ref.watch(searchQueryProvider).trim().toLowerCase();
  if (query.isEmpty) return const [];
  return ref.watch(_library).where((m) {
    return m.title.toLowerCase().contains(query) ||
        (m.artist?.toLowerCase().contains(query) ?? false) ||
        (m.album?.toLowerCase().contains(query) ?? false);
  }).toList();
});

/// Playlists.
final playlistsProvider = StateNotifierProvider<PlaylistController, List<MediaPlaylist>>((ref) {
  return PlaylistController(ref);
});

class PlaylistController extends StateNotifier<List<MediaPlaylist>> {
  PlaylistController(this._ref) : super(const []) {
    _load();
  }

  final Ref _ref;
  MediaRepository get _repo => _ref.read(mediaRepositoryProvider);

  Future<void> _load() async {
    await _ref.read(databaseProvider.future);
    await refresh();
  }

  Future<void> refresh() async => state = await _repo.playlists();

  Future<void> create(String name) async {
    await _repo.createPlaylist(name);
    await refresh();
  }

  Future<void> rename(String id, String name) async {
    await _repo.renamePlaylist(id, name);
    await refresh();
  }

  Future<void> delete(String id) async {
    await _repo.deletePlaylist(id);
    await refresh();
  }

  Future<void> addItem(String playlistId, String mediaId) async {
    await _repo.addToPlaylist(playlistId, mediaId);
    await refresh();
  }

  Future<void> removeItem(String playlistId, String mediaId) async {
    await _repo.removeFromPlaylist(playlistId, mediaId);
    await refresh();
  }
}
