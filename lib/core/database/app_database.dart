import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Thin SQLite wrapper backed by sqflite_common_ffi so the project compiles and
/// runs on desktop without any code generation step.
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;
  Database get raw => _db;

  static AppDatabase? _instance;

  static Future<AppDatabase> open() async {
    if (_instance != null) return _instance!;

    sqfliteFfiInit();
    final factory = databaseFactoryFfi;

    final dir = await getApplicationSupportDirectory();
    final file = p.join(dir.path, 'playit.sqlite');

    final db = await factory.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _createSchema,
      ),
    );

    return _instance = AppDatabase._(db);
  }

  static Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE media_items (
        id TEXT PRIMARY KEY,
        path TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        kind TEXT NOT NULL,
        artist TEXT,
        album TEXT,
        thumbnail_path TEXT,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        width INTEGER,
        height INTEGER,
        codec TEXT,
        bitrate INTEGER,
        fps REAL,
        file_size INTEGER NOT NULL DEFAULT 0,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        last_position_ms INTEGER NOT NULL DEFAULT 0,
        last_played_at TEXT,
        play_count INTEGER NOT NULL DEFAULT 0,
        added_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE playlist_items (
        playlist_id TEXT NOT NULL,
        media_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, media_id),
        FOREIGN KEY (playlist_id) REFERENCES playlists (id) ON DELETE CASCADE,
        FOREIGN KEY (media_id) REFERENCES media_items (id) ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE library_folders (
        path TEXT PRIMARY KEY,
        added_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT
      );
    ''');
  }

  Future<void> close() async {
    await _db.close();
    _instance = null;
  }
}

/// Returns the on-disk directory used to cache generated thumbnails.
Future<Directory> thumbnailCacheDir() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory(p.join(base.path, 'playit_thumbnails'));
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return dir;
}
