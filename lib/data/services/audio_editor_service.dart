import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/entities/audio_edit_options.dart';

/// خدمة تعديل الصوت الاحترافية المحلية باستخدام FFmpeg:
/// حذف السكتات، عزل الضوضاء وتنقية الصوت، فصل الصوت عن الموسيقى، القص، التطبيع، تغيير السرعة، وتحويل الصيغ.
class AudioEditorService {
  /// يبني سلسلة فلاتر `atempo` متوافقة مع قيود FFmpeg (كل فلتر بين 0.5 و 2.0).
  static String buildAtempoFilterChain(double speed) {
    final clamped = speed.clamp(0.25, 4.0);
    final parts = <String>[];
    var remaining = clamped;

    while (remaining > 2.0) {
      parts.add('atempo=2.0');
      remaining /= 2.0;
    }
    while (remaining < 0.5) {
      parts.add('atempo=0.5');
      remaining /= 0.5;
    }
    parts.add('atempo=${remaining.toStringAsFixed(3)}');
    return parts.join(',');
  }

  /// يبني معاملات FFmpeg لحذف السكتات من البداية ومن وسط المقطع مع الحفاظ على مسافة تنفس طبيعية.
  static List<String> buildRemoveSilenceArgs({
    required String inputPath,
    required String outputPath,
    required SilenceRemovalOptions options,
  }) {
    final thresh = options.thresholdDb.clamp(-60.0, -5.0).toStringAsFixed(1);
    final minDur = options.minSilenceSeconds.clamp(0.15, 5.0).toStringAsFixed(2);
    final keepPad = options.keepPaddingSeconds.clamp(0.0, 1.0).toStringAsFixed(2);
    // Remove leading silence and compress/remove internal silences while keeping a short natural pause.
    final filter =
        'silenceremove=start_periods=1:start_duration=0.1:start_threshold=${thresh}dB:'
        'stop_periods=-1:stop_duration=$minDur:stop_threshold=${thresh}dB:'
        'stop_silence=$keepPad';

    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-af',
      filter,
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لعزل الضوضاء وتنقية الصوت البشري.
  static List<String> buildDenoiseArgs({
    required String inputPath,
    required String outputPath,
    required DenoiseOptions options,
  }) {
    final filters = <String>[
      if (options.speechBandpass) 'highpass=f=80',
      if (options.speechBandpass) 'lowpass=f=8000',
      'afftdn=nr=${options.strength.noiseReductionDb}:nf=${options.strength.noiseFloorDb}:tn=1',
      if (options.normalizeLoudness) 'loudnorm=I=-16:TP=-1.5:LRA=11',
    ];

    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-af',
      filters.join(','),
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لاستخراج الصوت البشري (التركيز على القناة الوسطى + تنقية الترددات).
  static List<String> buildExtractVocalsArgs({
    required String inputPath,
    required String outputPath,
    required bool isStereo,
    required SeparationOptions options,
  }) {
    final filters = <String>[
      if (isStereo) 'pan=mono|c0=0.5*c0+0.5*c1',
      'highpass=f=120',
      'lowpass=f=4200',
      if (options.applyDenoise) 'afftdn=nf=-26:tn=1',
      'speechnorm=e=6.25:r=0.0001:l=1',
      'loudnorm=I=-16:TP=-1.5:LRA=11',
    ];

    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-af',
      filters.join(','),
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لاستخراج الموسيقى (عزل القناة الوسطى / كاريوكي).
  static List<String> buildExtractMusicArgs({
    required String inputPath,
    required String outputPath,
    required SeparationOptions options,
  }) {
    // Classic Mid/Side center cancellation removes centered vocals while preserving stereo music.
    const filter = 'pan=stereo|c0=c0-c1|c1=c1-c0,loudnorm=I=-16:TP=-1.5:LRA=11';

    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-af',
      filter,
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لقص جزء محدد من الصوت.
  static List<String> buildTrimArgs({
    required String inputPath,
    required String outputPath,
    required TrimOptions options,
  }) {
    final startSec = (options.start.inMilliseconds / 1000.0).toStringAsFixed(3);
    final durMs = (options.end - options.start).inMilliseconds;
    final durSec = (durMs / 1000.0).toStringAsFixed(3);

    return [
      '-y',
      '-ss',
      startSec,
      '-i',
      inputPath,
      '-t',
      durSec,
      '-vn',
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لتعديل مستوى الصوت والتطبيع.
  static List<String> buildVolumeNormalizeArgs({
    required String inputPath,
    required String outputPath,
    required VolumeNormalizeOptions options,
  }) {
    final filters = <String>[
      if (options.gainDb.abs() >= 0.1)
        'volume=${options.gainDb.toStringAsFixed(1)}dB',
      if (options.normalizeLoudness) 'loudnorm=I=-16:TP=-1.5:LRA=11',
    ];
    if (filters.isEmpty) {
      filters.add('anull');
    }

    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-af',
      filters.join(','),
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لتغيير سرعة الصوت بدون تغيير الطبقة الصوتية.
  static List<String> buildSpeedArgs({
    required String inputPath,
    required String outputPath,
    required SpeedOptions options,
  }) {
    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-af',
      buildAtempoFilterChain(options.speed),
      '-c:a',
      options.outputFormat.codec,
      ...options.outputFormat.extraArgs,
      outputPath,
    ];
  }

  /// يبني معاملات FFmpeg لتحويل صيغة الصوت.
  static List<String> buildConvertArgs({
    required String inputPath,
    required String outputPath,
    required OutputAudioFormat outputFormat,
  }) {
    return [
      '-y',
      '-i',
      inputPath,
      '-vn',
      '-c:a',
      outputFormat.codec,
      ...outputFormat.extraArgs,
      outputPath,
    ];
  }

  Future<Directory> _outputDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'edited_audio'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> _buildOutputPath({
    required String sourcePath,
    required String suffix,
    required OutputAudioFormat format,
  }) async {
    final dir = await _outputDir();
    final base = p
        .basenameWithoutExtension(sourcePath)
        .replaceAll(RegExp(r'[^\w\u0600-\u06FF\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final safeBase = base.isEmpty ? 'audio' : base;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return p.join(dir.path, '${safeBase}_${suffix}_$stamp.${format.extension}');
  }

  Future<AudioMediaInfo> probeMediaInfo(String filePath) async {
    if (filePath.startsWith('content://')) {
      throw const AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage:
            'تعذر الوصول المباشر إلى الملف من هذا التطبيق. احفظه على الجهاز ثم اختره مجدداً.',
      );
    }
    final file = File(filePath);
    if (!await file.exists()) {
      throw const AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage: 'الملف المحدد غير موجود على الجهاز.',
      );
    }
    final sizeBytes = await file.length();
    var duration = Duration.zero;
    var channels = 1;
    var sampleRate = 44100;

    try {
      final session = await FFprobeKit.getMediaInformation(filePath);
      final info = session.getMediaInformation();
      final durationStr = info?.getDuration();
      if (durationStr != null) {
        final secs = double.tryParse(durationStr);
        if (secs != null && secs > 0) {
          duration = Duration(milliseconds: (secs * 1000).round());
        }
      }
      final streams = info?.getStreams() ?? const [];
      for (final stream in streams) {
        if (stream.getType() == 'audio') {
          final props = stream.getAllProperties();
          if (props != null) {
            final ch = props['channels'];
            if (ch is num && ch > 0) channels = ch.toInt();
            final sr = props['sample_rate'];
            if (sr is String) {
              sampleRate = int.tryParse(sr) ?? sampleRate;
            } else if (sr is num && sr > 0) {
              sampleRate = sr.toInt();
            }
          }
          break;
        }
      }
    } catch (_) {
      // Keep sensible defaults if ffprobe fails.
    }

    return AudioMediaInfo(
      path: filePath,
      displayName: p.basename(filePath),
      duration: duration,
      channels: channels,
      sampleRate: sampleRate,
      sizeBytes: sizeBytes,
    );
  }

  Future<void> _executeFfmpeg(
    List<String> args,
    String outputPath,
    String arabicFailureMessage,
  ) async {
    final session = await FFmpegKit.executeWithArguments(args);
    final rc = await session.getReturnCode();
    if (ReturnCode.isCancel(rc)) {
      throw const AppFailure(
        code: FailureCode.transcriptionCancelled,
        arabicMessage: 'تم إلغاء المعالجة الصوتية.',
      );
    }
    if (!ReturnCode.isSuccess(rc)) {
      final logs = await session.getAllLogsAsString();
      throw AppFailure(
        code: FailureCode.audioConversionFailed,
        arabicMessage: arabicFailureMessage,
        technicalDetails: logs,
      );
    }
    final outFile = File(outputPath);
    if (!await outFile.exists() || await outFile.length() == 0) {
      throw AppFailure(
        code: FailureCode.audioConversionFailed,
        arabicMessage: arabicFailureMessage,
      );
    }
  }

  Future<AudioEditOutputFile> _inspectOutput(
    String path,
    String label,
  ) async {
    final info = await probeMediaInfo(path);
    return AudioEditOutputFile(
      label: label,
      path: path,
      duration: info.duration,
      sizeBytes: info.sizeBytes,
    );
  }

  Future<AudioEditResult> removeSilence(
    AudioMediaInfo input,
    SilenceRemovalOptions options,
  ) async {
    final sw = Stopwatch()..start();
    final outPath = await _buildOutputPath(
      sourcePath: input.path,
      suffix: 'no_silence',
      format: options.outputFormat,
    );
    final args = buildRemoveSilenceArgs(
      inputPath: input.path,
      outputPath: outPath,
      options: options,
    );
    await _executeFfmpeg(
      args,
      outPath,
      'فشل حذف السكتات. جرّب تقليل حد الصمت (dB) ثم أعد المحاولة.',
    );
    sw.stop();
    final out = await _inspectOutput(outPath, 'بدون سكتات');
    return AudioEditResult(
      tool: AudioEditTool.removeSilence,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: [out],
      processingTime: sw.elapsed,
    );
  }

  Future<AudioEditResult> denoiseAndEnhance(
    AudioMediaInfo input,
    DenoiseOptions options,
  ) async {
    final sw = Stopwatch()..start();
    final outPath = await _buildOutputPath(
      sourcePath: input.path,
      suffix: 'denoised',
      format: options.outputFormat,
    );
    final args = buildDenoiseArgs(
      inputPath: input.path,
      outputPath: outPath,
      options: options,
    );
    await _executeFfmpeg(
      args,
      outPath,
      'فشل عزل الضوضاء وتنقية الصوت لهذا الملف.',
    );
    sw.stop();
    final out = await _inspectOutput(outPath, 'صوت نقي معزول الضوضاء');
    return AudioEditResult(
      tool: AudioEditTool.denoiseEnhance,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: [out],
      processingTime: sw.elapsed,
    );
  }

  Future<AudioEditResult> separateVocalsMusic(
    AudioMediaInfo input,
    SeparationOptions options,
  ) async {
    final sw = Stopwatch()..start();
    final outputs = <AudioEditOutputFile>[];
    String? warning;

    if (!input.isStereo && options.mode == SeparationMode.extractMusic) {
      throw const AppFailure(
        code: FailureCode.audioConversionFailed,
        arabicMessage:
            'عزل الموسيقى (كاريوكي) يتطلب ملفاً ستيريو (قناتين)، بينما هذا الملف أحادي القناة (Mono).',
      );
    }

    if (!input.isStereo && options.mode == SeparationMode.extractBoth) {
      warning =
          'الملف أحادي (Mono)، لذلك تم استخراج وتنقية الصوت البشري فقط (استخراج الموسيقى يتطلب ملفاً ستيريو).';
    }

    if (options.mode == SeparationMode.extractVocals ||
        options.mode == SeparationMode.extractBoth) {
      final vocalsPath = await _buildOutputPath(
        sourcePath: input.path,
        suffix: 'vocals',
        format: options.outputFormat,
      );
      final args = buildExtractVocalsArgs(
        inputPath: input.path,
        outputPath: vocalsPath,
        isStereo: input.isStereo,
        options: options,
      );
      await _executeFfmpeg(
        args,
        vocalsPath,
        'فشل استخراج الصوت البشري من المقطع.',
      );
      outputs.add(await _inspectOutput(vocalsPath, 'الصوت البشري (Vocals)'));
    }

    if (input.isStereo &&
        (options.mode == SeparationMode.extractMusic ||
            options.mode == SeparationMode.extractBoth)) {
      final musicPath = await _buildOutputPath(
        sourcePath: input.path,
        suffix: 'music',
        format: options.outputFormat,
      );
      final args = buildExtractMusicArgs(
        inputPath: input.path,
        outputPath: musicPath,
        options: options,
      );
      await _executeFfmpeg(
        args,
        musicPath,
        'فشل استخراج الموسيقى من المقطع.',
      );
      outputs.add(
        await _inspectOutput(musicPath, 'الموسيقى / الخلفية (Instrumental)'),
      );
    }

    sw.stop();
    return AudioEditResult(
      tool: AudioEditTool.separateVocalsMusic,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: outputs,
      processingTime: sw.elapsed,
      warningMessage: warning,
    );
  }

  Future<AudioEditResult> trim(
    AudioMediaInfo input,
    TrimOptions options,
  ) async {
    if (options.end <= options.start) {
      throw const AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage: 'يجب أن يكون وقت النهاية أكبر من وقت البداية.',
      );
    }
    final sw = Stopwatch()..start();
    final outPath = await _buildOutputPath(
      sourcePath: input.path,
      suffix: 'trimmed',
      format: options.outputFormat,
    );
    final args = buildTrimArgs(
      inputPath: input.path,
      outputPath: outPath,
      options: options,
    );
    await _executeFfmpeg(args, outPath, 'فشل قص المقطع الصوتي.');
    sw.stop();
    final out = await _inspectOutput(outPath, 'المقطع المقصوص');
    return AudioEditResult(
      tool: AudioEditTool.trim,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: [out],
      processingTime: sw.elapsed,
    );
  }

  Future<AudioEditResult> adjustVolumeAndNormalize(
    AudioMediaInfo input,
    VolumeNormalizeOptions options,
  ) async {
    final sw = Stopwatch()..start();
    final outPath = await _buildOutputPath(
      sourcePath: input.path,
      suffix: 'normalized',
      format: options.outputFormat,
    );
    final args = buildVolumeNormalizeArgs(
      inputPath: input.path,
      outputPath: outPath,
      options: options,
    );
    await _executeFfmpeg(args, outPath, 'فشل تعديل مستوى الصوت أو تطبيعه.');
    sw.stop();
    final out = await _inspectOutput(outPath, 'صوت موازن');
    return AudioEditResult(
      tool: AudioEditTool.volumeNormalize,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: [out],
      processingTime: sw.elapsed,
    );
  }

  Future<AudioEditResult> changeSpeed(
    AudioMediaInfo input,
    SpeedOptions options,
  ) async {
    final sw = Stopwatch()..start();
    final outPath = await _buildOutputPath(
      sourcePath: input.path,
      suffix: 'speed_${options.speed.toStringAsFixed(2)}x',
      format: options.outputFormat,
    );
    final args = buildSpeedArgs(
      inputPath: input.path,
      outputPath: outPath,
      options: options,
    );
    await _executeFfmpeg(args, outPath, 'فشل تغيير سرعة المقطع الصوتي.');
    sw.stop();
    final out = await _inspectOutput(
      outPath,
      'سرعة ${options.speed.toStringAsFixed(2)}x',
    );
    return AudioEditResult(
      tool: AudioEditTool.speedChange,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: [out],
      processingTime: sw.elapsed,
    );
  }

  Future<AudioEditResult> convertFormat(
    AudioMediaInfo input,
    OutputAudioFormat format,
  ) async {
    final sw = Stopwatch()..start();
    final outPath = await _buildOutputPath(
      sourcePath: input.path,
      suffix: 'converted',
      format: format,
    );
    final args = buildConvertArgs(
      inputPath: input.path,
      outputPath: outPath,
      outputFormat: format,
    );
    await _executeFfmpeg(args, outPath, 'فشل تحويل صيغة الملف الصوتي.');
    sw.stop();
    final out = await _inspectOutput(outPath, 'بصيغة ${format.label}');
    return AudioEditResult(
      tool: AudioEditTool.convertFormat,
      originalPath: input.path,
      originalDuration: input.duration,
      outputs: [out],
      processingTime: sw.elapsed,
    );
  }

  Future<void> cancelActive() async {
    try {
      await FFmpegKit.cancel();
    } catch (_) {
      // ignore if nothing active
    }
  }

  Future<void> shareFile(String filePath, {String? title}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        title: title ?? p.basename(filePath),
        text: 'تم تعديل الملف عبر Audio Studio',
      ),
    );
  }
}
