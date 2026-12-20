import 'transcription_segment.dart';

class TranscriptionResult {
  const TranscriptionResult({
    required this.fullText,
    required this.segments,
    required this.engineId,
    required this.modelId,
    required this.modelDisplayName,
    required this.detectedLanguage,
    required this.audioDuration,
    required this.processingTime,
    required this.createdAt,
  });

  final String fullText;
  final List<TranscriptionSegment> segments;
  final String engineId;
  final String modelId;
  final String modelDisplayName;
  final String detectedLanguage;
  final Duration audioDuration;
  final Duration processingTime;
  final DateTime createdAt;

  /// معامل السرعة الحقيقي (RTF): أقل من 1 يعني أسرع من الزمن الحقيقي.
  double? get realTimeFactor {
    if (audioDuration.inMilliseconds <= 0) return null;
    return processingTime.inMilliseconds / audioDuration.inMilliseconds;
  }

  int get wordCount {
    final trimmed = fullText.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }

  TranscriptionResult copyWith({
    String? fullText,
    List<TranscriptionSegment>? segments,
    String? detectedLanguage,
  }) {
    return TranscriptionResult(
      fullText: fullText ?? this.fullText,
      segments: segments ?? this.segments,
      engineId: engineId,
      modelId: modelId,
      modelDisplayName: modelDisplayName,
      detectedLanguage: detectedLanguage ?? this.detectedLanguage,
      audioDuration: audioDuration,
      processingTime: processingTime,
      createdAt: createdAt,
    );
  }
}
