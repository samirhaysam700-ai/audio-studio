import 'transcript_record.dart';

enum QueueItemStatus {
  pending,
  converting,
  transcribing,
  completed,
  failed,
  cancelled,
}

class QueueItem {
  const QueueItem({
    required this.id,
    required this.filePath,
    required this.displayName,
    this.status = QueueItemStatus.pending,
    this.progress = 0.0,
    this.statusMessage = 'في الانتظار',
    this.errorMessage,
    this.record,
    this.fromShareIntent = false,
  });

  final String id;
  final String filePath;
  final String displayName;
  final QueueItemStatus status;
  final double progress;
  final String statusMessage;
  final String? errorMessage;
  final TranscriptRecord? record;
  final bool fromShareIntent;

  bool get isActive =>
      status == QueueItemStatus.converting ||
      status == QueueItemStatus.transcribing;

  QueueItem copyWith({
    QueueItemStatus? status,
    double? progress,
    String? statusMessage,
    String? errorMessage,
    TranscriptRecord? record,
  }) {
    return QueueItem(
      id: id,
      filePath: filePath,
      displayName: displayName,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      statusMessage: statusMessage ?? this.statusMessage,
      errorMessage: errorMessage,
      record: record ?? this.record,
      fromShareIntent: fromShareIntent,
    );
  }
}
