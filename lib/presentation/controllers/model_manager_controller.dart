import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/app_failure.dart';
import '../../data/services/device_ram_service.dart';
import '../../data/services/model_storage_service.dart';
import '../../domain/engines/engine_registry.dart';
import '../../domain/entities/device_memory_info.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/services/model_recommender.dart';
import '../../engines/whisper/whisper_engine_plugin.dart';

class ModelDownloadProgress {
  const ModelDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
    required this.currentFile,
  });

  final int receivedBytes;
  final int totalBytes;
  final String currentFile;

  double get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
}

class ModelManagerController extends ChangeNotifier {
  ModelManagerController({
    required EngineRegistry registry,
    required ModelStorageService storageService,
    required DeviceRamService deviceRamService,
  })  : _registry = registry,
        _storageService = storageService,
        _deviceRamService = deviceRamService;

  static const String _selectedModelPrefKey = 'selected_model_id';

  final EngineRegistry _registry;
  final ModelStorageService _storageService;
  final DeviceRamService _deviceRamService;

  DeviceMemoryInfo _deviceMemory = DeviceMemoryInfo.fallback;
  ModelRecommendation? _recommendation;
  String _activeModelId = WhisperEnginePlugin.baseModelId;

  final Map<String, bool> _readyMap = {};
  final Map<String, ModelIntegrityStatus> _integrityMap = {};
  final Map<String, int> _diskBytesMap = {};
  final Map<String, ModelDownloadProgress> _downloadingMap = {};
  String? _lastError;

  EngineRegistry get registry => _registry;
  DeviceMemoryInfo get deviceMemory => _deviceMemory;
  ModelRecommendation? get recommendation => _recommendation;
  String get activeModelId => _activeModelId;
  String? get lastError => _lastError;

  ModelSpec get activeModel {
    return _registry.findModelById(_activeModelId) ??
        _registry.allModels.firstWhere((m) => !m.isAuxVad);
  }

  List<ModelSpec> get transcriptionModels =>
      _registry.allModels.where((m) => !m.isAuxVad).toList();

  List<ModelSpec> get readyTranscriptionModels =>
      transcriptionModels.where((m) => isReady(m.id)).toList();

  int get totalInstalledBytes =>
      _diskBytesMap.values.fold<int>(0, (sum, b) => sum + b);

  bool isReady(String modelId) => _readyMap[modelId] ?? false;

  ModelIntegrityStatus integrityStatus(String modelId) =>
      _integrityMap[modelId] ?? ModelIntegrityStatus.missing;

  bool isCorruptOrIncomplete(String modelId) {
    final s = integrityStatus(modelId);
    return s == ModelIntegrityStatus.corrupted ||
        s == ModelIntegrityStatus.incomplete;
  }

  bool isDownloading(String modelId) => _downloadingMap.containsKey(modelId);

  ModelDownloadProgress? downloadProgress(String modelId) =>
      _downloadingMap[modelId];

  int installedBytes(String modelId) => _diskBytesMap[modelId] ?? 0;

  void clearError() {
    _lastError = null;
    notifyListeners();
  }

  Future<void> initialize() async {
    _deviceMemory = await _deviceRamService.getMemoryInfo();
    _recommendation = ModelRecommender.recommendForDevice(
      _deviceMemory,
      _registry.allModels,
    );

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_selectedModelPrefKey);
    if (saved != null && _registry.findModelById(saved) != null) {
      _activeModelId = saved;
    } else if (_recommendation != null) {
      _activeModelId = _recommendation!.model.id;
    }

    await refreshAll();
  }

  Future<void> refreshAll() async {
    for (final engine in _registry.engines) {
      for (final model in engine.supportedModels) {
        if (model.isOffline) {
          final status = await _storageService.verifyModelIntegrity(model);
          _integrityMap[model.id] = status;
          _readyMap[model.id] = status == ModelIntegrityStatus.ok;
          _diskBytesMap[model.id] = await _storageService.installedBytes(model);
        } else {
          final ready = await engine.isModelReady(model);
          _integrityMap[model.id] =
              ready ? ModelIntegrityStatus.ok : ModelIntegrityStatus.missing;
          _readyMap[model.id] = ready;
          _diskBytesMap[model.id] = 0;
        }
      }
    }
    notifyListeners();
  }

  Future<void> selectActiveModel(ModelSpec model) async {
    if (model.isAuxVad) return;
    _activeModelId = model.id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedModelPrefKey, model.id);
    notifyListeners();
  }

  Future<void> downloadModel(
    ModelSpec model, {
    bool forceRedownload = false,
  }) async {
    if (!model.isOffline || isDownloading(model.id)) return;
    _lastError = null;
    _downloadingMap[model.id] = ModelDownloadProgress(
      receivedBytes: 0,
      totalBytes: model.sizeBytes,
      currentFile: model.artifacts.isNotEmpty
          ? model.artifacts.first.relativePath
          : '',
    );
    notifyListeners();

    try {
      await _storageService.downloadModel(
        model,
        forceRedownload: forceRedownload,
        onProgress: (received, total, fileName) {
          _downloadingMap[model.id] = ModelDownloadProgress(
            receivedBytes: received,
            totalBytes: total,
            currentFile: fileName,
          );
          notifyListeners();
        },
      );
      final status = await _storageService.verifyModelIntegrity(model);
      _integrityMap[model.id] = status;
      _readyMap[model.id] = status == ModelIntegrityStatus.ok;
      _diskBytesMap[model.id] = await _storageService.installedBytes(model);
      if (status == ModelIntegrityStatus.ok &&
          !model.isAuxVad &&
          !isReady(_activeModelId)) {
        await selectActiveModel(model);
      }
    } catch (e) {
      final failure = ArabicErrorMapper.map(e);
      if (failure.code != FailureCode.transcriptionCancelled) {
        _lastError = failure.arabicMessage;
      }
      _integrityMap[model.id] =
          await _storageService.verifyModelIntegrity(model);
      _readyMap[model.id] = _integrityMap[model.id] == ModelIntegrityStatus.ok;
      _diskBytesMap[model.id] = await _storageService.installedBytes(model);
    } finally {
      _downloadingMap.remove(model.id);
      notifyListeners();
    }
  }

  Future<void> repairModel(ModelSpec model) async {
    final engine = _registry.engineForModel(model);
    await engine?.unload();
    await downloadModel(model, forceRedownload: true);
  }

  void cancelDownload(String modelId) {
    _storageService.cancelDownload(modelId);
  }

  Future<void> deleteModel(ModelSpec model) async {
    if (!model.isOffline) return;
    _lastError = null;
    try {
      final engine = _registry.engineForModel(model);
      await engine?.unload();
      await _storageService.deleteModel(model);
      _integrityMap[model.id] = ModelIntegrityStatus.missing;
      _readyMap[model.id] = false;
      _diskBytesMap[model.id] = 0;
    } catch (e) {
      _lastError = ArabicErrorMapper.map(e).arabicMessage;
    }
    notifyListeners();
  }

  Future<String?> resolveSileroVadPathIfInstalled() async {
    final vad = _registry.findModelById(WhisperEnginePlugin.sileroVadModelId);
    if (vad == null) return null;
    if (!await _storageService.isModelDownloaded(vad)) return null;
    return _storageService.primaryFilePath(vad);
  }
}
