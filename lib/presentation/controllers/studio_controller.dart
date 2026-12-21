import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/engines/engine_registry.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/queue_item.dart';
import '../../domain/entities/transcript_record.dart';
import '../../domain/services/audio_preprocessor.dart';
import '../../domain/services/transcription_pipeline.dart';
import 'history_controller.dart';
import 'model_manager_controller.dart';

class StudioController extends ChangeNotifier {
  StudioController({
    required EngineRegistry registry,
    required ModelManagerController modelManager,
    required AudioPreprocessor audioPreprocessor,
    required TranscriptionPipeline pipeline,
    required HistoryController historyController,
  })  : _registry = registry,
        _modelManager = modelManager,
        _audioPreprocessor = audioPreprocessor,
        _pipeline = pipeline,
        _historyController = historyController {
    _modelManager.addListener(_onModelManagerChanged);
  }

  final EngineRegistry _registry;
  final ModelManagerController _modelManager;
  final AudioPreprocessor _audioPreprocessor;
  final TranscriptionPipeline _pipeline;
  final HistoryController _historyController;
  final Uuid _uuid = const Uuid();

  String _selectedLanguage = 'ar';
  bool _isDarkMode = true;
  bool _enableVad = true;
  bool _enhanceSpeech = false;

  final List<QueueItem> _queue = [];
  bool _isProcessingQueue = false;
  bool _cancelQueueRequested = false;

  TranscriptRecord? _latestRecord;
  String? _errorMessage;

  ModelManagerController get modelManager => _modelManager;
  ModelSpec get selectedModel => _modelManager.activeModel;
  bool get isSelectedModelReady => _modelManager.isReady(selectedModel.id);
  String get selectedLanguage => _selectedLanguage;
  bool get isDarkMode => _isDarkMode;
  bool get enableVad => _enableVad;
  bool get enhanceSpeech => _enhanceSpeech;

  List<QueueItem> get queue => List.unmodifiable(_queue);
  bool get isProcessingQueue => _isProcessingQueue;
  bool get hasPendingItems =>
      _queue.any((q) => q.status == QueueItemStatus.pending);
  TranscriptRecord? get latestRecord => _latestRecord;
  String? get errorMessage => _errorMessage;

  void _onModelManagerChanged() {
    notifyListeners();
  }

  void toggleTheme() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  void setLanguage(String code) {
    _selectedLanguage = code;
    notifyListeners();
  }

  void setEnableVad(bool value) {
    _enableVad = value;
    notifyListeners();
  }

  void setEnhanceSpeech(bool value) {
    _enhanceSpeech = value;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void enqueueFile(
    String path, {
    String? displayName,
    bool fromShareIntent = false,
  }) {
    final item = QueueItem(
      id: _uuid.v4(),
      filePath: path,
      displayName: (displayName != null && displayName.trim().isNotEmpty)
          ? displayName
          : p.basename(path),
      fromShareIntent: fromShareIntent,
    );
    _queue.add(item);
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> pickFilesForQueue() async {
    _errorMessage = null;
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'اختر ملفاً أو عدة ملفات صوتية / فيديو',
        type: FileType.custom,
        allowedExtensions: AudioPreprocessor.supportedExtensions,
      );
      if (picked.isEmpty) return;
      for (final f in picked) {
        if (f.path == null) continue;
        enqueueFile(f.path!, displayName: f.name);
      }
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
      notifyListeners();
    }
  }

  void removeQueueItem(String id) {
    _queue.removeWhere((item) => item.id == id && !item.isActive);
    notifyListeners();
  }

  void clearCompletedQueueItems() {
    _queue.removeWhere(
      (item) =>
          item.status == QueueItemStatus.completed ||
          item.status == QueueItemStatus.failed ||
          item.status == QueueItemStatus.cancelled,
    );
    notifyListeners();
  }

  void retryQueueItem(String id) {
    final idx = _queue.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    _queue[idx] = _queue[idx].copyWith(
      status: QueueItemStatus.pending,
      progress: 0,
      statusMessage: 'في الانتظار',
      errorMessage: null,
    );
    notifyListeners();
  }

