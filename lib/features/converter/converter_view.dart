import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/constants/formats.dart';
import '../../core/services/ffmpeg_service.dart';
import '../../core/state/providers.dart';
import '../../shared/models/convert_job.dart';

class ConverterView extends ConsumerStatefulWidget {
  const ConverterView({super.key});

  @override
  ConsumerState<ConverterView> createState() => _ConverterViewState();
}

class _ConverterViewState extends ConsumerState<ConverterView> {
  final _jobs = <ConvertJob>[];
  final _subscriptions = <String, StreamSubscription<ConvertJob>>{};
  String _format = 'mp4';
  String _codec = 'H.264';
  bool _available = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _checkFfmpeg();
  }

  Future<void> _checkFfmpeg() async {
    final available = await ref.read(ffmpegServiceProvider).isAvailable();
    if (mounted) setState(() { _available = available; _checking = false; });
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions.values) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Converter', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text('Transcode video and audio with FFmpeg', style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 20),
          if (!_checking && !_available)
            Card(
              color: colors.secondary.withValues(alpha: .09),
              child: ListTile(
                leading: Icon(Icons.warning_amber_rounded, color: colors.secondary),
                title: Text(kIsWeb ? 'Conversion needs the desktop app' : 'FFmpeg could not be started'),
                subtitle: Text(kIsWeb
                    ? FfmpegService.unsupportedMessage
                    : 'The bundled FFmpeg libraries failed to load on this device.'),
                trailing: kIsWeb ? null : TextButton(onPressed: _checkFfmpeg, child: const Text('Check again')),
              ),
            ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _format,
                      decoration: const InputDecoration(labelText: 'Output format'),
                      items: [...MediaFormats.conversionVideo, ...MediaFormats.conversionAudio].map((value) => DropdownMenuItem(value: value, child: Text(value.toUpperCase()))).toList(),
                      onChanged: (value) => setState(() => _format = value ?? 'mp4'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _codec,
                      decoration: const InputDecoration(labelText: 'Video codec'),
                      items: MediaFormats.videoCodecs.map((value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
                      onChanged: MediaFormats.conversionAudio.contains(_format) ? null : (value) => setState(() => _codec = value ?? 'H.264'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  FilledButton.icon(onPressed: _available ? _addFiles : null, icon: const Icon(Icons.add_rounded), label: const Text('Add files')),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: _jobs.isEmpty
                ? Center(child: Text('No conversion jobs', style: TextStyle(color: colors.onSurfaceVariant)))
                : ListView.separated(
                    itemCount: _jobs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) => _JobTile(job: _jobs[index], onCancel: () => ref.read(ffmpegServiceProvider).cancel(_jobs[index].id)),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _addFiles() async {
    final result = await FilePicker.pickFiles(allowMultiple: true, type: FileType.custom, allowedExtensions: [...MediaFormats.video, ...MediaFormats.audio]);
    if (result == null) return;
final settings = ref.read(settingsProvider).value;
    for (final file in result.files) {
      final input = file.path;
      if (input == null) continue;
      final outputDir = (settings?.outputDirectory.isNotEmpty ?? false) ? settings!.outputDirectory : p.dirname(input);
      final output = p.join(outputDir, '${p.basenameWithoutExtension(input)}_converted.$_format');
      final job = ConvertJob(id: const Uuid().v4(), inputPath: input, outputPath: output, format: _format, codec: _codec, status: ConvertStatus.queued);
      setState(() => _jobs.add(job));
      final subscription = ref.read(ffmpegServiceProvider).convert(job).listen((updated) {
        if (!mounted) return;
        setState(() {
          final index = _jobs.indexWhere((item) => item.id == updated.id);
          if (index >= 0) _jobs[index] = updated;
        });
      });
      _subscriptions[job.id] = subscription;
    }
  }
}

class _JobTile extends StatelessWidget {
  const _JobTile({required this.job, required this.onCancel});
  final ConvertJob job;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final running = job.status == ConvertStatus.running;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(backgroundColor: colors.primary.withValues(alpha: .14), child: Icon(Icons.sync_alt_rounded, color: colors.primary)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.basename(job.inputPath), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(value: running ? job.progress : (job.status == ConvertStatus.completed ? 1 : 0)),
                  const SizedBox(height: 5),
                  Text(job.message ?? '${job.format.toUpperCase()} • ${job.status.name} • ${(job.progress * 100).round()}%', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                ],
              ),
            ),
            if (running) IconButton(tooltip: 'Cancel', onPressed: onCancel, icon: const Icon(Icons.close_rounded)),
          ],
        ),
      ),
    );
  }
}
