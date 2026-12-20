import 'dart:convert';

import 'transcription_result.dart';
import 'transcription_segment.dart';

class TranscriptRecord {
  const TranscriptRecord({
    required this.id,
    required this.title,
    required this.audioPath,
    required this.engineId,
    required this.modelId,
    required this.modelDisplayName,
    required this.detectedLanguage,
    required this.audioDuration,
    required this.processingTime,
    required this.fullText,
    required this.segments,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String audioPath;
  final String engineId;
  final String modelId;
  final String modelDisplayName;
  final String detectedLanguage;
  final Duration audioDuration;
  final Duration processingTime;
  final String fullText;
  final List<TranscriptionSegment> segments;
  final DateTime createdAt;
  final DateTime updatedAt;

  int get wordCount {
    final trimmed = fullText.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }

  TranscriptRecord copyWith({
    String? title,
    String? fullText,
    List<TranscriptionSegment>? segments,
    DateTime? updatedAt,
  }) {
    return TranscriptRecord(
      id: id,
      title: title ?? this.title,
      audioPath: audioPath,
      engineId: engineId,
      modelId: modelId,
      modelDisplayName: modelDisplayName,
      detectedLanguage: detectedLanguage,
      audioDuration: audioDuration,
      processingTime: processingTime,
      fullText: fullText ?? this.fullText,
      segments: segments ?? this.segments,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  factory TranscriptRecord.fromResult({
    required String id,
    required String title,
    required String audioPath,
    required TranscriptionResult result,
  }) {
    return TranscriptRecord(
      id: id,
      title: title,
      audioPath: audioPath,
      engineId: result.engineId,
      modelId: result.modelId,
      modelDisplayName: result.modelDisplayName,
      detectedLanguage: result.detectedLanguage,
      audioDuration: result.audioDuration,
      processingTime: result.processingTime,
      fullText: result.fullText,
      segments: result.segments,
      createdAt: result.createdAt,
      updatedAt: result.createdAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'title': title,
        'audio_path': audioPath,
        'engine_id': engineId,
        'model_id': modelId,
        'model_display_name': modelDisplayName,
        'detected_language': detectedLanguage,
        'audio_duration_ms': audioDuration.inMilliseconds,
        'processing_time_ms': processingTime.inMilliseconds,
        'full_text': fullText,
        'segments_json': jsonEncode(segments.map((s) => s.toJson()).toList()),
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory TranscriptRecord.fromDbMap(Map<String, dynamic> map) {
    final rawSegments = map['segments_json'] as String? ?? '[]';
    final decoded = (jsonDecode(rawSegments) as List<dynamic>)
        .map((e) => TranscriptionSegment.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    return TranscriptRecord(
      id: map['id'] as String,
      title: map['title'] as String? ?? '',
      audioPath: map['audio_path'] as String? ?? '',
      engineId: map['engine_id'] as String? ?? '',
      modelId: map['model_id'] as String? ?? '',
      modelDisplayName: map['model_display_name'] as String? ?? '',
      detectedLanguage: map['detected_language'] as String? ?? 'ar',
      audioDuration: Duration(milliseconds: map['audio_duration_ms'] as int? ?? 0),
      processingTime:
          Duration(milliseconds: map['processing_time_ms'] as int? ?? 0),
      fullText: map['full_text'] as String? ?? '',
      segments: decoded,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int? ?? 0,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        map['updated_at'] as int? ?? 0,
      ),
    );
  }
}
