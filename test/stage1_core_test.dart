import 'package:audio_studio/core/errors/app_failure.dart';
import 'package:audio_studio/core/utils/formatters.dart';
import 'package:audio_studio/data/services/model_storage_service.dart';
import 'package:audio_studio/domain/engines/engine_registry.dart';
import 'package:audio_studio/domain/entities/transcription_result.dart';
import 'package:audio_studio/domain/entities/transcription_segment.dart';
import 'package:audio_studio/engines/whisper/whisper_engine_plugin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stage 1 Core & Whisper Plugin', () {
    test('EngineRegistry registers WhisperEnginePlugin with base model', () {
      final registry = EngineRegistry()
        ..register(
          WhisperEnginePlugin(storageService: ModelStorageService()),
        );

      expect(registry.engines.length, 1);
      final base = registry.findModelById(WhisperEnginePlugin.baseModelId);
      expect(base, isNotNull);
      expect(base!.isOffline, isTrue);
      expect(base.requiredRamMb, greaterThan(0));
    });

    test('ArabicErrorMapper maps errors into Arabic messages', () {
      final oom = ArabicErrorMapper.map(Exception('Out of memory error'));
      expect(oom.code, FailureCode.insufficientMemory);
      expect(oom.arabicMessage, contains('رام'));

      final net = ArabicErrorMapper.map(Exception('SocketException: failed'));
      expect(net.code, FailureCode.networkUnavailable);
      expect(net.arabicMessage, contains('الإنترنت'));
    });

    test('Formatters format bytes, RAM, and timestamps accurately', () {
      expect(Formatters.formatBytes(147951465), contains('م.ب'));
      expect(Formatters.formatRamMb(1536), contains('ج.ب'));
      expect(
        Formatters.formatSrtTimestamp(
          const Duration(hours: 1, minutes: 2, seconds: 3, milliseconds: 45),
        ),
        '01:02:03,045',
      );
      expect(
        Formatters.formatVttTimestamp(
          const Duration(minutes: 4, seconds: 5, milliseconds: 6),
        ),
        '00:04:05.006',
      );
    });

    test('TranscriptionResult computes word count and RTF', () {
      final res = TranscriptionResult(
        fullText: 'مرحبا بكم في تطبيق أوديو ستوديو',
        segments: const [
          TranscriptionSegment(
            index: 0,
            start: Duration.zero,
            end: Duration(seconds: 4),
            text: 'مرحبا بكم في تطبيق أوديو ستوديو',
          ),
        ],
        engineId: 'whisper_cpp',
        modelId: 'whisper-base',
        modelDisplayName: 'Whisper Base',
        detectedLanguage: 'ar',
        audioDuration: const Duration(seconds: 4),
        processingTime: const Duration(seconds: 2),
        createdAt: DateTime(2026),
      );
      expect(res.wordCount, 6);
      expect(res.realTimeFactor, closeTo(0.5, 0.001));
    });
  });
}
