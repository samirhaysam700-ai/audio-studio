import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;
import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart'
    show WhisperAudio;

import '../../core/errors/app_failure.dart';
import '../../data/services/model_storage_service.dart';
import '../../domain/engines/transcription_engine.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcription_request.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/entities/transcription_segment.dart';

class AudioPcmChunk {
  const AudioPcmChunk({
    required this.startSample,
    required this.endSample,
  });

  final int startSample;
  final int endSample;

  Duration startDuration(int sampleRate) =>
      Duration(milliseconds: ((startSample / sampleRate) * 1000).round());

  Duration endDuration(int sampleRate) =>
      Duration(milliseconds: ((endSample / sampleRate) * 1000).round());
}

/// إضافة محرك sherpa-onnx أوفلاين بنموذج Qwen3-ASR 0.6B (Int8) المدعوم رسمياً في حزمة sherpa_onnx 2.x.
class SherpaOnnxEnginePlugin implements TranscriptionEngine {
  SherpaOnnxEnginePlugin({required ModelStorageService storageService})
      : _storageService = storageService;

  static const String engineIdentifier = 'sherpa_onnx';
  static const String qwen3AsrModelId = 'sherpa-qwen3-asr-0.6b-int8';

  static const String _qwen3RepoBase =
      'https://huggingface.co/csukuangfj2/sherpa-onnx-qwen3-asr-0.6B-int8-2026-03-25/resolve/main';

  static const ModelSpec qwen3AsrModel = ModelSpec(
    id: qwen3AsrModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.sherpaOnnxOffline,
    displayName: 'Qwen3-ASR 0.6B (ONNX Int8)',
    arabicDescription:
        'نموذج Qwen3-ASR متعدد اللغات يدعم العربية عبر sherpa-onnx أوفلاين بدقة حديثة.',
    sizeBytes: 987015347,
    requiredRamMb: 2000,
    minDeviceRamMb: 6144,
    isOffline: true,
    isQuantized: true,
    qualityScore: 5,
    speedScore: 3,
    artifacts: [
      ModelFileArtifact(
        relativePath: 'conv_frontend.onnx',
        url: '$_qwen3RepoBase/conv_frontend.onnx',
        sizeBytes: 44148281,
      ),
      ModelFileArtifact(
        relativePath: 'encoder.int8.onnx',
        url: '$_qwen3RepoBase/encoder.int8.onnx',
        sizeBytes: 182491662,
      ),
      ModelFileArtifact(
        relativePath: 'decoder.int8.onnx',
        url: '$_qwen3RepoBase/decoder.int8.onnx',
        sizeBytes: 755914231,
      ),
      ModelFileArtifact(
        relativePath: 'tokenizer/vocab.json',
        url: '$_qwen3RepoBase/tokenizer/vocab.json',
        sizeBytes: 2776833,
      ),
      ModelFileArtifact(
        relativePath: 'tokenizer/merges.txt',
        url: '$_qwen3RepoBase/tokenizer/merges.txt',
        sizeBytes: 1671853,
      ),
      ModelFileArtifact(
        relativePath: 'tokenizer/tokenizer_config.json',
        url: '$_qwen3RepoBase/tokenizer/tokenizer_config.json',
        sizeBytes: 12487,
      ),
    ],
  );

  final ModelStorageService _storageService;
  bool _bindingsInitialized = false;
  sherpa_onnx.OfflineRecognizer? _recognizer;
  String? _loadedModelId;
  bool _cancelRequested = false;

  @override
  String get id => engineIdentifier;

  @override
  String get displayName => 'sherpa-onnx أوفلاين';

  @override
  String get arabicSubtitle => 'محرك ONNX Runtime محلي بنموذج Qwen3-ASR العربي';

  @override
  EngineKind get kind => EngineKind.sherpaOnnxOffline;

  @override
  bool get isOffline => true;

  @override
  List<ModelSpec> get supportedModels => const [
        qwen3AsrModel,
      ];

  @override
  Future<bool> isModelReady(ModelSpec model) {
    return _storageService.isModelDownloaded(model);
  }

  /// يقسم الصوت الطويل إلى مقاطع لا تتجاوز ~24 ثانية عند أقل نقطة صمت ممكنة.
  static List<AudioPcmChunk> splitPcmIntoChunks(
    Float32List samples, {
    int sampleRate = 16000,
    int maxChunkSeconds = 24,
    int minChunkSeconds = 16,
  }) {
    if (samples.isEmpty) return const [];
    final maxSamples = maxChunkSeconds * sampleRate;
    final minSamples = minChunkSeconds * sampleRate;
    if (samples.length <= maxSamples) {
      return [AudioPcmChunk(startSample: 0, endSample: samples.length)];
    }

    final chunks = <AudioPcmChunk>[];
    var cursor = 0;
    final windowSize = (sampleRate * 0.25).round(); // 250ms RMS window

    while (cursor < samples.length) {
      final remaining = samples.length - cursor;
      if (remaining <= maxSamples) {
        chunks.add(AudioPcmChunk(startSample: cursor, endSample: samples.length));
        break;
      }

      final searchStart = cursor + minSamples;
      final searchEnd = math.min(cursor + maxSamples, samples.length - windowSize);
      var bestSplit = cursor + maxSamples;
      var lowestEnergy = double.infinity;

      for (var pos = searchStart; pos < searchEnd; pos += windowSize) {
        var energy = 0.0;
        for (var i = pos; i < pos + windowSize; i++) {
          final v = samples[i];
          energy += v * v;
        }
        if (energy < lowestEnergy) {
          lowestEnergy = energy;
          bestSplit = pos + (windowSize ~/ 2);
        }
      }

      chunks.add(AudioPcmChunk(startSample: cursor, endSample: bestSplit));
      cursor = bestSplit;
    }

    return chunks;
  }

