/// أدوات تعديل ومعالجة الصوت المحلية عبر FFmpeg (أوفلاين بالكامل).
enum AudioEditTool {
  removeSilence('حذف السكتات', 'إزالة فترات الصمت تلقائياً لتقصير المقطع'),
  denoiseEnhance(
    'عزل الضوضاء',
    'تنقية الصوت من التشويش والهسيس وتوضيح الكلام',
  ),
  separateVocalsMusic(
    'فصل الصوت والموسيقى',
    'عزل صوت المتحدث أو استخراج الموسيقى (كاريوكي)',
  ),
  trim('قص المقطع', 'تحديد بداية ونهاية الجزء المطلوب'),
  volumeNormalize(
    'الصوت والتطبيع',
    'رفع أو خفض مستوى الصوت وموازنته احترافياً',
  ),
  speedChange('تغيير السرعة', 'تسريع أو إبطاء الصوت بدون تغيير النبرة'),
  convertFormat('تحويل الصيغة', 'حفظ المقطع بصيغة MP3 أو WAV أو M4A أو FLAC أو OGG');

  const AudioEditTool(this.arabicTitle, this.arabicSubtitle);

  final String arabicTitle;
  final String arabicSubtitle;
}

enum DenoiseStrength {
  light('خفيف', noiseReductionDb: 8, noiseFloorDb: -40),
  medium('متوسط', noiseReductionDb: 15, noiseFloorDb: -32),
  strong('قوي', noiseReductionDb: 24, noiseFloorDb: -24);

  const DenoiseStrength(
    this.arabicLabel, {
    required this.noiseReductionDb,
    required this.noiseFloorDb,
  });

  final String arabicLabel;
  final int noiseReductionDb;
  final int noiseFloorDb;
}

enum SeparationMode {
  extractVocals('استخراج الصوت البشري', 'تقوية الصوت وعزل الموسيقى والضوضاء'),
  extractMusic('استخراج الموسيقى فقط', 'إزالة الصوت البشري (كاريوكي - يتطلب ستيريو)'),
  extractBoth('استخراج الاثنين معاً', 'إنشاء ملف للصوت وملف للموسيقى معاً');

  const SeparationMode(this.arabicLabel, this.arabicHint);

  final String arabicLabel;
  final String arabicHint;
}

enum OutputAudioFormat {
  mp3('MP3', 'mp3', 'libmp3lame', ['-b:a', '192k']),
  wav('WAV', 'wav', 'pcm_s16le', []),
  m4a('M4A (AAC)', 'm4a', 'aac', ['-b:a', '192k']),
  flac('FLAC', 'flac', 'flac', []),
  ogg('OGG', 'ogg', 'libvorbis', ['-q:a', '5']);

  const OutputAudioFormat(
    this.label,
    this.extension,
    this.codec,
    this.extraArgs,
  );

  final String label;
  final String extension;
  final String codec;
  final List<String> extraArgs;
}

class AudioMediaInfo {
  const AudioMediaInfo({
    required this.path,
    required this.displayName,
    required this.duration,
    required this.channels,
    required this.sampleRate,
    required this.sizeBytes,
  });

  final String path;
  final String displayName;
  final Duration duration;
  final int channels;
  final int sampleRate;
  final int sizeBytes;

  bool get isStereo => channels >= 2;
}

class AudioEditOutputFile {
  const AudioEditOutputFile({
    required this.label,
    required this.path,
    required this.duration,
    required this.sizeBytes,
  });

  final String label;
  final String path;
  final Duration duration;
  final int sizeBytes;
}

class AudioEditResult {
  const AudioEditResult({
    required this.tool,
    required this.originalPath,
    required this.originalDuration,
    required this.outputs,
    required this.processingTime,
    this.warningMessage,
  });

  final AudioEditTool tool;
  final String originalPath;
  final Duration originalDuration;
  final List<AudioEditOutputFile> outputs;
  final Duration processingTime;
  final String? warningMessage;

  AudioEditOutputFile get primaryOutput => outputs.first;

  Duration get savedDuration {
    final diff = originalDuration - primaryOutput.duration;
    return diff.isNegative ? Duration.zero : diff;
  }
}

class SilenceRemovalOptions {
  const SilenceRemovalOptions({
    this.thresholdDb = -35.0,
    this.minSilenceSeconds = 0.5,
    this.keepPaddingSeconds = 0.12,
    this.outputFormat = OutputAudioFormat.mp3,
  });

  final double thresholdDb;
  final double minSilenceSeconds;
  final double keepPaddingSeconds;
  final OutputAudioFormat outputFormat;
}

class DenoiseOptions {
  const DenoiseOptions({
    this.strength = DenoiseStrength.medium,
    this.speechBandpass = true,
    this.normalizeLoudness = true,
    this.outputFormat = OutputAudioFormat.mp3,
  });

  final DenoiseStrength strength;
  final bool speechBandpass;
  final bool normalizeLoudness;
  final OutputAudioFormat outputFormat;
}

class SeparationOptions {
  const SeparationOptions({
    this.mode = SeparationMode.extractVocals,
    this.applyDenoise = true,
    this.outputFormat = OutputAudioFormat.mp3,
  });

  final SeparationMode mode;
  final bool applyDenoise;
  final OutputAudioFormat outputFormat;
}

class TrimOptions {
  const TrimOptions({
    required this.start,
    required this.end,
    this.outputFormat = OutputAudioFormat.mp3,
  });

  final Duration start;
  final Duration end;
  final OutputAudioFormat outputFormat;
}

class VolumeNormalizeOptions {
  const VolumeNormalizeOptions({
    this.gainDb = 0.0,
    this.normalizeLoudness = true,
    this.outputFormat = OutputAudioFormat.mp3,
  });

  final double gainDb;
  final bool normalizeLoudness;
  final OutputAudioFormat outputFormat;
}

class SpeedOptions {
  const SpeedOptions({
    this.speed = 1.25,
    this.outputFormat = OutputAudioFormat.mp3,
  });

  final double speed;
  final OutputAudioFormat outputFormat;
}
