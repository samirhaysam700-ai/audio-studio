import 'model_spec.dart';

class TranscriptionRequest {
  const TranscriptionRequest({
    required this.sourceFilePath,
    required this.preparedWav16kPath,
    required this.model,
    this.language = 'ar',
    this.enableVad = false,
    this.vadModelPath,
    this.audioDuration = Duration.zero,
    this.threads = 4,
  });

  final String sourceFilePath;
  final String preparedWav16kPath;
  final ModelSpec model;
  final String language;
  final bool enableVad;
  final String? vadModelPath;
  final Duration audioDuration;
  final int threads;
}
