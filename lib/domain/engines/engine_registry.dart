import '../entities/model_spec.dart';
import 'transcription_engine.dart';

/// سجل إضافات المحركات (Plugin Registry).
class EngineRegistry {
  final Map<String, TranscriptionEngine> _engines = {};

  void register(TranscriptionEngine engine) {
    _engines[engine.id] = engine;
  }

  List<TranscriptionEngine> get engines => List.unmodifiable(_engines.values);

  TranscriptionEngine? byId(String engineId) => _engines[engineId];

  List<ModelSpec> get allModels => [
        for (final engine in _engines.values) ...engine.supportedModels,
      ];

  ModelSpec? findModelById(String modelId) {
    for (final model in allModels) {
      if (model.id == modelId) return model;
    }
    return null;
  }

  TranscriptionEngine? engineForModel(ModelSpec model) => _engines[model.engineId];

  Future<void> disposeAll() async {
    for (final engine in _engines.values) {
      await engine.dispose();
    }
  }
}
