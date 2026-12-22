import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/app_failure.dart';
import '../../data/services/secure_key_store.dart';
import '../../domain/engines/transcription_engine.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcription_request.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/entities/transcription_segment.dart';

class ElevenLabsParsedResponse {
  const ElevenLabsParsedResponse({
    required this.text,
    required this.segments,
    required this.detectedLanguage,
  });

  final String text;
  final List<TranscriptionSegment> segments;
  final String detectedLanguage;
}

/// إضافة محرك ElevenLabs السحابي (Scribe v3 / v2) عبر مفتاح المستخدم المشفر.
class ElevenLabsEnginePlugin implements TranscriptionEngine {
  ElevenLabsEnginePlugin({
    required ApiKeyStore keyStore,
    Dio? dio,
    Future<bool> Function()? isDiarizeEnabled,
  })  : _keyStore = keyStore,
        _isDiarizeEnabled = isDiarizeEnabled ?? _readDiarizePref,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                sendTimeout: const Duration(minutes: 10),
                receiveTimeout: const Duration(minutes: 10),
              ),
            );

  static const String engineIdentifier = 'elevenlabs_api';
  static const String endpointUrl =
      'https://api.elevenlabs.io/v1/speech-to-text';
  static const String scribeV3ModelId = 'scribe_v3';
  static const String scribeV2ModelId = 'scribe_v2';
  static const String diarizePrefKey = 'elevenlabs_diarize_enabled';

  // Compress raw WAVs over 24 MB to 64kbps MP3 for much faster mobile uploads.
  static const int _compressThresholdBytes = 24 * 1024 * 1024;
  static const int _maxUploadBytes = 500 * 1024 * 1024;

  static const ModelSpec scribeV3Model = ModelSpec(
    id: scribeV3ModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.elevenLabsOnline,
    displayName: 'ElevenLabs Scribe v3 (سحابي)',
    arabicDescription:
        'أحدث نموذج تفريغ من ElevenLabs بدقة فائقة للعربية واللهجات مع طوابع زمنية وتمييز المتحدثين.',
    sizeBytes: 0,
    requiredRamMb: 0,
    minDeviceRamMb: 1024,
    isOffline: false,
    qualityScore: 5,
    speedScore: 5,
  );

  static const ModelSpec scribeV2Model = ModelSpec(
    id: scribeV2ModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.elevenLabsOnline,
    displayName: 'ElevenLabs Scribe v2 (سحابي)',
    arabicDescription:
        'نموذج ElevenLabs المستقر للتسجيلات الطويلة والترجمة النصية بدقة عالية عبر مفتاحك المشفر.',
    sizeBytes: 0,
    requiredRamMb: 0,
    minDeviceRamMb: 1024,
    isOffline: false,
    qualityScore: 5,
    speedScore: 5,
  );

  final ApiKeyStore _keyStore;
  final Future<bool> Function() _isDiarizeEnabled;
  final Dio _dio;
  CancelToken? _activeCancelToken;

  static Future<bool> _readDiarizePref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(diarizePrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  String get id => engineIdentifier;

  @override
  String get displayName => 'ElevenLabs أونلاين';

  @override
  String get arabicSubtitle =>
      'تفريغ سحابي عالي الدقة للعربية بمفتاح المستخدم المشفر (api.elevenlabs.io)';

  @override
  EngineKind get kind => EngineKind.elevenLabsOnline;

  @override
  bool get isOffline => false;

  @override
  List<ModelSpec> get supportedModels => const [
        scribeV3Model,
        scribeV2Model,
      ];

  @override
  Future<bool> isModelReady(ModelSpec model) {
    return _keyStore.hasElevenLabsApiKey();
  }

  /// يبني حقول الطلب المرسلة إلى ElevenLabs Speech-to-Text API.
  static Map<String, dynamic> buildRequestFields({
    required String modelId,
    required String language,
    required bool diarize,
    bool tagAudioEvents = false,
  }) {
    final fields = <String, dynamic>{
      'model_id': modelId,
      'timestamps_granularity': 'word',
      'diarize': diarize ? 'true' : 'false',
      'tag_audio_events': tagAudioEvents ? 'true' : 'false',
    };
    final normalizedLang = language.trim().toLowerCase();
    if (normalizedLang.isNotEmpty && normalizedLang != 'auto') {
      fields['language_code'] = normalizedLang;
    }
    return fields;
  }

  /// يحلل استجابة ElevenLabs Speech-to-Text JSON مع دعم الطوابع الزمنية للكلمات وتمييز المتحدثين.
  static ElevenLabsParsedResponse parseResponse(
    Map<String, dynamic> data, {
    required String fallbackLanguage,
    Duration fallbackDuration = Duration.zero,
    Duration offset = Duration.zero,
    int startIndex = 0,
    bool includeSpeakerLabels = false,
  }) {
    final rawText = (data['text'] as String? ?? '').trim();
    final detectedLang =
        (data['language_code'] as String? ?? data['language'] as String? ?? '')
            .trim();

    final rawWords = data['words'];
    final segments = <TranscriptionSegment>[];
    var usedSpeakerLabels = false;

    if (rawWords is List && rawWords.isNotEmpty) {
      final tokenMaps = <Map<dynamic, dynamic>>[];
      final speakerOrder = <String, int>{};

      for (final item in rawWords) {
        if (item is! Map) continue;
        final type = (item['type'] as String? ?? 'word').trim().toLowerCase();
        if (type == 'spacing') continue;
        final wordText = (item['text'] as String? ?? '').trim();
        if (wordText.isEmpty) continue;
        tokenMaps.add(item);

        final spk = (item['speaker_id'] as String? ?? '').trim();
        if (spk.isNotEmpty && !speakerOrder.containsKey(spk)) {
          speakerOrder[spk] = speakerOrder.length + 1;
        }
      }

      final showSpeakers = includeSpeakerLabels && speakerOrder.length > 1;
      usedSpeakerLabels = showSpeakers;
      final buffer = StringBuffer();
      Duration? segStart;
      Duration segEnd = offset;
      String? currentSpeaker;
      var wordCounter = 0;

      void flushSegment() {
        final content = buffer.toString().trim();
        if (content.isEmpty || segStart == null) {
          buffer.clear();
          segStart = null;
          wordCounter = 0;
          return;
        }
        final prefix = (showSpeakers &&
                currentSpeaker != null &&
                speakerOrder.containsKey(currentSpeaker))
            ? 'المتحدث ${speakerOrder[currentSpeaker]}: '
            : '';
        segments.add(
          TranscriptionSegment(
            index: startIndex + segments.length,
            start: segStart!,
            end: segEnd,
            text: '$prefix$content',
          ),
        );
        buffer.clear();
        segStart = null;
        wordCounter = 0;
      }

      for (final w in tokenMaps) {
        final wordText = (w['text'] as String? ?? '').trim();
        final spk = (w['speaker_id'] as String? ?? '').trim();
        final normalizedSpeaker = spk.isEmpty ? null : spk;

        final startSec = (w['start'] as num?)?.toDouble();
        final endSec = (w['end'] as num?)?.toDouble();
        final ws = startSec != null
            ? offset + Duration(milliseconds: (startSec * 1000).round())
            : segEnd;
        final we = endSec != null
            ? offset + Duration(milliseconds: (endSec * 1000).round())
            : ws;

        final speakerChanged = showSpeakers &&
            currentSpeaker != null &&
            normalizedSpeaker != null &&
            normalizedSpeaker != currentSpeaker;
        final pauseGapLong = segStart != null &&
            ws > segEnd &&
            (ws - segEnd) > const Duration(milliseconds: 1400);

        if ((speakerChanged || pauseGapLong) && buffer.isNotEmpty) {
          flushSegment();
        }

        segStart ??= ws;
        if (we >= segEnd || segStart == ws) {
          segEnd = we;
        }
        currentSpeaker = normalizedSpeaker ?? currentSpeaker;

        if (buffer.isNotEmpty) buffer.write(' ');
        buffer.write(wordText);
        wordCounter++;

        final endsSentence = wordText.endsWith('.') ||
            wordText.endsWith('؟') ||
            wordText.endsWith('?') ||
            wordText.endsWith('!') ||
            wordText.endsWith('،');
        if (wordCounter >= 14 || endsSentence) {
          flushSegment();
        }
      }

      flushSegment();
    } else if (rawText.isNotEmpty) {
      segments.add(
        TranscriptionSegment(
          index: startIndex,
          start: offset,
          end: offset + fallbackDuration,
          text: rawText,
        ),
      );
    }

    final finalText = (usedSpeakerLabels && segments.isNotEmpty)
        ? segments.map((s) => s.text).join('\n')
        : (rawText.isNotEmpty
            ? rawText
            : segments.map((s) => s.text).join(' '));

    return ElevenLabsParsedResponse(
      text: finalText,
      segments: segments,
      detectedLanguage:
          detectedLang.isNotEmpty ? detectedLang : fallbackLanguage,
    );
  }

  Future<File> _prepareUploadFile(String wavPath) async {
    final wavFile = File(wavPath);
    if (!await wavFile.exists()) {
      throw const AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage: 'الملف الصوتي غير موجود للرفع.',
      );
    }
    final size = await wavFile.length();
    if (size <= _compressThresholdBytes) {
      return wavFile;
    }

    // Compress large WAV into lightweight 64kbps MP3 for faster mobile upload.
    final tempDir = await getTemporaryDirectory();
    final mp3Path = p.join(
      tempDir.path,
      'elevenlabs_${DateTime.now().millisecondsSinceEpoch}.mp3',
    );
    final session = await FFmpegKit.executeWithArguments([
      '-y',
      '-i',
      wavPath,
      '-ac',
      '1',
      '-ar',
      '16000',
      '-b:a',
      '64k',
      mp3Path,
    ]);
    final rc = await session.getReturnCode();
    if (ReturnCode.isSuccess(rc) && await File(mp3Path).exists()) {
      return File(mp3Path);
    }

    if (size <= _maxUploadBytes) {
      return wavFile;
    }

    throw const AppFailure(
      code: FailureCode.fileTooLarge,
      arabicMessage: 'حجم الملف كبير جداً للرفع إلى ElevenLabs.',
    );
  }

  String? _extractApiDetail(dynamic responseData) {
    if (responseData is Map) {
      final detail = responseData['detail'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail.trim();
      }
      if (detail is Map) {
        final msg = detail['message'];
        if (msg is String && msg.trim().isNotEmpty) {
          return msg.trim();
        }
      }
    }
    return null;
  }

  @override
  Future<TranscriptionResult> transcribe(
    TranscriptionRequest request, {
    EngineProgressCallback? onProgress,
  }) async {
    final apiKey = await _keyStore.readElevenLabsApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      throw const AppFailure(
        code: FailureCode.apiKeyMissing,
        arabicMessage: 'يرجى إدخال مفتاح ElevenLabs API في شاشة الإعدادات أولاً.',
      );
    }

    final stopwatch = Stopwatch()..start();
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    File? tempCompressed;

    try {
      final diarize = await _isDiarizeEnabled();

      onProgress?.call(0.1, 'جاري تجهيز الملف للإرسال إلى ElevenLabs...');
      final uploadFile = await _prepareUploadFile(request.preparedWav16kPath);
      if (uploadFile.path != request.preparedWav16kPath) {
        tempCompressed = uploadFile;
      }

      if (await uploadFile.length() > _maxUploadBytes) {
        throw const AppFailure(
          code: FailureCode.fileTooLarge,
          arabicMessage: 'حجم الملف كبير جداً للرفع إلى ElevenLabs.',
        );
      }

      final fields = buildRequestFields(
        modelId: request.model.id,
        language: request.language,
        diarize: diarize,
      );
      fields['file'] = await MultipartFile.fromFile(
        uploadFile.path,
        filename: p.basename(uploadFile.path),
      );
      final formData = FormData.fromMap(fields);

      onProgress?.call(0.2, 'جاري رفع الصوت إلى ElevenLabs...');
      final response = await _dio.post<dynamic>(
        endpointUrl,
        data: formData,
        cancelToken: cancelToken,
        options: Options(
          headers: {
            'xi-api-key': apiKey,
            'Accept': 'application/json',
          },
        ),
        onSendProgress: (sent, total) {
          if (total > 0) {
            final pct = (sent / total).clamp(0.0, 1.0);
            onProgress?.call(
              0.2 + pct * 0.5,
              'جاري رفع الصوت (${(pct * 100).round()}%)...',
            );
          }
        },
      );

      onProgress?.call(0.9, 'جاري معالجة استجابة ElevenLabs...');
      final payload = response.data is Map<String, dynamic>
          ? response.data as Map<String, dynamic>
          : Map<String, dynamic>.from(response.data as Map);

      final parsed = parseResponse(
        payload,
        fallbackLanguage: request.language,
        fallbackDuration: request.audioDuration,
        includeSpeakerLabels: diarize,
      );

      stopwatch.stop();
      onProgress?.call(1.0, 'اكتمل التفريغ عبر ElevenLabs بنجاح');

      return TranscriptionResult(
        fullText: parsed.text,
        segments: parsed.segments,
        engineId: id,
        modelId: request.model.id,
        modelDisplayName: request.model.displayName,
        detectedLanguage: parsed.detectedLanguage,
        audioDuration: request.audioDuration,
        processingTime: stopwatch.elapsed,
        createdAt: DateTime.now(),
      );
    } on DioException catch (e) {
      stopwatch.stop();
      if (CancelToken.isCancel(e)) {
        throw const AppFailure(
          code: FailureCode.transcriptionCancelled,
          arabicMessage: 'تم إلغاء الطلب السحابي.',
        );
      }
      final status = e.response?.statusCode;
      final detail = _extractApiDetail(e.response?.data);
      if (status == 401 || status == 403) {
        throw AppFailure(
          code: FailureCode.apiKeyInvalid,
          arabicMessage:
              'مفتاح ElevenLabs API غير صالح أو لا يملك صلاحية Speech-to-Text.',
          technicalDetails: detail ?? e.message,
        );
      }
      if (status == 402) {
        throw AppFailure(
          code: FailureCode.rateLimited,
          arabicMessage:
              'رصيد ElevenLabs غير كافٍ أو الخطة الحالية لا تدعم هذا الطلب.',
          technicalDetails: detail ?? e.message,
        );
      }
      if (status == 429) {
        throw AppFailure(
          code: FailureCode.rateLimited,
          arabicMessage: 'تم تجاوز حد استخدام ElevenLabs API. حاول بعد قليل.',
          technicalDetails: detail ?? e.message,
        );
      }
      if (status == 413) {
        throw AppFailure(
          code: FailureCode.fileTooLarge,
          arabicMessage: 'حجم الملف أكبر من الحد المسموح به في ElevenLabs.',
          technicalDetails: detail ?? e.message,
        );
      }
      if (status == 422) {
        throw AppFailure(
          code: FailureCode.transcriptionFailed,
          arabicMessage:
              'تعذر قبول الطلب من ElevenLabs. تحقق من النموذج المختار أو جرّب Scribe v2.',
          technicalDetails: detail ?? e.message,
        );
      }
      throw ArabicErrorMapper.map(e);
    } catch (e) {
      stopwatch.stop();
      throw ArabicErrorMapper.map(e);
    } finally {
      _activeCancelToken = null;
      if (tempCompressed != null) {
        try {
          if (await tempCompressed.exists()) await tempCompressed.delete();
        } catch (_) {
          // ignore cleanup error
        }
      }
    }
  }

  @override
  Future<void> cancel() async {
    final token = _activeCancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
  }

  @override
  Future<void> unload() async {}

  @override
  Future<void> dispose() async {
    await cancel();
  }
}
