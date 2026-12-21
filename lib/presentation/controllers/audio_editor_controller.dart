import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../core/errors/app_failure.dart';
import '../../data/services/audio_editor_service.dart';
import '../../domain/entities/audio_edit_options.dart';
import '../../domain/services/audio_preprocessor.dart';

/// متحكم شاشة استوديو تعديل الصوت (حذف السكتات، عزل الضوضاء، فصل الصوت والموسيقى، القص، التطبيع، السرعة، التحويل).
class AudioEditorController extends ChangeNotifier {
  AudioEditorController({AudioEditorService? editorService})
      : _editorService = editorService ?? AudioEditorService();

  final AudioEditorService _editorService;

  AudioMediaInfo? _inputInfo;
  AudioEditTool _selectedTool = AudioEditTool.removeSilence;
  OutputAudioFormat _outputFormat = OutputAudioFormat.mp3;

  // Silence removal
  double _silenceThresholdDb = -35.0;
  double _minSilenceSeconds = 0.5;
  double _keepPaddingSeconds = 0.12;

  // Denoise
  DenoiseStrength _denoiseStrength = DenoiseStrength.medium;
  bool _denoiseBandpass = true;
  bool _denoiseNormalize = true;

  // Separation
  SeparationMode _separationMode = SeparationMode.extractVocals;
  bool _separationDenoise = true;

  // Trim
  Duration _trimStart = Duration.zero;
  Duration _trimEnd = Duration.zero;

  // Volume & Normalize
  double _gainDb = 0.0;
  bool _volumeNormalize = true;

  // Speed
  double _speed = 1.25;

  // State
  bool _isProbing = false;
  bool _isProcessing = false;
  String? _statusMessage;
  String? _errorMessage;
  AudioEditResult? _lastResult;

  AudioMediaInfo? get inputInfo => _inputInfo;
  AudioEditTool get selectedTool => _selectedTool;
  OutputAudioFormat get outputFormat => _outputFormat;

  double get silenceThresholdDb => _silenceThresholdDb;
  double get minSilenceSeconds => _minSilenceSeconds;
  double get keepPaddingSeconds => _keepPaddingSeconds;

  DenoiseStrength get denoiseStrength => _denoiseStrength;
  bool get denoiseBandpass => _denoiseBandpass;
  bool get denoiseNormalize => _denoiseNormalize;

  SeparationMode get separationMode => _separationMode;
  bool get separationDenoise => _separationDenoise;

  Duration get trimStart => _trimStart;
  Duration get trimEnd => _trimEnd;

  double get gainDb => _gainDb;
  bool get volumeNormalize => _volumeNormalize;

  double get speed => _speed;

  bool get isProbing => _isProbing;
  bool get isProcessing => _isProcessing;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  AudioEditResult? get lastResult => _lastResult;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void selectTool(AudioEditTool tool) {
    _selectedTool = tool;
    _errorMessage = null;
    notifyListeners();
  }

  void setOutputFormat(OutputAudioFormat format) {
    _outputFormat = format;
    notifyListeners();
  }

  void setSilenceThresholdDb(double v) {
    _silenceThresholdDb = v;
    notifyListeners();
  }

  void setMinSilenceSeconds(double v) {
    _minSilenceSeconds = v;
    notifyListeners();
  }

  void setKeepPaddingSeconds(double v) {
    _keepPaddingSeconds = v;
    notifyListeners();
  }

  void setDenoiseStrength(DenoiseStrength s) {
    _denoiseStrength = s;
    notifyListeners();
  }

  void setDenoiseBandpass(bool v) {
    _denoiseBandpass = v;
    notifyListeners();
  }

  void setDenoiseNormalize(bool v) {
    _denoiseNormalize = v;
    notifyListeners();
  }

  void setSeparationMode(SeparationMode m) {
    _separationMode = m;
    notifyListeners();
  }

  void setSeparationDenoise(bool v) {
    _separationDenoise = v;
    notifyListeners();
  }

  void setTrimRange(Duration start, Duration end) {
    _trimStart = start;
    _trimEnd = end;
    notifyListeners();
  }

  void setGainDb(double v) {
    _gainDb = v;
    notifyListeners();
  }

