import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../domain/engines/engine_registry.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcription_request.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/services/audio_preprocessor.dart';
import 'model_manager_controller.dart';

class StudioController extends ChangeNotifier {
  StudioController({
    required EngineRegistry registry,
    required ModelManagerController modelManager,
    required AudioPreprocessor audioPreprocessor,
  })  : _registry = registry,
        _modelManager = modelManager,
        _audioPreprocessor = audioPreprocessor {
    _modelManager.addListener(_onModelManagerChanged);
  }

  final EngineRegistry _registry;
  final ModelManagerController _modelManager;
  final AudioPreprocessor _audioPreprocessor;

  String _selectedLanguage = 'ar';
  bool _isDarkMode = true;
  bool _enableVad = false;

  String? _selectedFilePath;
  String? _selectedFileName;

  bool _isTranscribing = false;
  double _transcribeProgress = 0;
  String _transcribeStatus = '';

  TranscriptionResult? _latestResult;
  String? _errorMessage;

  ModelManagerController get modelManager => _modelManager;
  ModelSpec get selectedModel => _modelManager.activeModel;
  bool get isSelectedModelReady => _modelManager.isReady(selectedModel.id);
  String get selectedLanguage => _selectedLanguage;
  bool get isDarkMode => _isDarkMode;
  bool get enableVad => _enableVad;
  String? get selectedFilePath => _selectedFilePath;
  String? get selectedFileName => _selectedFileName;
  bool get isTranscribing => _isTranscribing;
  double get transcribeProgress => _transcribeProgress;
  String get transcribeStatus => _transcribeStatus;
  TranscriptionResult? get latestResult => _latestResult;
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

  void clearError() {
    _errorMessage = null;
    notifyListeners();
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

      final vadPath = _enableVad
          ? await _modelManager.resolveSileroVadPathIfInstalled()
          : null;

      final request = TranscriptionRequest(
        sourceFilePath: _selectedFilePath!,
        preparedWav16kPath: prepared.wavPath,
        model: model,
        language: _selectedLanguage,
        enableVad: _enableVad && vadPath != null,
        vadModelPath: vadPath,
        audioDuration: prepared.duration,
        threads: _modelManager.deviceMemory.recommendedThreads,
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
    final engine = _registry.engineForModel(selectedModel);
    await engine?.cancel();
  }

  @override
  void dispose() {
    _modelManager.removeListener(_onModelManagerChanged);
    _registry.disposeAll();
    super.dispose();
  }
}
