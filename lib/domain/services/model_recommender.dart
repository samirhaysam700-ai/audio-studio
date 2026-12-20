import '../entities/device_memory_info.dart';
import '../entities/model_spec.dart';

class ModelRecommendation {
  const ModelRecommendation({
    required this.model,
    required this.arabicReason,
  });

  final ModelSpec model;
  final String arabicReason;
}

/// يقترح أفضل نموذج تفريغ أوفلاين بناءً على ذاكرة الجهاز (RAM).
abstract final class ModelRecommender {
  static ModelRecommendation? recommendForDevice(
    DeviceMemoryInfo device,
    List<ModelSpec> models,
  ) {
    final offlineTranscriptionModels = models
        .where((m) => m.isOffline && !m.isAuxVad)
        .toList();
    if (offlineTranscriptionModels.isEmpty) return null;

    ModelSpec? findById(String id) {
      for (final m in offlineTranscriptionModels) {
        if (m.id == id) return m;
      }
      return null;
    }

    if (device.totalRamMb >= 7500 && !device.lowMemory) {
      final turbo = findById('whisper-large-v3-turbo-q5_0');
      if (turbo != null) {
        return ModelRecommendation(
          model: turbo,
          arabicReason:
              'جهازك يملك ${device.totalRamGb.toStringAsFixed(1)} ج.ب رام، مما يجعله مثالياً لنموذج Large v3 Turbo المُكمّم بأعلى دقة عربية وسرعة ممتازة.',
        );
      }
    }

    if (device.totalRamMb >= 5500 &&
        device.availableRamMb >= 2200 &&
        !device.lowMemory) {
      final turbo = findById('whisper-large-v3-turbo-q5_0');
      if (turbo != null) {
        return ModelRecommendation(
          model: turbo,
          arabicReason:
              'رام جهازك (${device.totalRamGb.toStringAsFixed(1)} ج.ب) كافية لتشغيل Large v3 Turbo المُكمّم بجودة عالية.',
        );
      }
    }

    if (device.totalRamMb >= 3800 && !device.lowMemory) {
      final small = findById('whisper-small');
      if (small != null) {
        return ModelRecommendation(
          model: small,
          arabicReason:
              'أفضل توازن للدقة العربية مع ذاكرة جهازك (${device.totalRamGb.toStringAsFixed(1)} ج.ب رام).',
        );
      }
    }

    if (device.totalRamMb >= 2600) {
      final base = findById('whisper-base');
      if (base != null) {
        return ModelRecommendation(
          model: base,
          arabicReason:
              'مناسب جداً ومستقر لذاكرة جهازك (${device.totalRamGb.toStringAsFixed(1)} ج.ب رام) مع سرعة عالية.',
        );
      }
    }

    final tiny = findById('whisper-tiny');
    if (tiny != null) {
      return ModelRecommendation(
        model: tiny,
        arabicReason:
            'الأخف على الذاكرة لضمان عمل مستقر بدون توقف على جهاز برام ${device.totalRamGb.toStringAsFixed(1)} ج.ب.',
      );
    }

    // Fallback: pick highest quality model that fits device RAM
    final fitting = offlineTranscriptionModels
        .where((m) => m.minDeviceRamMb <= device.totalRamMb)
        .toList()
      ..sort((a, b) => b.qualityScore.compareTo(a.qualityScore));

    final chosen = fitting.isNotEmpty
        ? fitting.first
        : offlineTranscriptionModels.first;
    return ModelRecommendation(
      model: chosen,
      arabicReason: 'النموذج الأنسب لمواصفات جهازك الحالية.',
    );
  }

  /// هل يواجه النموذج خطر نفاد الذاكرة على هذا الجهاز؟
  static bool isHeavyForDevice(ModelSpec model, DeviceMemoryInfo device) {
    if (!model.isOffline) return false;
    return model.minDeviceRamMb > device.totalRamMb ||
        model.requiredRamMb > (device.totalRamMb * 0.55);
  }
}
