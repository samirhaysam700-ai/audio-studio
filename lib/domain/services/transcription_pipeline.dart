import 'dart:io';

import '../../core/errors/app_failure.dart';
import '../engines/transcription_engine.dart';
import '../entities/model_spec.dart';
import '../entities/transcription_request.dart';
import '../entities/transcription_result.dart';
import '../entities/transcription_segment.dart';
import 'vad_chunking_service.dart';

/// خط أنابيب التفريغ الموحد: يدعم VAD وتقسيم الملفات الطويلة وإعادة دمج الطوابع الزمنية بدقة.
class TranscriptionPipeline {
  TranscriptionPipeline({VadChunkingService? vadChunkingService})
      : _vadChunkingService = vadChunkingService ?? VadChunkingService();

  final VadChunkingService _vadChunkingService;

  Future<TranscriptionResult> runOnPreparedWav({
    required TranscriptionEngine engine,
    required ModelSpec model,
    required String sourceFilePath,
    required String preparedWav16kPath,
    required Duration audioDuration,
    required String language,
    required bool enableVad,
    String? sileroVadModelPath,
    required int threads,
    EngineProgressCallback? onProgress,
  }) async {
    final totalStopwatch = Stopwatch()..start();

    // sherpa-onnx already chunks internally at <=24s, and ElevenLabs handles
    // long audio natively in a single request (preserving diarization/context).
    final shouldSplitOuter = model.engineKind != EngineKind.sherpaOnnxOffline &&
        model.engineKind != EngineKind.elevenLabsOnline &&
        (enableVad || audioDuration > const Duration(minutes: 4));

    if (!shouldSplitOuter) {
      final request = TranscriptionRequest(
        sourceFilePath: sourceFilePath,
        preparedWav16kPath: preparedWav16kPath,
        model: model,
        language: language,
        enableVad: enableVad && sileroVadModelPath != null,
        vadModelPath: sileroVadModelPath,
        audioDuration: audioDuration,
        threads: threads,
      );
      return engine.transcribe(request, onProgress: onProgress);
    }

    onProgress?.call(0.06, 'جاري تحليل الصوت عبر VAD وتقسيم المقاطع الطويلة...');
    final chunks = await _vadChunkingService.splitWavFileIfNeeded(
      preparedWav16kPath,
      enableVad: enableVad,
      sileroVadModelPath: sileroVadModelPath,
      maxChunkDuration: const Duration(minutes: 4),
    );

    if (chunks.length <= 1) {
      final singlePath =
          chunks.isNotEmpty ? chunks.first.wavPath : preparedWav16kPath;
      final singleOffset =
          chunks.isNotEmpty ? chunks.first.offset : Duration.zero;
      final alreadyTrimmed = singlePath != preparedWav16kPath;
      final request = TranscriptionRequest(
        sourceFilePath: sourceFilePath,
        preparedWav16kPath: singlePath,
        model: model,
        language: language,
        enableVad: !alreadyTrimmed && enableVad && sileroVadModelPath != null,
        vadModelPath: !alreadyTrimmed ? sileroVadModelPath : null,
        audioDuration: audioDuration,
        threads: threads,
      );
      try {
        final raw = await engine.transcribe(request, onProgress: onProgress);
        if (singleOffset == Duration.zero) return raw;
        return raw.copyWith(
          segments: raw.segments
              .map(
                (s) => s.copyWith(
                  start: s.start + singleOffset,
                  end: s.end + singleOffset,
                ),
              )
              .toList(),
        );
      } finally {
        if (singlePath != preparedWav16kPath) {
          await _cleanupChunks(chunks, preparedWav16kPath);
        }
      }
    }

    final mergedSegments = <TranscriptionSegment>[];
    final textParts = <String>[];
    var detectedLang = language;

    try {
      for (var i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        final baseProgress = 0.08 + (i / chunks.length) * 0.90;
        final spanProgress = 0.90 / chunks.length;

        final req = TranscriptionRequest(
          sourceFilePath: sourceFilePath,
          preparedWav16kPath: chunk.wavPath,
          model: model,
          language: language,
          enableVad: false,
          audioDuration: chunk.duration,
          threads: threads,
        );

        final partResult = await engine.transcribe(
          req,
          onProgress: (p, status) {
            onProgress?.call(
              (baseProgress + p * spanProgress).clamp(0.0, 0.99),
              'مقطع ${i + 1} من ${chunks.length} — $status',
            );
          },
        );

        if (partResult.detectedLanguage.isNotEmpty) {
          detectedLang = partResult.detectedLanguage;
        }
        if (partResult.fullText.trim().isNotEmpty) {
          textParts.add(partResult.fullText.trim());
        }

        if (partResult.segments.isNotEmpty) {
          for (final seg in partResult.segments) {
            mergedSegments.add(
              TranscriptionSegment(
                index: mergedSegments.length,
                start: seg.start + chunk.offset,
                end: seg.end + chunk.offset,
                text: seg.text,
              ),
            );
          }
        } else if (partResult.fullText.trim().isNotEmpty) {
          mergedSegments.add(
            TranscriptionSegment(
              index: mergedSegments.length,
              start: chunk.offset,
              end: chunk.offset + chunk.duration,
              text: partResult.fullText.trim(),
            ),
          );
        }
      }

      totalStopwatch.stop();
      onProgress?.call(1.0, 'اكتمل تفريغ جميع المقاطع بنجاح');

      return TranscriptionResult(
        fullText: textParts.join('\n'),
        segments: mergedSegments,
        engineId: engine.id,
        modelId: model.id,
        modelDisplayName: model.displayName,
        detectedLanguage: detectedLang,
        audioDuration: audioDuration,
        processingTime: totalStopwatch.elapsed,
        createdAt: DateTime.now(),
      );
    } catch (e) {
      totalStopwatch.stop();
      throw ArabicErrorMapper.map(e);
    } finally {
      await _cleanupChunks(chunks, preparedWav16kPath);
    }
  }

  Future<void> _cleanupChunks(
    List<PreparedWavChunk> chunks,
    String originalWavPath,
  ) async {
    Directory? parentToClean;
    for (final c in chunks) {
      if (c.wavPath == originalWavPath) continue;
      final f = File(c.wavPath);
      parentToClean ??= f.parent;
      try {
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    if (parentToClean != null) {
      try {
        if (await parentToClean.exists()) {
          await parentToClean.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}
