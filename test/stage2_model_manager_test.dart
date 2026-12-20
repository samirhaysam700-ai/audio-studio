import 'package:audio_studio/data/services/model_storage_service.dart';
import 'package:audio_studio/domain/entities/device_memory_info.dart';
import 'package:audio_studio/domain/services/model_recommender.dart';
import 'package:audio_studio/engines/whisper/whisper_engine_plugin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stage 2 Model Manager & RAM Recommendation', () {
    final plugin = WhisperEnginePlugin(storageService: ModelStorageService());
    final models = plugin.supportedModels;

    test('Whisper plugin provides all 5 multilingual models and no .en models', () {
      final asrModels = models.where((m) => !m.isAuxVad).toList();
      expect(asrModels.length, 5);
      expect(
        asrModels.map((m) => m.id),
        containsAll([
          WhisperEnginePlugin.tinyModelId,
          WhisperEnginePlugin.baseModelId,
          WhisperEnginePlugin.smallModelId,
          WhisperEnginePlugin.mediumModelId,
          WhisperEnginePlugin.largeV3TurboQ5ModelId,
        ]),
      );
      for (final m in asrModels) {
        expect(m.id.contains('.en'), isFalse);
        expect(m.artifacts.first.relativePath.contains('.en'), isFalse);
      }
    });

    test('Recommends appropriate model for 2GB, 3GB, 4GB, and 8GB RAM devices', () {
      final lowRam = const DeviceMemoryInfo(
        totalRamMb: 2048,
        availableRamMb: 700,
        lowMemory: false,
        cpuCores: 4,
      );
      expect(
        ModelRecommender.recommendForDevice(lowRam, models)?.model.id,
        WhisperEnginePlugin.tinyModelId,
      );

      final ram3g = const DeviceMemoryInfo(
        totalRamMb: 3072,
        availableRamMb: 1200,
        lowMemory: false,
        cpuCores: 4,
      );
      expect(
        ModelRecommender.recommendForDevice(ram3g, models)?.model.id,
        WhisperEnginePlugin.baseModelId,
      );

      final ram4g = const DeviceMemoryInfo(
        totalRamMb: 4096,
        availableRamMb: 1800,
        lowMemory: false,
        cpuCores: 8,
      );
      expect(
        ModelRecommender.recommendForDevice(ram4g, models)?.model.id,
        WhisperEnginePlugin.smallModelId,
      );

      final ram8g = const DeviceMemoryInfo(
        totalRamMb: 8192,
        availableRamMb: 4000,
        lowMemory: false,
        cpuCores: 8,
      );
      expect(
        ModelRecommender.recommendForDevice(ram8g, models)?.model.id,
        WhisperEnginePlugin.largeV3TurboQ5ModelId,
      );
    });

    test('Flags heavy models on low RAM devices', () {
      final ram3g = const DeviceMemoryInfo(
        totalRamMb: 3072,
        availableRamMb: 1000,
        lowMemory: false,
        cpuCores: 4,
      );
      expect(
        ModelRecommender.isHeavyForDevice(WhisperEnginePlugin.mediumModel, ram3g),
        isTrue,
      );
      expect(
        ModelRecommender.isHeavyForDevice(WhisperEnginePlugin.tinyModel, ram3g),
        isFalse,
      );
    });
  });
}