  Future<void> _ensureLoaded(
    ModelSpec model, {
    required int threads,
    EngineProgressCallback? onProgress,
  }) async {
    if (_recognizer != null && _loadedModelId == model.id) return;

    final ready = await isModelReady(model);
    if (!ready) {
      throw const AppFailure(
        code: FailureCode.modelNotDownloaded,
        arabicMessage: 'نموذج sherpa-onnx غير محمّل بعد. يرجى تحميله من مدير النماذج.',
      );
    }

    await unload();

    if (!_bindingsInitialized) {
      sherpa_onnx.initBindings();
      _bindingsInitialized = true;
    }

    onProgress?.call(0.05, 'جاري تحميل نموذج Qwen3-ASR (ONNX) في الذاكرة...');
    final dir = await _storageService.modelDirectory(model);

    final config = sherpa_onnx.OfflineRecognizerConfig(
      model: sherpa_onnx.OfflineModelConfig(
        qwen3Asr: sherpa_onnx.OfflineQwen3AsrModelConfig(
          convFrontend: p.join(dir.path, 'conv_frontend.onnx'),
          encoder: p.join(dir.path, 'encoder.int8.onnx'),
          decoder: p.join(dir.path, 'decoder.int8.onnx'),
          tokenizer: p.join(dir.path, 'tokenizer'),
          maxTotalLen: 512,
          maxNewTokens: 256,
        ),
        tokens: '',
        numThreads: threads.clamp(1, 4),
        debug: false,
        provider: 'cpu',
      ),
    );

    try {
      _recognizer = await sherpa_onnx.OfflineRecognizer.createAsync(config);
      _loadedModelId = model.id;
    } catch (e) {
      throw AppFailure(
        code: FailureCode.modelLoadFailed,
        arabicMessage:
            'تعذر تحميل نموذج Qwen3-ASR عبر sherpa-onnx. تأكد من توفر رام كافية واكتمال ملفات النموذج.',
        technicalDetails: e.toString(),
      );
    }
  }

  @override
  Future<TranscriptionResult> transcribe(
    TranscriptionRequest request, {
    EngineProgressCallback? onProgress,
  }) async {
    _cancelRequested = false;
    final stopwatch = Stopwatch()..start();

    try {
      await _ensureLoaded(
        request.model,
        threads: request.threads,
        onProgress: onProgress,
      );

      onProgress?.call(0.12, 'جاري قراءة الصوت (16kHz Mono)...');
      final pcm = await WhisperAudio.readWav(File(request.preparedWav16kPath));
      if (pcm.isEmpty) {
        throw const AppFailure(
          code: FailureCode.invalidAudioFormat,
          arabicMessage: 'ملف الصوت فارغ أو غير صالح.',
        );
      }

      final chunks = splitPcmIntoChunks(pcm);
      final segments = <TranscriptionSegment>[];
      final recognizerAddress = _recognizer!.ptr.address;
      final config = _recognizer!.config;

      for (var i = 0; i < chunks.length; i++) {
        if (_cancelRequested) {
          throw const AppFailure(
            code: FailureCode.transcriptionCancelled,
            arabicMessage: 'تم إلغاء التفريغ.',
          );
        }

        final chunk = chunks[i];
        final slice = Float32List.sublistView(
          pcm,
          chunk.startSample,
          chunk.endSample,
        );

        final progressBase = 0.15 + (i / chunks.length) * 0.82;
        onProgress?.call(
          progressBase,
          'جاري التفريغ عبر Qwen3-ASR (مقطع ${i + 1} من ${chunks.length})...',
        );

        final chunkCopy = Float32List.fromList(slice);
        final decodedText = await Isolate.run(() {
          sherpa_onnx.initBindings();
          final rec = sherpa_onnx.OfflineRecognizer.fromPtr(
            ptr: Pointer.fromAddress(recognizerAddress),
            config: config,
          );
          final stream = rec.createStream();
          try {
            stream.acceptWaveform(samples: chunkCopy, sampleRate: 16000);
            rec.decode(stream);
            return rec.getResult(stream).text.trim();
          } finally {
            stream.free();
          }
        });

        if (decodedText.isNotEmpty) {
          segments.add(
            TranscriptionSegment(
              index: segments.length,
              start: chunk.startDuration(16000),
              end: chunk.endDuration(16000),
              text: decodedText,
            ),
          );
        }
      }

      stopwatch.stop();
      onProgress?.call(1.0, 'اكتمل التفريغ بنجاح');

      final fullText = segments.map((s) => s.text).join('\n').trim();
      return TranscriptionResult(
        fullText: fullText,
        segments: segments,
        engineId: id,
        modelId: request.model.id,
        modelDisplayName: request.model.displayName,
        detectedLanguage: request.language,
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
    _cancelRequested = true;
  }

  @override
  Future<void> unload() async {
    if (_recognizer != null) {
      try {
        _recognizer!.free();
      } catch (_) {
        // ignore native free errors
      }
      _recognizer = null;
      _loadedModelId = null;
    }
  }

  @override
  Future<void> dispose() async {
    await cancel();
    await unload();
  }
}
