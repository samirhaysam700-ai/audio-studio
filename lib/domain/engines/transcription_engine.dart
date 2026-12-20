import '../entities/model_spec.dart';
import '../entities/transcription_request.dart';
import '../entities/transcription_result.dart';

typedef EngineProgressCallback = void Function(double progress, String status);

/// الواجهة الموحدة لجميع محركات التفريغ الصوتي في Audio Studio.
/// كل محرك يُبنى كإضافة مستقلة (Plugin) تنفذ هذه الواجهة.
abstract class TranscriptionEngine {
  String get id;
  String get displayName;
  String get arabicSubtitle;
  EngineKind get kind;
  bool get isOffline;

  List<ModelSpec> get supportedModels;

  Future<bool> isModelReady(ModelSpec model);

  Future<TranscriptionResult> transcribe(
    TranscriptionRequest request, {
    EngineProgressCallback? onProgress,
  });

  Future<void> cancel();

  Future<void> unload();

  Future<void> dispose();
}
