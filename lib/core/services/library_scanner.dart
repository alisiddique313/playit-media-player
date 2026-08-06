import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:uuid/uuid.dart';

import '../constants/formats.dart';
import '../utils/formatters.dart';
import '../../shared/models/media_item.dart';
import 'ffmpeg_service.dart';

class LibraryScanner {
  LibraryScanner(this.ffmpeg);

  final FfmpegService ffmpeg;
  final _uuid = const Uuid();

  /// Recursively scans [folder] for media files and returns enriched items.
  Future<List<MediaItem>> scanFolder(String folder, {void Function(int found)? onProgress}) async {
    if (kIsWeb) return [];

    final directory = Directory(folder);
    if (!directory.existsSync()) return [];

    final items = <MediaItem>[];
    await for (final entity in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      if (!MediaFormats.isMedia(entity.path)) continue;
      items.add(await buildItem(entity.path));
      onProgress?.call(items.length);
    }
    return items;
  }

  Future<MediaItem> buildItem(String path) async {
    final kind = MediaFormats.isVideo(path) ? MediaKind.video : MediaKind.audio;
    final probe = await ffmpeg.probe(path);
    final thumbnail = kind == MediaKind.video ? await ffmpeg.generateThumbnail(path) : null;

    return MediaItem(
      id: _uuid.v4(),
      path: path,
      title: fileNameWithoutExtension(path),
      kind: kind,
      thumbnailPath: thumbnail,
      durationMs: probe.durationMs,
      width: probe.width,
      height: probe.height,
      codec: probe.codec,
      bitrate: probe.bitrate,
      fps: probe.fps,
      fileSize: _sizeOf(path),
      addedAt: DateTime.now(),
    );
  }

  int _sizeOf(String path) {
    if (kIsWeb) return 0;
    final file = File(path);
    return file.existsSync() ? file.lengthSync() : 0;
  }
}
