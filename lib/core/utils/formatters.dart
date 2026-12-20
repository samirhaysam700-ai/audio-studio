abstract final class Formatters {
  static String formatBytes(int bytes) {
    if (bytes <= 0) return 'سحابي (0 م.ب)';
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;
    if (bytes >= gb) {
      return '${(bytes / gb).toStringAsFixed(2)} ج.ب';
    }
    if (bytes >= mb) {
      return '${(bytes / mb).toStringAsFixed(1)} م.ب';
    }
    return '${(bytes / kb).toStringAsFixed(0)} ك.ب';
  }

  static String formatRamMb(int ramMb) {
    if (ramMb <= 0) return 'لا يتطلب رام محلي';
    if (ramMb >= 1024) {
      return '${(ramMb / 1024).toStringAsFixed(1)} ج.ب رام';
    }
    return '$ramMb م.ب رام';
  }

  static String formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatProcessingTime(Duration duration) {
    if (duration.inMilliseconds < 1000) {
      return '${duration.inMilliseconds} مللي ثانية';
    }
    final secs = duration.inMilliseconds / 1000.0;
    if (secs < 60) {
      return '${secs.toStringAsFixed(1)} ثانية';
    }
    final m = duration.inMinutes;
    final s = duration.inSeconds % 60;
    return '$m د $s ث';
  }

  static String formatSrtTimestamp(Duration d) {
    final ms = d.inMilliseconds.clamp(0, 359999999);
    final h = (ms ~/ 3600000).toString().padLeft(2, '0');
    final m = ((ms % 3600000) ~/ 60000).toString().padLeft(2, '0');
    final s = ((ms % 60000) ~/ 1000).toString().padLeft(2, '0');
    final milli = (ms % 1000).toString().padLeft(3, '0');
    return '$h:$m:$s,$milli';
  }

  static String formatVttTimestamp(Duration d) {
    return formatSrtTimestamp(d).replaceAll(',', '.');
  }
}