  void setVolumeNormalize(bool v) {
    _volumeNormalize = v;
    notifyListeners();
  }

  void setSpeed(double v) {
    _speed = v;
    notifyListeners();
  }

  Future<void> pickFile() async {
    _errorMessage = null;
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'اختر ملفاً صوتياً أو فيديو للتعديل',
        type: FileType.custom,
        allowedExtensions: AudioPreprocessor.supportedExtensions,
      );
      if (picked == null || picked.path == null) return;
      await loadFile(picked.path!);
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
      notifyListeners();
    }
  }

  Future<void> loadFile(String path) async {
    _isProbing = true;
    _errorMessage = null;
    _lastResult = null;
    notifyListeners();

    try {
      final info = await _editorService.probeMediaInfo(path);
      _inputInfo = info;
      _trimStart = Duration.zero;
      _trimEnd = info.duration > Duration.zero
          ? info.duration
          : const Duration(seconds: 10);
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
    } finally {
      _isProbing = false;
      notifyListeners();
    }
  }

  Future<void> applyCurrentTool() async {
    final info = _inputInfo;
    if (info == null) {
      _errorMessage = 'اختر ملفاً صوتياً أو فيديو أولاً.';
      notifyListeners();
      return;
    }
    if (_isProcessing) return;

    _isProcessing = true;
    _errorMessage = null;
    _statusMessage = 'جاري تطبيق "${_selectedTool.arabicTitle}" عبر FFmpeg...';
    notifyListeners();

    try {
      final result = switch (_selectedTool) {
        AudioEditTool.removeSilence => await _editorService.removeSilence(
            info,
            SilenceRemovalOptions(
              thresholdDb: _silenceThresholdDb,
              minSilenceSeconds: _minSilenceSeconds,
              keepPaddingSeconds: _keepPaddingSeconds,
              outputFormat: _outputFormat,
            ),
          ),
        AudioEditTool.denoiseEnhance =>
          await _editorService.denoiseAndEnhance(
            info,
            DenoiseOptions(
              strength: _denoiseStrength,
              speechBandpass: _denoiseBandpass,
              normalizeLoudness: _denoiseNormalize,
              outputFormat: _outputFormat,
            ),
          ),
        AudioEditTool.separateVocalsMusic =>
          await _editorService.separateVocalsMusic(
            info,
            SeparationOptions(
              mode: _separationMode,
              applyDenoise: _separationDenoise,
              outputFormat: _outputFormat,
            ),
          ),
        AudioEditTool.trim => await _editorService.trim(
            info,
            TrimOptions(
              start: _trimStart,
              end: _trimEnd,
              outputFormat: _outputFormat,
            ),
          ),
        AudioEditTool.volumeNormalize =>
          await _editorService.adjustVolumeAndNormalize(
            info,
            VolumeNormalizeOptions(
              gainDb: _gainDb,
              normalizeLoudness: _volumeNormalize,
              outputFormat: _outputFormat,
            ),
          ),
        AudioEditTool.speedChange => await _editorService.changeSpeed(
            info,
            SpeedOptions(
              speed: _speed,
              outputFormat: _outputFormat,
            ),
          ),
        AudioEditTool.convertFormat => await _editorService.convertFormat(
            info,
            _outputFormat,
          ),
      };

      _lastResult = result;
      _statusMessage = 'اكتملت المعالجة بنجاح!';
    } catch (e) {
      final failure = ArabicErrorMapper.map(e);
      if (failure.code != FailureCode.transcriptionCancelled) {
        _errorMessage = failure.arabicMessage;
      }
      _statusMessage = null;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  Future<void> cancelProcessing() async {
    await _editorService.cancelActive();
  }

  Future<void> shareOutput(AudioEditOutputFile output) async {
    try {
      await _editorService.shareFile(output.path, title: output.label);
    } catch (e) {
      _errorMessage = ArabicErrorMapper.map(e).arabicMessage;
      notifyListeners();
    }
  }

  /// تحميل الملف الناتج كمدخل جديد لعمل سلسلة تعديلات (مثلاً: حذف السكتات ← عزل الضوضاء).
  Future<void> useOutputAsNextInput(AudioEditOutputFile output) async {
    await loadFile(output.path);
  }
}
