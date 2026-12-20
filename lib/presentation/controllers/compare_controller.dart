import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/engines/engine_registry.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcript_record.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/services/audio_preprocessor.dart';
import '../../domain/services/transcription_pipeline.dart';
import 'history_controller.dart';
import 'model_manager_controller.dart';

class ModelComparisonEntry {
  const ModelComparisonEntry({
    required this.model,
    this.result,
    this.record,
    this.errorMessage,
    this.isRunning = false,
  });

  final ModelSpec model;
  final TranscriptionResult? result;
  final TranscriptRecord? record;
  final String? errorMessage;
  final bool isRunning;
}

/// متحكم شاشة "مقارنة": يفرّغ نفس المقطع الصوتي بأكثر من نموذج ويعرض النتائج والوقت المستغرق.
class CompareController extends ChangeNotifier {
  CompareController({
    required EngineRegistry registry,
    required ModelManagerController modelManager,
    required AudioPreprocessor audioPreprocessor,
    required TranscriptionPipeline pipeline,
    required HistoryController historyController,
  })  : _registry = registry,
        _modelManager = modelManager,
        _audioPreprocessor = audioPreprocessor,
        _pipeline = pipeline,
        _historyController = historyController;

  final EngineRegistry _registry;
  final ModelManagerController _modelManager;
  final AudioPreprocessor _audioPreprocessor;
  final TranscriptionPipeline _pipeline;
  final HistoryController _historyController;
  final Uuid _uuid = const Uuid();

  String? _filePath;
  String? _fileName;
  String _language = 'ar';
  final Set<String> _selectedModelIds = {};

  bool _isRunning = false;
  bool _cancelRequested = false;
  String _status = '';
  double _progress = 0;
  String? _errorMessage;
  List<ModelComparisonEntry> _entries = const [];

  String? get filePath => _filePath;
  String? get fileName => _fileName;
  String get language => _language;
  Set<String> get selectedModelIds => Set.unmodifiable(_selectedModelIds);
  bool get isRunning => _isRunning;
  String get status => _status;
  double get progress => _progress;
  String? get errorMessage => _errorMessage;
  List<ModelComparisonEntry> get entries => _entries;
  List<ModelSpec> get readyModels => _modelManager.readyTranscriptionModels;

  void setLanguage(String code) {
    _language = code;
    notifyListeners();
  }

  void toggleModelSelection(String modelId) {
    if (_isRunning) return;
    if (_selectedModelIds.contains(modelId)) {
      _selectedModelIds.remove(modelId);
    } else {
      _selectedModelIds.add(modelId);
    }
    notifyListeners();
  }

  void setFile(String path, {String? name}) {
    _filePath = path;
    _fileName = name ?? p.basename(path);
    _entries = const [];
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> pickFile() async {
    _errorMessage = null;
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'اختر مقطعاً للمقارنة',
        type: FileType.custom,
        allowedExtensions: AudioPreprocessor.supportedExtensions,
      );
      if (picked == null || picked.path == null) return;
      setFile(picked.path!, name: picked.name);
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
      notifyListeners();
    }
  }

  Future<void> startComparison() async {
    if (_isRunning) return;
    if (_filePath == null) {
      _errorMessage = 'اختر ملفاً صوتياً أو فيديو أولاً.';
      notifyListeners();
      return;
    }

    final models = readyModels
        .where((m) => _selectedModelIds.contains(m.id))
        .toList();
    if (models.length < 2) {
      _errorMessage = 'اختر نموذجين جاهزين على الأقل لإجراء المقارنة.';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _isRunning = true;
    _cancelRequested = false;
    _progress = 0.02;
    _status = 'جاري تجهيز المقطع الصوتي مرة واحدة لكل النماذج...';
    _entries = models.map((m) => ModelComparisonEntry(model: m)).toList();
    notifyListeners();

    String? tempWav;

    try {
      final prepared = await _audioPreprocessor.prepareToMono16kWav(
        _filePath!,
        onStatus: (s) {
          _status = s;
          notifyListeners();
        },
      );
      if (prepared.isTemporary) tempWav = prepared.wavPath;

      final vadPath = await _modelManager.resolveSileroVadPathIfInstalled();

      for (var i = 0; i < models.length; i++) {
        if (_cancelRequested) break;
        final model = models[i];
        final engine = _registry.engineForModel(model);
        if (engine == null) continue;

        _entries = [
          for (var j = 0; j < _entries.length; j++)
            j == i
                ? ModelComparisonEntry(model: model, isRunning: true)
                : _entries[j],
        ];
        notifyListeners();

        try {
          final result = await _pipeline.runOnPreparedWav(
            engine: engine,
            model: model,
            sourceFilePath: _filePath!,
            preparedWav16kPath: prepared.wavPath,
            audioDuration: prepared.duration,
            language: _language,
            enableVad: false,
            sileroVadModelPath: vadPath,
            threads: _modelManager.deviceMemory.recommendedThreads,
            onProgress: (pVal, st) {
              _progress = ((i + pVal) / models.length).clamp(0.0, 1.0);
              _status = '${model.displayName}: $st';
              notifyListeners();
            },
          );

          final record = TranscriptRecord.fromResult(
            id: _uuid.v4(),
            title: '${_fileName ?? 'مقارنة'} (${model.displayName})',
            audioPath: _filePath!,
            result: result,
          );
          await _historyController.saveRecord(record);

          _entries = [
            for (var j = 0; j < _entries.length; j++)
              j == i
                  ? ModelComparisonEntry(
                      model: model,
                      result: result,
                      record: record,
                    )
                  : _entries[j],
          ];
        } catch (e) {
          _entries = [
            for (var j = 0; j < _entries.length; j++)
              j == i
                  ? ModelComparisonEntry(
                      model: model,
                      errorMessage: ArabicErrorMapper.map(e).arabicMessage,
                    )
                  : _entries[j],
          ];
        } finally {
          // Free offline model RAM before loading the next model in comparison!
          if (model.isOffline) {
            await engine.unload();
          }
          notifyListeners();
        }
      }
      _progress = 1.0;
      _status = _cancelRequested ? 'تم إيقاف المقارنة' : 'اكتملت المقارنة بنجاح';
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
    } finally {
      _isRunning = false;
      notifyListeners();
      if (tempWav != null) {
        try {
          final f = File(tempWav);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> cancelComparison() async {
    _cancelRequested = true;
    for (final engine in _registry.engines) {
      await engine.cancel();
    }
    notifyListeners();
  }

  ModelComparisonEntry? get fastestEntry {
    final completed = _entries.where((e) => e.result != null).toList();
    if (completed.isEmpty) return null;
    completed.sort(
      (a, b) => a.result!.processingTime.compareTo(b.result!.processingTime),
    );
    return completed.first;
  }
}
