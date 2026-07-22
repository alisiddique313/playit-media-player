enum ConvertStatus { queued, running, completed, failed, cancelled }

class ConvertJob {
  const ConvertJob({
    required this.id,
    required this.inputPath,
    required this.outputPath,
    required this.format,
    required this.status,
    this.codec,
    this.progress = 0,
    this.message,
  });

  final String id;
  final String inputPath;
  final String outputPath;
  final String format;
  final String? codec;
  final ConvertStatus status;
  final double progress;
  final String? message;

  ConvertJob copyWith({
    ConvertStatus? status,
    double? progress,
    String? message,
  }) => ConvertJob(
        id: id,
        inputPath: inputPath,
        outputPath: outputPath,
        format: format,
        codec: codec,
        status: status ?? this.status,
        progress: progress ?? this.progress,
        message: message ?? this.message,
      );
}
