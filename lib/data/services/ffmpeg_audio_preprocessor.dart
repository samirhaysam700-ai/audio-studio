import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/services/audio_preprocessor.dart';

class FfmpegAudioPreprocessor implements AudioPreprocessor {
  FfmpegAudioPreprocessor({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  @override
  Future<PreprocessedAudio> prepareToMono16kWav(
    String inputPath, {
    void Function(String status)? onStatus,
    bool enhanceSpeech = false,
  }) async {
    if (inputPath.startsWith('content://')) {
      throw const AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage:
            'تعذر الوصول المباشر إلى الملف من هذا التطبيق. احفظه على الجهاز ثم اختره مجدداً.',
      );
    }

    final inputFile = File(inputPath);
    if (!await inputFile.exists()) {
      throw const AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage: 'الملف المحدد غير موجود أو تم نقله.',
      );
    }

    onStatus?.call(
      enhanceSpeech
          ? 'جاري تنقية الصوت وتحويله إلى 16kHz عبر FFmpeg...'
          : 'جاري تحويل الملف إلى صوت أحادي 16kHz عبر FFmpeg...',
    );

    final tempDir = await getTemporaryDirectory();
    final workDir = Directory(p.join(tempDir.path, 'audio_studio_wav'));
    if (!await workDir.exists()) {
      await workDir.create(recursive: true);
    }

    final outputPath = p.join(workDir.path, '${_uuid.v4()}.wav');

    final args = <String>[
      '-y',
      '-i',
      inputPath,
      '-vn',
      if (enhanceSpeech) ...[
        '-af',
        'highpass=f=80,lowpass=f=7600,afftdn=nf=-25,loudnorm=I=-16:TP=-1.5:LRA=11',
      ],
      '-ac',
      '1',
      '-ar',
      '16000',
      '-c:a',
      'pcm_s16le',
      outputPath,
    ];

    final session = await FFmpegKit.executeWithArguments(args);

    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode)) {
      final logs = await session.getAllLogsAsString();
      throw AppFailure(
        code: FailureCode.audioConversionFailed,
        arabicMessage:
            'فشل تحويل الملف الصوتي. تأكد أن الملف سليم ومدعوم (mp3, wav, m4a, ogg, opus, aac, flac, mp4).',
        technicalDetails: logs,
      );
    }

    final outputFile = File(outputPath);
    if (!await outputFile.exists() || await outputFile.length() <= 44) {
      throw const AppFailure(
        code: FailureCode.audioConversionFailed,
        arabicMessage: 'لم يتم استخراج أي مسار صوتي من هذا الملف.',
      );
    }

    final bytes = await outputFile.length();
    // 16000 samples/sec * 2 bytes/sample (16-bit mono) = 32000 bytes/sec
    final durationMs = (((bytes - 44).clamp(0, bytes)) / 32.0).round();

    return PreprocessedAudio(
      wavPath: outputPath,
      duration: Duration(milliseconds: durationMs),
      isTemporary: true,
    );
  }

  @override
  Future<Duration> probeDuration(String mediaPath) async {
    try {
      final session = await FFprobeKit.getMediaInformation(mediaPath);
      final info = session.getMediaInformation();
      final durationStr = info?.getDuration();
      if (durationStr != null) {
        final seconds = double.tryParse(durationStr);
        if (seconds != null && seconds > 0) {
          return Duration(milliseconds: (seconds * 1000).round());
        }
      }
    } catch (_) {
      // fallback below
    }
    return Duration.zero;
  }
}
