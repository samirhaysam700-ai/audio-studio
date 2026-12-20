import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/errors/app_failure.dart';
import '../../data/services/secure_key_store.dart';
import '../../domain/engines/transcription_engine.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/entities/transcription_request.dart';
import '../../domain/entities/transcription_result.dart';
import '../../domain/entities/transcription_segment.dart';

class CohereParsedResponse {
  const CohereParsedResponse({
    required this.text,
    required this.segments,
    required this.detectedLanguage,
  });

  final String text;
  final List<TranscriptionSegment> segments;
  final String detectedLanguage;
}

/// إضافة محرك Cohere السحابي الاختياري عبر مفتاح المستخدم المشفر.
class CohereEnginePlugin implements TranscriptionEngine {
  CohereEnginePlugin({
    required ApiKeyStore keyStore,
    Dio? dio,
  })  : _keyStore = keyStore,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 30),
                sendTimeout: const Duration(minutes: 5),
                receiveTimeout: const Duration(minutes: 5),
              ),
            );

  static const String engineIdentifier = 'cohere_api';
  static const String endpointUrl =
      'https://api.cohere.com/v2/audio/transcriptions';
  static const String transcribe2ModelId = 'cohere-transcribe-2.0';
  static const String transcribe2NanoModelId = 'cohere-transcribe-2.0-nano';
  static const int _maxUploadBytes = 24 * 1024 * 1024; // 24 MB safe ceiling (<25MB limit)

  static const ModelSpec transcribe2Model = ModelSpec(
    id: transcribe2ModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.cohereOnline,
    displayName: 'Cohere Transcribe 2.0 (سحابي)',
    arabicDescription:
        'نموذج Cohere السحابي الفائق (2B) بدقة عالية جداً للعربية عبر مفتاحك الخاص.',
    sizeBytes: 0,
    requiredRamMb: 0,
    minDeviceRamMb: 1024,
    isOffline: false,
    qualityScore: 5,
    speedScore: 5,
  );

  static const ModelSpec transcribe2NanoModel = ModelSpec(
    id: transcribe2NanoModelId,
    engineId: engineIdentifier,
    engineKind: EngineKind.cohereOnline,
    displayName: 'Cohere Transcribe 2.0 Nano (سحابي)',
    arabicDescription:
        'نسخة Nano السريعة من Cohere عبر الإنترنت بتكلفة أقل واستجابة فورية.',
    sizeBytes: 0,
    requiredRamMb: 0,
    minDeviceRamMb: 1024,
    isOffline: false,
    qualityScore: 4,
    speedScore: 5,
  );

  final ApiKeyStore _keyStore;
  final Dio _dio;
  CancelToken? _activeCancelToken;

  @override
  String get id => engineIdentifier;

  @override
  String get displayName => 'Cohere أونلاين';

  @override
  String get arabicSubtitle =>
      'تفريغ سحابي اختياري بمفتاح المستخدم المشفر (api.cohere.com)';

  @override
  EngineKind get kind => EngineKind.cohereOnline;

  @override
  bool get isOffline => false;

  @override
  List<ModelSpec> get supportedModels => const [
        transcribe2Model,
        transcribe2NanoModel,
      ];

  @override
  Future<bool> isModelReady(ModelSpec model) {
    return _keyStore.hasCohereApiKey();
  }

  /// يحلل استجابة Cohere سواء بصيغة verbose_json أو json القياسية.
  static CohereParsedResponse parseResponse(
    Map<String, dynamic> data, {
    required String fallbackLanguage,
    Duration fallbackDuration = Duration.zero,
    Duration offset = Duration.zero,
    int startIndex = 0,
  }) {
    final text = (data['text'] as String? ?? '').trim();
    final detectedLang = (data['language'] as String? ?? '').trim();
    final rawSegments = data['segments'];
    final segments = <TranscriptionSegment>[];

    if (rawSegments is List && rawSegments.isNotEmpty) {
      for (final item in rawSegments) {
        if (item is! Map) continue;
        final segText = (item['text'] as String? ?? '').trim();
        if (segText.isEmpty) continue;
        final startSec = (item['start'] as num?)?.toDouble() ?? 0.0;
        final endSec = (item['end'] as num?)?.toDouble() ?? startSec;
        segments.add(
          TranscriptionSegment(
            index: startIndex + segments.length,
            start: offset + Duration(milliseconds: (startSec * 1000).round()),
            end: offset + Duration(milliseconds: (endSec * 1000).round()),
            text: segText,
          ),
        );
      }
    } else if (data['words'] is List && (data['words'] as List).isNotEmpty) {
      final words = data['words'] as List;
      final buffer = StringBuffer();
      Duration? segStart;
      Duration segEnd = offset;
      var wordCounter = 0;

      for (final w in words) {
        if (w is! Map) continue;
        final wordText = (w['word'] as String? ?? '').trim();
        if (wordText.isEmpty) continue;
        final ws = offset +
            Duration(milliseconds: (((w['start'] as num?)?.toDouble() ?? 0) * 1000).round());
        final we = offset +
            Duration(milliseconds: (((w['end'] as num?)?.toDouble() ?? 0) * 1000).round());
        segStart ??= ws;
        segEnd = we;
        if (buffer.isNotEmpty) buffer.write(' ');
        buffer.write(wordText);
        wordCounter++;

        final endsSentence = wordText.endsWith('.') ||
            wordText.endsWith('؟') ||
            wordText.endsWith('!') ||
            wordText.endsWith('،');
        if (wordCounter >= 14 || endsSentence) {
          segments.add(
            TranscriptionSegment(
              index: startIndex + segments.length,
              start: segStart,
              end: segEnd,
              text: buffer.toString().trim(),
            ),
          );
          buffer.clear();
          segStart = null;
          wordCounter = 0;
        }
      }
      if (buffer.isNotEmpty && segStart != null) {
        segments.add(
          TranscriptionSegment(
            index: startIndex + segments.length,
            start: segStart,
            end: segEnd,
            text: buffer.toString().trim(),
          ),
        );
      }
    } else if (text.isNotEmpty) {
      segments.add(
        TranscriptionSegment(
          index: startIndex,
          start: offset,
          end: offset + fallbackDuration,
          text: text,
        ),
      );
    }

    return CohereParsedResponse(
      text: text.isNotEmpty ? text : segments.map((s) => s.text).join(' '),
      segments: segments,
      detectedLanguage: detectedLang.isNotEmpty ? detectedLang : fallbackLanguage,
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
    if (size <= _maxUploadBytes) {
      return wavFile;
    }

    // Compress large WAV into lightweight 64kbps MP3 so long files stay under Cohere's 25MB limit.
    final tempDir = await getTemporaryDirectory();
    final mp3Path = p.join(
      tempDir.path,
      'cohere_${DateTime.now().millisecondsSinceEpoch}.mp3',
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
    throw const AppFailure(
      code: FailureCode.fileTooLarge,
      arabicMessage: 'حجم الملف يتجاوز حد 25 م.ب المسموح به في Cohere.',
    );
  }

  @override
  Future<TranscriptionResult> transcribe(
    TranscriptionRequest request, {
    EngineProgressCallback? onProgress,
  }) async {
    final apiKey = await _keyStore.readCohereApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      throw const AppFailure(
        code: FailureCode.apiKeyMissing,
        arabicMessage: 'يرجى إدخال مفتاح Cohere API في شاشة الإعدادات أولاً.',
      );
    }

    final stopwatch = Stopwatch()..start();
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    File? tempCompressed;

    try {
      onProgress?.call(0.1, 'جاري تجهيز الملف للإرسال إلى Cohere...');
      final uploadFile = await _prepareUploadFile(request.preparedWav16kPath);
      if (uploadFile.path != request.preparedWav16kPath) {
        tempCompressed = uploadFile;
      }

      if (await uploadFile.length() > _maxUploadBytes) {
        throw const AppFailure(
          code: FailureCode.fileTooLarge,
          arabicMessage:
              'حجم الملف لا يزال أكبر من 25 م.ب. استخدم محركاً أوفلاين أو قسّم المقطع.',
        );
      }

      final formData = FormData.fromMap({
        'model': request.model.id,
        'language': request.language,
        'response_format': 'verbose_json',
        'timestamp_granularities[]': 'word',
        'file': await MultipartFile.fromFile(
          uploadFile.path,
          filename: p.basename(uploadFile.path),
        ),
      });

      onProgress?.call(0.2, 'جاري رفع الصوت إلى Cohere...');
      final response = await _dio.post<dynamic>(
        endpointUrl,
        data: formData,
        cancelToken: cancelToken,
        options: Options(
          headers: {
            'Authorization': 'Bearer $apiKey',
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

      onProgress?.call(0.9, 'جاري معالجة استجابة Cohere...');
      final payload = response.data is Map<String, dynamic>
          ? response.data as Map<String, dynamic>
          : Map<String, dynamic>.from(response.data as Map);

      final parsed = parseResponse(
        payload,
        fallbackLanguage: request.language,
        fallbackDuration: request.audioDuration,
      );

      stopwatch.stop();
      onProgress?.call(1.0, 'اكتمل التفريغ بنجاح');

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
      if (status == 401 || status == 403) {
        throw const AppFailure(
          code: FailureCode.apiKeyInvalid,
          arabicMessage: 'مفتاح Cohere API غير صالح أو منتهي الصلاحية.',
        );
      }
      if (status == 429) {
        throw const AppFailure(
          code: FailureCode.rateLimited,
          arabicMessage: 'تم تجاوز حد استخدام Cohere API. حاول بعد قليل.',
        );
      }
      if (status == 413) {
        throw const AppFailure(
          code: FailureCode.fileTooLarge,
          arabicMessage: 'حجم الملف أكبر من الحد المسموح (25 م.ب).',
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
