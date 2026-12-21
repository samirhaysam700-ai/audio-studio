import 'dart:io';

/// تصنيف أخطاء التطبيق برسائل عربية واضحة للمستخدم.
enum FailureCode {
  modelNotDownloaded,
  modelLoadFailed,
  invalidAudioFormat,
  audioConversionFailed,
  transcriptionFailed,
  transcriptionCancelled,
  insufficientMemory,
  networkUnavailable,
  apiKeyMissing,
  apiKeyInvalid,
  rateLimited,
  fileTooLarge,
  permissionDenied,
  storageError,
  unknown,
}

class AppFailure implements Exception {
  const AppFailure({
    required this.code,
    required this.arabicMessage,
    this.technicalDetails,
  });

  final FailureCode code;
  final String arabicMessage;
  final String? technicalDetails;

  @override
  String toString() => arabicMessage;
}

/// يحول الاستثناءات التقنية إلى رسائل خطأ عربية مفهومة.
abstract final class ArabicErrorMapper {
  static AppFailure map(Object error) {
    if (error is AppFailure) return error;

    final raw = error.toString();
    final lower = raw.toLowerCase();

    if (lower.contains('cancel')) {
      return AppFailure(
        code: FailureCode.transcriptionCancelled,
        arabicMessage: 'تم إلغاء العملية.',
        technicalDetails: raw,
      );
    }
    if (error is SocketException ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection errored') ||
        lower.contains('connection timeout') ||
        lower.contains('network')) {
      return AppFailure(
        code: FailureCode.networkUnavailable,
        arabicMessage: 'تعذر الاتصال بالإنترنت. تحقق من الشبكة وحاول مرة أخرى.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('out of memory') ||
        lower.contains('bad_alloc') ||
        lower.contains('oom')) {
      return AppFailure(
        code: FailureCode.insufficientMemory,
        arabicMessage:
            'ذاكرة الجهاز (الرام) غير كافية لهذا النموذج. جرّب نموذجاً أصغر.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('permission')) {
      return AppFailure(
        code: FailureCode.permissionDenied,
        arabicMessage: 'يلزم منح الإذن المطلوب للمتابعة.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('no space') || lower.contains('enospc')) {
      return AppFailure(
        code: FailureCode.storageError,
        arabicMessage: 'مساحة التخزين غير كافية على الجهاز.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('401') || lower.contains('unauthorized')) {
      return AppFailure(
        code: FailureCode.apiKeyInvalid,
        arabicMessage: 'مفتاح API غير صالح. يرجى التحقق منه في الإعدادات.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('429') || lower.contains('rate limit')) {
      return AppFailure(
        code: FailureCode.rateLimited,
        arabicMessage: 'تم تجاوز حد الطلبات المسموح به. انتظر قليلاً ثم أعد المحاولة.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('413') || lower.contains('too large')) {
      return AppFailure(
        code: FailureCode.fileTooLarge,
        arabicMessage: 'حجم الملف أكبر من الحد المسموح به.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('content://')) {
      return AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage:
            'تعذر الوصول المباشر إلى الملف من هذا التطبيق. احفظه على الجهاز ثم اختره مجدداً.',
        technicalDetails: raw,
      );
    }
    if (lower.contains('ggml') ||
        lower.contains('corrupt') ||
        lower.contains('magic') ||
        lower.contains('invalid model')) {
      return AppFailure(
        code: FailureCode.modelLoadFailed,
        arabicMessage:
            'ملف النموذج تالف أو غير مكتمل. افتح مدير النماذج واضغط "إعادة التحميل".',
        technicalDetails: raw,
      );
    }
    if (lower.contains('invalid wav') || lower.contains('format')) {
      return AppFailure(
        code: FailureCode.invalidAudioFormat,
        arabicMessage: 'صيغة الملف الصوتي غير مدعومة أو الملف تالف.',
        technicalDetails: raw,
      );
    }

    return AppFailure(
      code: FailureCode.unknown,
      arabicMessage: 'حدث خطأ غير متوقع أثناء المعالجة. يرجى المحاولة مرة أخرى.',
      technicalDetails: raw,
    );
  }
}
