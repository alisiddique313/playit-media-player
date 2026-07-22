import 'dart:convert';

enum MediaKind { video, audio, stream }

class MediaItem {
  const MediaItem({
    required this.id,
    required this.path,
    required this.title,
    required this.kind,
    this.artist,
    this.album,
    this.thumbnailPath,
    this.durationMs = 0,
    this.width,
    this.height,
    this.codec,
    this.bitrate,
    this.fps,
    this.fileSize = 0,
    this.isFavorite = false,
    this.lastPositionMs = 0,
    this.lastPlayedAt,
    this.playCount = 0,
    this.addedAt,
  });

  final String id;
  final String path;
  final String title;
  final MediaKind kind;
  final String? artist;
  final String? album;
  final String? thumbnailPath;
  final int durationMs;
  final int? width;
  final int? height;
  final String? codec;
  final int? bitrate;
  final double? fps;
  final int fileSize;
  final bool isFavorite;
  final int lastPositionMs;
  final DateTime? lastPlayedAt;
  final int playCount;
  final DateTime? addedAt;

  double get progress => durationMs <= 0 ? 0 : (lastPositionMs / durationMs).clamp(0, 1);
  bool get canResume => lastPositionMs > 10000 && progress < .95;

  MediaItem copyWith({
    String? id,
    String? path,
    String? title,
    MediaKind? kind,
    String? artist,
    String? album,
    String? thumbnailPath,
    int? durationMs,
    int? width,
    int? height,
    String? codec,
    int? bitrate,
    double? fps,
    int? fileSize,
    bool? isFavorite,
    int? lastPositionMs,
    DateTime? lastPlayedAt,
    int? playCount,
    DateTime? addedAt,
  }) => MediaItem(
        id: id ?? this.id,
        path: path ?? this.path,
        title: title ?? this.title,
        kind: kind ?? this.kind,
        artist: artist ?? this.artist,
        album: album ?? this.album,
        thumbnailPath: thumbnailPath ?? this.thumbnailPath,
        durationMs: durationMs ?? this.durationMs,
        width: width ?? this.width,
        height: height ?? this.height,
        codec: codec ?? this.codec,
        bitrate: bitrate ?? this.bitrate,
        fps: fps ?? this.fps,
        fileSize: fileSize ?? this.fileSize,
        isFavorite: isFavorite ?? this.isFavorite,
        lastPositionMs: lastPositionMs ?? this.lastPositionMs,
        lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
        playCount: playCount ?? this.playCount,
        addedAt: addedAt ?? this.addedAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'path': path,
        'title': title,
        'kind': kind.name,
        'artist': artist,
        'album': album,
        'thumbnail_path': thumbnailPath,
        'duration_ms': durationMs,
        'width': width,
        'height': height,
        'codec': codec,
        'bitrate': bitrate,
        'fps': fps,
        'file_size': fileSize,
        'is_favorite': isFavorite ? 1 : 0,
        'last_position_ms': lastPositionMs,
        'last_played_at': lastPlayedAt?.toIso8601String(),
        'play_count': playCount,
        'added_at': (addedAt ?? DateTime.now()).toIso8601String(),
      };

  factory MediaItem.fromMap(Map<String, Object?> map) => MediaItem(
        id: map['id']! as String,
        path: map['path']! as String,
        title: map['title']! as String,
        kind: MediaKind.values.byName(map['kind']! as String),
        artist: map['artist'] as String?,
        album: map['album'] as String?,
        thumbnailPath: map['thumbnail_path'] as String?,
        durationMs: (map['duration_ms'] as num?)?.toInt() ?? 0,
        width: (map['width'] as num?)?.toInt(),
        height: (map['height'] as num?)?.toInt(),
        codec: map['codec'] as String?,
        bitrate: (map['bitrate'] as num?)?.toInt(),
        fps: (map['fps'] as num?)?.toDouble(),
        fileSize: (map['file_size'] as num?)?.toInt() ?? 0,
        isFavorite: (map['is_favorite'] as num?)?.toInt() == 1,
        lastPositionMs: (map['last_position_ms'] as num?)?.toInt() ?? 0,
        lastPlayedAt: DateTime.tryParse(map['last_played_at'] as String? ?? ''),
        playCount: (map['play_count'] as num?)?.toInt() ?? 0,
        addedAt: DateTime.tryParse(map['added_at'] as String? ?? ''),
      );

  String toJson() => jsonEncode(toMap());
}
