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
/// يحتوي على النماذج متعددة اللغات فقط (تدعم العربية) بالإضافة لنموذج Silero VAD.
class WhisperEnginePlugin implements TranscriptionEngine {
  WhisperEnginePlugin({required ModelStorageService storageService})
      : _storageService = storageService;

  static const String engineIdentifier = 'whisper_cpp';
  static const String tinyModelId = 'whisper-tiny';
  static const String baseModelId = 'whisper-base';
  static const String smallModelId = 'whisper-small';
  static const String mediumModelId = 'whisper-medium';
  static const String largeV3TurboQ5ModelId = 'whisper-large-v3-turbo-q5_0';
  static const String sileroVadModelId = 'silero-vad-v6';

  static const ModelSpec tinyModel = ModelSpec(
    id: tinyModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.whisperOffline,
    displayName: 'Whisper Tiny (متعدد اللغات)',
    arabicDescription: 'الأسرع والأخف للأجهزة الضعيفة والملاحظات السريعة.',
    sizeBytes: 77691713,
    requiredRamMb: 390,
    minDeviceRamMb: 2048,
    isOffline: true,
    qualityScore: 2,
    speedScore: 5,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'ggml-tiny.bin',
        url:
            'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-tiny.bin',
        sizeBytes: 77691713,
      ),
    ],
  );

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
            'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-base.bin',
        sizeBytes: 147951465,
      ),
    ],
  );

  static const ModelSpec smallModel = ModelSpec(
    id: smallModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.whisperOffline,
    displayName: 'Whisper Small (متعدد اللغات)',
    arabicDescription: 'دقة عربية ممتازة للهجات والفصحى مع استهلاك رام متوسط.',
    sizeBytes: 487601967,
    requiredRamMb: 1000,
    minDeviceRamMb: 4096,
    isOffline: true,
    qualityScore: 4,
    speedScore: 3,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'ggml-small.bin',
        url:
            'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-small.bin',
        sizeBytes: 487601967,
      ),
    ],
  );

  static const ModelSpec mediumModel = ModelSpec(
    id: mediumModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.whisperOffline,
    displayName: 'Whisper Medium (متعدد اللغات)',
    arabicDescription: 'دقة عالية جداً للتسجيلات الطويلة والمعقدة (يحتاج رام كبيرة).',
    sizeBytes: 1533763059,
    requiredRamMb: 2600,
    minDeviceRamMb: 6144,
    isOffline: true,
    qualityScore: 5,
    speedScore: 2,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'ggml-medium.bin',
        url:
            'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-medium.bin',
        sizeBytes: 1533763059,
      ),
    ],
  );

  static const ModelSpec largeV3TurboQuantizedModel = ModelSpec(
    id: largeV3TurboQ5ModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.whisperOffline,
    displayName: 'Whisper Large-v3-Turbo (مُكمّم Q5)',
    arabicDescription:
        'أقوى نموذج Whisper للعربية، مضغوط Q5_0 بحجم 547 م.ب وسرعة عالية.',
    sizeBytes: 574041195,
    requiredRamMb: 1500,
    minDeviceRamMb: 6144,
    isOffline: true,
    isQuantized: true,
    qualityScore: 5,
    speedScore: 4,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'ggml-large-v3-turbo-q5_0.bin',
        url:
            'https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-large-v3-turbo-q5_0.bin',
        sizeBytes: 574041195,
      ),
    ],
  );

  static const ModelSpec sileroVadModel = ModelSpec(
    id: sileroVadModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.whisperOffline,
    displayName: 'Silero VAD v6.2 (كاشف الصوت)',
    arabicDescription: 'نموذج صغير جداً لاكتشاف الكلام وتقسيم الصمت في الملفات الطويلة.',
    sizeBytes: 885098,
    requiredRamMb: 30,
    minDeviceRamMb: 1024,
    isOffline: true,
    isAuxVad: true,
    qualityScore: 5,
    speedScore: 5,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'ggml-silero-v6.2.0.bin',
        url:
            'https://huggingface.co/ggml-org/whisper-vad/resolve/9ffd54a1e1ee413ddf265af9913beaf518d1639b/ggml-silero-v6.2.0.bin',
        sizeBytes: 885098,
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
        tinyModel,
        baseMultilingualModel,
        smallModel,
        mediumModel,
        largeV3TurboQuantizedModel,
        sileroVadModel,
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

    final integrity = await _storageService.verifyModelIntegrity(model);
    if (integrity == ModelIntegrityStatus.missing) {
      throw const AppFailure(
        code: FailureCode.modelNotDownloaded,
        arabicMessage: 'النموذج غير محمّل بعد. يرجى تحميله من مدير النماذج أولاً.',
      );
    }
    if (integrity == ModelIntegrityStatus.incomplete ||
        integrity == ModelIntegrityStatus.corrupted) {
      throw AppFailure(
        code: FailureCode.modelLoadFailed,
        arabicMessage:
            'ملف النموذج (${model.displayName}) غير مكتمل أو تالف. افتح مدير النماذج واضغط "إعادة التحميل" لإصلاحه.',
        technicalDetails: 'Integrity check failed: $integrity',
      );
    }

    await unload();

    onProgress?.call(0.05, 'جاري تحميل النموذج في الذاكرة...');
    final modelPath = await _storageService.primaryFilePath(model);

    try {
      // Disable flash attention on CPU: avoids crashes and corrupted outputs
      // with quantized Q5_0 / larger Whisper models on Android ARM CPUs.
      _engine = await WhisperEngine.load(
        modelPath,
        config: const WhisperConfig(
          backend: WhisperBackend.cpu,
          useFlashAttention: false,
        ),
      );
      _loadedModelId = model.id;
    } catch (e) {
      throw AppFailure(
        code: FailureCode.modelLoadFailed,
        arabicMessage:
            'تعذر تحميل نموذج Whisper في الذاكرة. تأكد من توفر رام كافية، أو اضغط "إعادة التحميل" في مدير النماذج إذا كان الملف تالفاً.',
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
      if (pcm.isEmpty) {
        throw const AppFailure(
          code: FailureCode.invalidAudioFormat,
          arabicMessage: 'ملف الصوت فارغ أو غير صالح للتفريغ.',
        );
      }

      final hasVadFile = request.enableVad &&
          request.vadModelPath != null &&
          File(request.vadModelPath!).existsSync();

      final options = TranscribeOptions(
        strategy: WhisperSamplingStrategy.greedy,
        greedyBestOf: 2,
        language: request.language.isEmpty ? 'auto' : request.language,
        threads: request.threads.clamp(1, 4),
        maxTextContext: 2048,
        tokenTimestamps: false,
        noTimestamps: false,
        noContext: true,
        suppressBlank: true,
        suppressNonSpeechTokens: true,
        temperature: 0.0,
        temperatureIncrement: 0.2,
        entropyThreshold: 2.4,
        logProbabilityThreshold: -1.0,
        noSpeechThreshold: 0.55,
        enableVad: hasVadFile,
        vadModelPath: hasVadFile ? request.vadModelPath : null,
        vadThreshold: 0.45,
        vadMinSpeechMs: 250,
        vadMinSilenceMs: 450,
        vadSpeechPadMs: 200,
        vadSamplesOverlap: 0.15,
      );

      onProgress?.call(0.15, 'جاري تفريغ الصوت عبر ${request.model.displayName}...');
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
