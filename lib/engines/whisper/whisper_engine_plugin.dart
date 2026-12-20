import 'dart:async';
import 'dart:io';

import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

import '../../core/errors/app_failure.dart';
import '../../data/services/model_storage_service.dart';
import '../../domain/engines/transcription_engine.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcription_request.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/entities/transcription_segment.dart';

/// إضافة محرك Whisper أوفلاين عبر حزمة whisper_cpp_flutter_plus.
/// المرحلة 1 تبدأ بنموذج base متعدد اللغات.
class WhisperEnginePlugin implements TranscriptionEngine {
  WhisperEnginePlugin({required ModelStorageService storageService})
      : _storageService = storageService;

  static const String engineIdentifier = 'whisper_cpp';
  static const String baseModelId = 'whisper-base';

  static const ModelSpec baseMultilingualModel = ModelSpec(
    id: baseModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.whisperOffline,
    displayName: 'Whisper Base (متعدد اللغات)',
    arabicDescription: 'متوازن بين السرعة والدقة للعربية واللغات المتعددة أوفلاين.',
    sizeBytes: 147951465,
    requiredRamMb: 500,
    minDeviceRamMb: 2048,
    isOffline: true,
    qualityScore: 3,
    speedScore: 4,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'ggml-base.bin',
        url:
            'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin',
        sizeBytes: 147951465,
      ),
    ],
  );

  final ModelStorageService _storageService;
  WhisperEngine? _engine;
  String? _loadedModelId;
  WhisperTask? _activeTask;

  @override
  String get id => engineIdentifier;

  @override
  String get displayName => 'Whisper أوفلاين';

  @override
  String get arabicSubtitle => 'محرك whisper.cpp محلي بالكامل بدون إنترنت';

  @override
  EngineKind get kind => EngineKind.whisperOffline;

  @override
  bool get isOffline => true;

  @override
  List<ModelSpec> get supportedModels => const [
        baseMultilingualModel,
      ];

  @override
  Future<bool> isModelReady(ModelSpec model) {
    return _storageService.isModelDownloaded(model);
  }

  Future<void> _ensureLoaded(
    ModelSpec model, {
    EngineProgressCallback? onProgress,
  }) async {
    if (_engine != null && _loadedModelId == model.id) return;

    final ready = await isModelReady(model);
    if (!ready) {
      throw const AppFailure(
        code: FailureCode.modelNotDownloaded,
        arabicMessage: 'النموذج غير محمّل بعد. يرجى تحميله أولاً.',
      );
    }

    await unload();

    onProgress?.call(0.05, 'جاري تحميل النموذج في الذاكرة...');
    final modelPath = await _storageService.primaryFilePath(model);

    try {
      _engine = await WhisperEngine.load(
        modelPath,
        config: const WhisperConfig(
          backend: WhisperBackend.cpu,
          useFlashAttention: true,
        ),
      );
      _loadedModelId = model.id;
    } catch (e) {
      throw AppFailure(
        code: FailureCode.modelLoadFailed,
        arabicMessage:
            'تعذر تحميل نموذج Whisper في الذاكرة. تأكد من توفر رام كافية وسلامة ملف النموذج.',
        technicalDetails: e.toString(),
      );
    }
  }

  @override
  Future<TranscriptionResult> transcribe(
    TranscriptionRequest request, {
    EngineProgressCallback? onProgress,
  }) async {
    final stopwatch = Stopwatch()..start();

    try {
      await _ensureLoaded(request.model, onProgress: onProgress);

      onProgress?.call(0.12, 'جاري قراءة بيانات الصوت (16kHz)...');
      final pcm = await WhisperAudio.readWav(File(request.preparedWav16kPath));

      final options = TranscribeOptions(
        language: request.language,
        threads: request.threads,
        tokenTimestamps: true,
        noTimestamps: false,
        suppressBlank: true,
        enableVad: request.enableVad && request.vadModelPath != null,
        vadModelPath: request.vadModelPath,
      );

      onProgress?.call(0.15, 'جاري تفريغ الصوت عبر Whisper...');
      final task = _engine!.transcribe(pcm, options: options);
      _activeTask = task;

      final sub = task.progress.listen((percent) {
        final mapped = 0.15 + (percent.clamp(0, 100) / 100.0) * 0.85;
        onProgress?.call(mapped, 'جاري التفريغ... $percent%');
      });

      WhisperResult raw;
      try {
        raw = await task.result;
      } finally {
        await sub.cancel();
        _activeTask = null;
      }

      stopwatch.stop();
      onProgress?.call(1.0, 'اكتمل التفريغ بنجاح');

      final segments = <TranscriptionSegment>[];
      for (var i = 0; i < raw.segments.length; i++) {
        final seg = raw.segments[i];
        final cleanText = seg.text.trim();
        if (cleanText.isEmpty) continue;
        segments.add(
          TranscriptionSegment(
            index: segments.length,
            start: seg.start,
            end: seg.end,
            text: cleanText,
          ),
        );
      }

      final fullText = raw.text.trim().isNotEmpty
          ? raw.text.trim()
          : segments.map((s) => s.text).join(' ').trim();

      return TranscriptionResult(
        fullText: fullText,
        segments: segments,
        engineId: id,
        modelId: request.model.id,
        modelDisplayName: request.model.displayName,
        detectedLanguage: raw.language.isNotEmpty ? raw.language : request.language,
        audioDuration: request.audioDuration,
        processingTime: stopwatch.elapsed,
        createdAt: DateTime.now(),
      );
    } catch (e) {
      stopwatch.stop();
      throw ArabicErrorMapper.map(e);
    }
  }

  @override
  Future<void> cancel() async {
    _activeTask?.cancel();
  }

  @override
  Future<void> unload() async {
    if (_engine != null) {
      try {
        _engine!.dispose();
      } catch (_) {
        // ignore if already disposed
      }
      _engine = null;
      _loadedModelId = null;
    }
  }

  @override
  Future<void> dispose() async {
    await cancel();
    await unload();
  }
}
