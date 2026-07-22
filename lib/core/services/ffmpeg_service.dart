import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../constants/formats.dart';
import '../database/app_database.dart';
import '../../shared/models/convert_job.dart';

class MediaProbe {
  const MediaProbe({
    this.durationMs = 0,
    this.width,
    this.height,
    this.codec,
    this.bitrate,
    this.fps,
    this.audioTracks = const [],
    this.subtitleTracks = const [],
  });

  final int durationMs;
  final int? width;
  final int? height;
  final String? codec;
  final int? bitrate;
  final double? fps;
  final List<String> audioTracks;
  final List<String> subtitleTracks;
}

/// Wraps the system `ffmpeg` / `ffprobe` binaries. The user can override the
/// binary directory in Settings; otherwise the executables must be on PATH.
class FfmpegService {
  FfmpegService({String? binaryDir}) : _binaryDir = binaryDir;

  String? _binaryDir;
  set binaryDir(String? value) => _binaryDir = value;

  String get _ffmpeg => _resolve('ffmpeg');
  String get _ffprobe => _resolve('ffprobe');

  String _resolve(String name) {
    if (_binaryDir == null || _binaryDir!.isEmpty) return name;
    return p.join(_binaryDir!, name);
  }

  Future<bool> isAvailable() async {
    try {
      final result = await Process.run(_ffmpeg, ['-version']);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<MediaProbe> probe(String path) async {
    try {
      final result = await Process.run(_ffprobe, [
        '-v', 'quiet',
        '-print_format', 'json',
        '-show_format',
        '-show_streams',
        path,
      ]);
      if (result.exitCode != 0) return const MediaProbe();

      final data = jsonDecode(result.stdout as String) as Map<String, dynamic>;
      final format = data['format'] as Map<String, dynamic>? ?? {};
      final streams = (data['streams'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

      final durationMs = ((double.tryParse('${format['duration']}') ?? 0) * 1000).round();
      final bitrate = int.tryParse('${format['bit_rate']}');

      final video = streams.firstWhere(
        (s) => s['codec_type'] == 'video',
        orElse: () => <String, dynamic>{},
      );
      final audioTracks = streams
          .where((s) => s['codec_type'] == 'audio')
          .map((s) => '${s['codec_name'] ?? 'audio'} ${s['channels'] ?? ''}ch'.trim())
          .toList();
      final subtitleTracks = streams
          .where((s) => s['codec_type'] == 'subtitle')
          .map((s) => (s['tags']?['language'] ?? s['codec_name'] ?? 'sub').toString())
          .toList();

      double? fps;
      final rate = video['r_frame_rate'] as String?;
      if (rate != null && rate.contains('/')) {
        final parts = rate.split('/');
        final num = double.tryParse(parts[0]) ?? 0;
        final den = double.tryParse(parts[1]) ?? 1;
        if (den != 0) fps = double.parse((num / den).toStringAsFixed(2));
      }

      return MediaProbe(
        durationMs: durationMs,
        width: (video['width'] as num?)?.toInt(),
        height: (video['height'] as num?)?.toInt(),
        codec: video['codec_name'] as String?,
        bitrate: bitrate,
        fps: fps,
        audioTracks: audioTracks,
        subtitleTracks: subtitleTracks,
      );
    } catch (_) {
      return const MediaProbe();
    }
  }

  /// Extracts a single frame ~10% into the video as a JPEG thumbnail.
  Future<String?> generateThumbnail(String path, {int atSeconds = 5}) async {
    if (!MediaFormats.isVideo(path)) return null;
    try {
      final cache = await thumbnailCacheDir();
      final output = p.join(cache.path, '${path.hashCode}.jpg');
      if (File(output).existsSync()) return output;

      final result = await Process.run(_ffmpeg, [
        '-ss', '$atSeconds',
        '-i', path,
        '-frames:v', '1',
        '-vf', 'scale=480:-1',
        '-y', output,
      ]);
      return result.exitCode == 0 && File(output).existsSync() ? output : null;
    } catch (_) {
      return null;
    }
  }

  /// Runs a conversion, streaming progress in the 0..1 range.
  Stream<ConvertJob> convert(ConvertJob job) async* {
    final probe = await this.probe(job.inputPath);
    final totalMs = probe.durationMs;

    final args = _buildArgs(job);
    yield job.copyWith(status: ConvertStatus.running, progress: 0);

    late final Process process;
    _running[job.id] = () {};
    try {
      process = await Process.start(_ffmpeg, args);
    } catch (e) {
      yield job.copyWith(status: ConvertStatus.failed, message: 'FFmpeg not found: $e');
      return;
    }
    _running[job.id] = process.kill;

    final controller = StreamController<ConvertJob>();
    final timeRegex = RegExp(r'time=(\d+):(\d+):(\d+)\.(\d+)');

    process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final match = timeRegex.firstMatch(line);
      if (match != null && totalMs > 0) {
        final h = int.parse(match.group(1)!);
        final m = int.parse(match.group(2)!);
        final s = int.parse(match.group(3)!);
        final cs = int.parse(match.group(4)!);
        final doneMs = ((h * 3600 + m * 60 + s) * 1000) + (cs * 10);
        controller.add(job.copyWith(status: ConvertStatus.running, progress: (doneMs / totalMs).clamp(0, .99)));
      }
    });

    unawaited(process.exitCode.then((code) {
      _running.remove(job.id);
      if (code == 0) {
        controller.add(job.copyWith(status: ConvertStatus.completed, progress: 1));
      } else if (code < 0) {
        controller.add(job.copyWith(status: ConvertStatus.cancelled));
      } else {
        controller.add(job.copyWith(status: ConvertStatus.failed, message: 'Exit code $code'));
      }
      controller.close();
    }));

    yield* controller.stream;
  }

  final Map<String, void Function()> _running = {};

  void cancel(String jobId) => _running[jobId]?.call();

  List<String> _buildArgs(ConvertJob job) {
    final base = <String>['-i', job.inputPath, '-y'];
    final isAudioOut = MediaFormats.conversionAudio.contains(job.format);

    if (isAudioOut) {
      base.addAll(['-vn']);
      switch (job.format) {
        case 'mp3':
          base.addAll(['-c:a', 'libmp3lame', '-q:a', '2']);
        case 'aac':
        case 'm4a':
          base.addAll(['-c:a', 'aac', '-b:a', '192k']);
        case 'flac':
          base.addAll(['-c:a', 'flac']);
        case 'ogg':
          base.addAll(['-c:a', 'libvorbis', '-q:a', '5']);
        case 'wav':
          base.addAll(['-c:a', 'pcm_s16le']);
      }
    } else {
      final codec = switch (job.codec) {
        'H.265' => 'libx265',
        'AV1' => 'libaom-av1',
        _ => 'libx264',
      };
      base.addAll(['-c:v', codec, '-crf', '23', '-preset', 'medium', '-c:a', 'aac', '-b:a', '160k']);
    }

    base.add(job.outputPath);
    return base;
  }
}
