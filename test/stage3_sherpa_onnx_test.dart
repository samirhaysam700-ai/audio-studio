import 'dart:typed_data';

import 'package:audio_studio/data/services/model_storage_service.dart';
import 'package:audio_studio/domain/engines/engine_registry.dart';
import 'package:audio_studio/engines/sherpa_onnx/sherpa_onnx_engine_plugin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stage 3 sherpa-onnx Qwen3-ASR Plugin', () {
    test('Registers Qwen3-ASR 0.6B Int8 with all required ONNX & tokenizer files', () {
      final plugin = SherpaOnnxEnginePlugin(
        storageService: ModelStorageService(),
      );
      final registry = EngineRegistry()..register(plugin);

      final model = registry.findModelById(
        SherpaOnnxEnginePlugin.qwen3AsrModelId,
      );
      expect(model, isNotNull);
      expect(model!.isOffline, isTrue);
      expect(model.artifacts.length, 6);
      final paths = model.artifacts.map((a) => a.relativePath).toList();
      expect(paths, contains('conv_frontend.onnx'));
      expect(paths, contains('encoder.int8.onnx'));
      expect(paths, contains('decoder.int8.onnx'));
      expect(paths, contains('tokenizer/vocab.json'));
      expect(paths, contains('tokenizer/merges.txt'));
      expect(paths, contains('tokenizer/tokenizer_config.json'));
    });

    test('Splits long 16kHz PCM audio cleanly at low-energy boundaries', () {
      // 60 seconds of 16kHz audio with silence at 20s and 40s
      const sampleRate = 16000;
      final samples = Float32List(60 * sampleRate);
      for (var i = 0; i < samples.length; i++) {
        final sec = i / sampleRate;
        final isQuiet = (sec >= 19.5 && sec <= 20.5) || (sec >= 39.5 && sec <= 40.5);
        samples[i] = isQuiet ? 0.001 : 0.4;
      }

      final chunks = SherpaOnnxEnginePlugin.splitPcmIntoChunks(
        samples,
        sampleRate: sampleRate,
      );
      expect(chunks.length, greaterThanOrEqualTo(3));
      expect(chunks.first.startSample, 0);
      expect(chunks.last.endSample, samples.length);
      for (var i = 1; i < chunks.length; i++) {
        expect(chunks[i].startSample, chunks[i - 1].endSample);
      }
    });
  });
}
