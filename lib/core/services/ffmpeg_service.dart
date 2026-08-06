import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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

/// Wraps the FFmpeg and FFprobe builds bundled by `ffmpeg_kit_flutter_new`, so
/// no external FFmpeg installation is required.
///
/// FFmpegKit ships native libraries for Android, iOS, macOS, Windows, and
/// Linux. There is no browser implementation, so every entry point degrades to
/// a no-op on web.
class FfmpegService {
  /// Whether FFmpeg can run on the current platform at all.
  bool get isSupported => !kIsWeb;

  static const String unsupportedMessage =
      'Conversion requires the desktop app; browsers cannot run FFmpeg.';

  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      final session = await FFmpegKit.executeWithArguments(['-version']);
      return ReturnCode.isSuccess(await session.getReturnCode());
    } catch (_) {
      return false;
    }
  }

  Future<MediaProbe> probe(String path) async {
    if (kIsWeb) return const MediaProbe();
    try {
      final session = await FFprobeKit.executeWithArguments([
        '-v', 'quiet',
        '-print_format', 'json',
        '-show_format',
        '-show_streams',
        path,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        return const MediaProbe();
      }

      final output = await session.getOutput();
      if (output == null || output.trim().isEmpty) return const MediaProbe();

      final data = jsonDecode(output) as Map<String, dynamic>;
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
    if (kIsWeb) return null;
    if (!MediaFormats.isVideo(path)) return null;
    try {
      final cache = await thumbnailCacheDir();
      final output = p.join(cache.path, '${path.hashCode}.jpg');
      if (File(output).existsSync()) return output;

      final session = await FFmpegKit.executeWithArguments([
        '-ss', '$atSeconds',
        '-i', path,
        '-frames:v', '1',
        '-vf', 'scale=480:-1',
        '-y', output,
      ]);
      final succeeded = ReturnCode.isSuccess(await session.getReturnCode());
      return succeeded && File(output).existsSync() ? output : null;
    } catch (_) {
      return null;
    }
  }

  /// Runs a conversion, streaming progress in the 0..1 range.
  Stream<ConvertJob> convert(ConvertJob job) {
    if (kIsWeb) {
      return Stream.value(
        job.copyWith(status: ConvertStatus.failed, message: unsupportedMessage),
      );
    }

    final controller = StreamController<ConvertJob>();
    controller.onListen = () => unawaited(_run(job, controller));
    return controller.stream;
  }

  Future<void> _run(ConvertJob job, StreamController<ConvertJob> controller) async {
    final totalMs = (await probe(job.inputPath)).durationMs;

    controller.add(job.copyWith(status: ConvertStatus.running, progress: 0));

    try {
      final session = await FFmpegKit.executeWithArgumentsAsync(
        _buildArgs(job),
        (session) async {
          _sessions.remove(job.id);
          final code = await session.getReturnCode();
          if (ReturnCode.isSuccess(code)) {
            controller.add(job.copyWith(status: ConvertStatus.completed, progress: 1));
          } else if (ReturnCode.isCancel(code)) {
            controller.add(job.copyWith(status: ConvertStatus.cancelled));
          } else {
            controller.add(job.copyWith(
              status: ConvertStatus.failed,
              message: 'FFmpeg exited with ${code?.getValue() ?? 'an unknown error'}',
            ));
          }
          await controller.close();
        },
        null,
        (statistics) {
          if (totalMs <= 0) return;
          controller.add(job.copyWith(
            status: ConvertStatus.running,
            progress: (statistics.getTime() / totalMs).clamp(0, .99),
          ));
        },
      );

      final sessionId = session.getSessionId();
      if (sessionId != null) _sessions[job.id] = sessionId;
    } catch (error) {
      controller.add(job.copyWith(
        status: ConvertStatus.failed,
        message: 'Could not start FFmpeg: $error',
      ));
      await controller.close();
    }
  }

  /// Maps our job ids onto FFmpegKit session ids so a job can be cancelled.
  final Map<String, int> _sessions = {};

  void cancel(String jobId) {
    final sessionId = _sessions.remove(jobId);
    if (sessionId != null) unawaited(FFmpegKit.cancel(sessionId));
  }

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
      // WebM only accepts VP8/VP9/AV1 video with Vorbis/Opus audio. Remap
      // incompatible H.26x choices onto VP9 so the encode does not fail.
      final isWebm = job.format == 'webm';
      final codec = switch (job.codec) {
        'H.265' when !isWebm => 'libx265',
        'VP9' => 'libvpx-vp9',
        'AV1' => 'libaom-av1',
        _ when isWebm => 'libvpx-vp9',
        _ => 'libx264',
      };

      base.addAll(['-c:v', codec, '-crf', '23']);
      if (codec == 'libvpx-vp9') {
        // libvpx treats CRF as a cap unless the bitrate is explicitly zero, and
        // it has no -preset; -deadline/-cpu-used are its speed controls.
        base.addAll(['-b:v', '0', '-deadline', 'good', '-cpu-used', '2']);
      } else if (codec == 'libaom-av1') {
        // libaom has no -preset; -cpu-used 4 is a sane speed/quality tradeoff.
        base.addAll(['-b:v', '0', '-cpu-used', '4']);
      } else {
        base.addAll(['-preset', 'medium']);
      }

      base.addAll(isWebm
          ? ['-c:a', 'libopus', '-b:a', '160k']
          : ['-c:a', 'aac', '-b:a', '160k']);
    }

    base.add(job.outputPath);
    return base;
  }
}