  Future<void> startQueueProcessing() async {
    if (_isProcessingQueue) return;
    if (!hasPendingItems) {
      _errorMessage = 'أضف ملفاً صوتياً أو تسجيلاً إلى الطابور أولاً.';
      notifyListeners();
      return;
    }

    final model = selectedModel;
    final engine = _registry.engineForModel(model);
    if (engine == null) {
      _errorMessage = 'المحرك المطلوب غير متاح حالياً.';
      notifyListeners();
      return;
    }

    if (!await engine.isModelReady(model)) {
      _errorMessage =
          'النموذج ${model.displayName} غير جاهز. افتح مدير النماذج لتحميله أو تفعيله.';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _isProcessingQueue = true;
    _cancelQueueRequested = false;
    notifyListeners();

    try {
      final vadPath = _enableVad
          ? await _modelManager.resolveSileroVadPathIfInstalled()
          : null;

      while (!_cancelQueueRequested) {
        final nextIdx =
            _queue.indexWhere((q) => q.status == QueueItemStatus.pending);
        if (nextIdx == -1) break;

        await _processSingleQueueIndex(
          nextIdx,
          model: model,
          vadPath: vadPath,
        );
      }
    } finally {
      _isProcessingQueue = false;
      notifyListeners();
    }
  }

  Future<void> _processSingleQueueIndex(
    int idx, {
    required ModelSpec model,
    required String? vadPath,
  }) async {
    final item = _queue[idx];
    final engine = _registry.engineForModel(model)!;
    String? tempWav;

    void updateItem(QueueItem Function(QueueItem) transform) {
      final currentIdx = _queue.indexWhere((q) => q.id == item.id);
      if (currentIdx == -1) return;
      _queue[currentIdx] = transform(_queue[currentIdx]);
      notifyListeners();
    }

    updateItem(
      (q) => q.copyWith(
        status: QueueItemStatus.converting,
        progress: 0.04,
        statusMessage: 'جاري تحويل الصوت عبر FFmpeg إلى 16kHz Mono...',
      ),
    );

    try {
      final prepared = await _audioPreprocessor.prepareToMono16kWav(
        item.filePath,
        enhanceSpeech: _enhanceSpeech,
        onStatus: (s) => updateItem((q) => q.copyWith(statusMessage: s)),
      );
      if (prepared.isTemporary) tempWav = prepared.wavPath;

      updateItem(
        (q) => q.copyWith(
          status: QueueItemStatus.transcribing,
          progress: 0.08,
          statusMessage: 'جاري التفريغ عبر ${model.displayName}...',
        ),
      );

      final result = await _pipeline.runOnPreparedWav(
        engine: engine,
        model: model,
        sourceFilePath: item.filePath,
        preparedWav16kPath: prepared.wavPath,
        audioDuration: prepared.duration,
        language: _selectedLanguage,
        enableVad: _enableVad,
        sileroVadModelPath: vadPath,
        threads: _modelManager.deviceMemory.recommendedThreads,
        onProgress: (pVal, statusText) {
          updateItem(
            (q) => q.copyWith(
              progress: pVal.clamp(0.0, 1.0),
              statusMessage: statusText,
            ),
          );
        },
      );

      final record = TranscriptRecord.fromResult(
        id: _uuid.v4(),
        title: p.basenameWithoutExtension(item.displayName),
        audioPath: item.filePath,
        result: result,
      );
      await _historyController.saveRecord(record);

      _latestRecord = record;
      updateItem(
        (q) => q.copyWith(
          status: QueueItemStatus.completed,
          progress: 1.0,
          statusMessage: 'تم التفريغ والحفظ في السجل',
          record: record,
        ),
      );
    } catch (e) {
      final failure = ArabicErrorMapper.map(e);
      if (failure.code == FailureCode.transcriptionCancelled) {
        updateItem(
          (q) => q.copyWith(
            status: QueueItemStatus.cancelled,
            statusMessage: 'تم الإلغاء',
          ),
        );
      } else {
        _errorMessage = failure.arabicMessage;
        updateItem(
          (q) => q.copyWith(
            status: QueueItemStatus.failed,
            statusMessage: 'فشل التفريغ',
            errorMessage: failure.arabicMessage,
          ),
        );
      }
    } finally {
      if (tempWav != null) {
        try {
          final f = File(tempWav);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> cancelQueueProcessing() async {
    _cancelQueueRequested = true;
    final engine = _registry.engineForModel(selectedModel);
    await engine?.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _modelManager.removeListener(_onModelManagerChanged);
    _registry.disposeAll();
    super.dispose();
  }
}
