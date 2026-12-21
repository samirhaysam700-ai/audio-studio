class PreprocessedAudio {
  const PreprocessedAudio({
    required this.wavPath,
    required this.duration,
    required this.isTemporary,
  });

  final String wavPath;
  final Duration duration;
  final bool isTemporary;
}

/// خدمة تحويل الصوت والفيديو إلى صيغة WAV Mono 16kHz الموحدة.
abstract class AudioPreprocessor {
  static const List<String> supportedExtensions = [
    'mp3',
    'wav',
    'm4a',
    'ogg',
    'opus',
    'aac',
    'flac',
    'mp4',
  ];

  Future<PreprocessedAudio> prepareToMono16kWav(
    String inputPath, {
    void Function(String status)? onStatus,
    bool enhanceSpeech = false,
  });

  Future<Duration> probeDuration(String mediaPath);
}
