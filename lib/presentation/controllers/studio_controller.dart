import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../data/services/model_storage_service.dart';
import '../../domain/engines/engine_registry.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcription_request.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/services/audio_preprocessor.dart';

class StudioController extends ChangeNotifier {
  StudioController({
    required EngineRegistry registry,
    required ModelStorageService storageService,
    required AudioPreprocessor audioPreprocessor,
  })  : _registry = registry,
        _storageService = storageService,
        _audioPreprocessor = audioPreprocessor;

  final EngineRegistry _registry;
  final ModelStorageService _storageService;
  final AudioPreprocessor _audioPreprocessor;

  late ModelSpec _selectedModel;
  String _selectedLanguage = 'ar';
  bool _isDarkMode = true;

  String? _selectedFilePath;
  String? _selectedFileName;

  bool _isModelDownloaded = false;
  bool _isDownloadingModel = false;
  double _downloadProgress = 0;
  String _downloadStatus = '';

  bool _isTranscribing = false;
  double _transcribeProgress = 0;
  String _transcribeStatus = '';

  TranscriptionResult? _latestResult;
  String? _errorMessage;

  ModelSpec get selectedModel => _selectedModel;
  String get selectedLanguage => _selectedLanguage;
  bool get isDarkMode => _isDarkMode;
  String? get selectedFilePath => _selectedFilePath;
  String? get selectedFileName => _selectedFileName;
  bool get isModelDownloaded => _isModelDownloaded;
  bool get isDownloadingModel => _isDownloadingModel;
  double get downloadProgress => _downloadProgress;
  String get downloadStatus => _downloadStatus;
  bool get isTranscribing => _isTranscribing;
  double get transcribeProgress => _transcribeProgress;
  String get transcribeStatus => _transcribeStatus;
  TranscriptionResult? get latestResult => _latestResult;
  String? get errorMessage => _errorMessage;

  Future<void> initialize() async {
    _selectedModel = _registry.allModels.first;
    await refreshModelStatus();
  }

  void toggleTheme() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  void setLanguage(String code) {
    _selectedLanguage = code;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> refreshModelStatus() async {
    _isModelDownloaded = await _storageService.isModelDownloaded(_selectedModel);
    notifyListeners();
  }

  Future<void> downloadSelectedModel() async {
    if (_isDownloadingModel) return;
    _errorMessage = null;
    _isDownloadingModel = true;
    _downloadProgress = 0;
    _downloadStatus = 'جاري بدء تحميل ${_selectedModel.displayName}...';
    notifyListeners();

    try {
      await _storageService.downloadModel(
        _selectedModel,
        onProgress: (received, total, fileName) {
          _downloadProgress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0;
          final pct = (_downloadProgress * 100).toStringAsFixed(0);
          _downloadStatus = 'جاري التحميل... $pct%';
          notifyListeners();
        },
      );
      _isModelDownloaded = true;
      _downloadStatus = 'تم تحميل النموذج بنجاح';
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
    } finally {
      _isDownloadingModel = false;
      notifyListeners();
    }
  }

  void cancelModelDownload() {
    _storageService.cancelDownload(_selectedModel.id);
  }

  Future<void> pickAudioOrVideoFile() async {
    _errorMessage = null;
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'اختر ملف صوتي أو فيديو',
        type: FileType.custom,
        allowedExtensions: AudioPreprocessor.supportedExtensions,
      );
      if (picked == null || picked.path == null) return;
      _selectedFilePath = picked.path;
      _selectedFileName = picked.name.isNotEmpty
          ? picked.name
          : p.basename(picked.path!);
      _latestResult = null;
      notifyListeners();
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
      notifyListeners();
    }
  }

  Future<void> startTranscription() async {
    if (_isTranscribing) return;
    if (_selectedFilePath == null) {
      _errorMessage = 'اختر ملفاً صوتياً أو فيديو أولاً.';
      notifyListeners();
      return;
    }

    final engine = _registry.engineForModel(_selectedModel);
    if (engine == null) {
      _errorMessage = 'المحرك المطلوب غير متاح حالياً.';
      notifyListeners();
      return;
    }

    if (!await engine.isModelReady(_selectedModel)) {
      _errorMessage = 'يرجى تحميل نموذج ${_selectedModel.displayName} أولاً.';
      notifyListeners();
      return;
    }

    _errorMessage = null;
    _isTranscribing = true;
    _transcribeProgress = 0.02;
    _transcribeStatus = 'جاري تجهيز الملف الصوتي...';
    notifyListeners();

    String? tempWavPath;

    try {
      final prepared = await _audioPreprocessor.prepareToMono16kWav(
        _selectedFilePath!,
        onStatus: (status) {
          _transcribeStatus = status;
          notifyListeners();
        },
      );
      if (prepared.isTemporary) {
        tempWavPath = prepared.wavPath;
      }

      final request = TranscriptionRequest(
        sourceFilePath: _selectedFilePath!,
        preparedWav16kPath: prepared.wavPath,
        model: _selectedModel,
        language: _selectedLanguage,
        audioDuration: prepared.duration,
      );

      final result = await engine.transcribe(
        request,
        onProgress: (progress, status) {
          _transcribeProgress = progress.clamp(0.0, 1.0);
          _transcribeStatus = status;
          notifyListeners();
        },
      );

      _latestResult = result;
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
    } finally {
      _isTranscribing = false;
      notifyListeners();
      if (tempWavPath != null) {
        try {
          final f = File(tempWavPath);
          if (await f.exists()) await f.delete();
        } catch (_) {
          // ignore temp cleanup errors
        }
      }
    }
  }

  Future<void> cancelTranscription() async {
    final engine = _registry.engineForModel(_selectedModel);
    await engine?.cancel();
  }

  @override
  void dispose() {
    _registry.disposeAll();
    super.dispose();
  }
}
