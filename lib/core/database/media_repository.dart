import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../shared/models/media_item.dart';
import '../../shared/models/playlist.dart';
import 'app_database.dart';

class MediaRepository {
  MediaRepository(this.database);

  final AppDatabase database;
  final _uuid = const Uuid();

  Future<List<MediaItem>> allMedia() async {
    final rows = await database.raw.query('media_items', orderBy: 'added_at DESC');
    return rows.map(MediaItem.fromMap).toList();
  }

  Future<List<MediaItem>> search(String query) async {
    final text = '%${query.trim()}%';
    final rows = await database.raw.query(
      'media_items',
      where: 'title LIKE ? OR artist LIKE ? OR album LIKE ?',
      whereArgs: [text, text, text],
      orderBy: 'last_played_at DESC, title ASC',
    );
    return rows.map(MediaItem.fromMap).toList();
  }

  Future<void> upsert(MediaItem item) async {
    await database.raw.insert(
      'media_items',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertAll(Iterable<MediaItem> items) async {
    await database.raw.transaction((txn) async {
      final batch = txn.batch();
      for (final item in items) {
        batch.insert('media_items', item.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> remove(String id) => database.raw.delete('media_items', where: 'id = ?', whereArgs: [id]);

  Future<void> toggleFavorite(MediaItem item) async {
    await database.raw.update(
      'media_items',
      {'is_favorite': item.isFavorite ? 0 : 1},
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> updateProgress(String id, Duration position, {bool incrementPlayCount = false}) async {
    await database.raw.rawUpdate('''
      UPDATE media_items
      SET last_position_ms = ?, last_played_at = ?,
          play_count = play_count + ?
      WHERE id = ?
    ''', [position.inMilliseconds, DateTime.now().toIso8601String(), incrementPlayCount ? 1 : 0, id]);
  }

  Future<void> clearHistory() => database.raw.rawUpdate('''
    UPDATE media_items
    SET last_position_ms = 0, last_played_at = NULL, play_count = 0
  ''');

  Future<List<String>> folders() async {
    final rows = await database.raw.query('library_folders', orderBy: 'added_at DESC');
    return rows.map((row) => row['path']! as String).toList();
  }

  Future<void> addFolder(String path) => database.raw.insert(
        'library_folders',
        {'path': path, 'added_at': DateTime.now().toIso8601String()},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

  Future<List<MediaPlaylist>> playlists() async {
    final rows = await database.raw.query('playlists', orderBy: 'updated_at DESC');
    final result = <MediaPlaylist>[];
    for (final row in rows) {
      final items = await database.raw.query(
        'playlist_items',
        columns: ['media_id'],
        where: 'playlist_id = ?',
        whereArgs: [row['id']],
        orderBy: 'position ASC',
      );
      result.add(MediaPlaylist(
        id: row['id']! as String,
        name: row['name']! as String,
        description: row['description'] as String?,
        itemIds: items.map((item) => item['media_id']! as String).toList(),
        createdAt: DateTime.tryParse(row['created_at']! as String),
        updatedAt: DateTime.tryParse(row['updated_at']! as String),
      ));
    }
    return result;
  }

  Future<MediaPlaylist> createPlaylist(String name) async {
    final now = DateTime.now();
    final playlist = MediaPlaylist(id: _uuid.v4(), name: name, createdAt: now, updatedAt: now);
    await database.raw.insert('playlists', {
      'id': playlist.id,
      'name': name,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    return playlist;
  }

  Future<void> renamePlaylist(String id, String name) => database.raw.update(
        'playlists',
        {'name': name, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> deletePlaylist(String id) =>
      database.raw.delete('playlists', where: 'id = ?', whereArgs: [id]);

  Future<void> addToPlaylist(String playlistId, String mediaId) async {
    final rows = await database.raw.rawQuery(
  'SELECT COALESCE(MAX(position), -1) + 1 '
  'FROM playlist_items WHERE playlist_id = ?',
  [playlistId],
);

final position = (rows.first.values.first as num?)?.toInt() ?? 0;
    await database.raw.insert(
      'playlist_items',
      {'playlist_id': playlistId, 'media_id': mediaId, 'position': position},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await database.raw.update('playlists', {'updated_at': DateTime.now().toIso8601String()}, where: 'id = ?', whereArgs: [playlistId]);
  }

  Future<void> removeFromPlaylist(String playlistId, String mediaId) => database.raw.delete(
        'playlist_items',
        where: 'playlist_id = ? AND media_id = ?',
        whereArgs: [playlistId, mediaId],
      );
}
