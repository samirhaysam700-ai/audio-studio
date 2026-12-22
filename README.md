# Audio Studio

تطبيق أندرويد مجاني واحترافي بـ Flutter لتحويل الصوت والفيديو إلى نص، بواجهة عربية RTL وتصميم Material 3 ووضع ليلي، بدون إعلانات وبدون سيرفر خاص.

## المعمارية والمحركات
- **Clean Architecture** مع واجهة موحدة `TranscriptionEngine` وسجل إضافات مستقل (`EngineRegistry`).
- **Whisper أوفلاين (`whisper_cpp_flutter_plus`)**: نماذج متعددة اللغات فقط (`tiny`, `base`, `small`, `medium`, `large-v3-turbo Q5_0`) بالإضافة لنموذج `Silero VAD v6.2`.
- **sherpa-onnx أوفلاين (`sherpa_onnx`)**: نموذج `Qwen3-ASR 0.6B Int8` العربي متعدد اللغات عبر ONNX Runtime.
- **ElevenLabs أونلاين (اختياري)**: `scribe_v3` و `scribe_v2` عبر `POST https://api.elevenlabs.io/v1/speech-to-text` مع دعم الطوابع الزمنية وتمييز المتحدثين (Diarization) وتخزين مفتاح API مشفراً في Android Keystore (`flutter_secure_storage`).
- **Cohere أونلاين (اختياري)**: `cohere-transcribe-2.0` و `cohere-transcribe-2.0-nano` عبر `POST https://api.cohere.com/v2/audio/transcriptions` مع تخزين مفتاح API مشفراً في Android Keystore (`flutter_secure_storage`).

## المميزات
- مدير نماذج كامل (تحميل، إلغاء، حذف، عرض الحجم والرام، واقتراح ذكي للنموذج الأنسب حسب رام الجهاز).
- شاشة **مقارنة** لتفريغ نفس المقطع بأكثر من نموذج وعرض النص والزمن ومعامل السرعة (RTF).
- تحويل `mp3, wav, m4a, ogg, opus, aac, flac, mp4` إلى WAV Mono 16kHz عبر FFmpeg.
- VAD وتقسيم الملفات الطويلة تلقائياً مع دمج الطوابع الزمنية بدقة.
- استقبال رسائل واتساب الصوتية والفيديو بالمشاركة المباشرة (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`).
- تسجيل صوتي مباشر (16kHz WAV) وطابور ملفات متعدد.
- محرر نص متزامن مع مشغل الصوت (`just_audio`) مع القفز بالوقت وتعديل المقاطع.
- تصدير بصيغ `TXT`, `DOCX` (RTL), `PDF` عربي (`NotoNaskhArabic`), `SRT`, `VTT`.
- سجل محلي بقاعدة بيانات SQLite مع بحث فوري.

## توقيع APK عبر GitHub Actions
يعمل سير العمل `.github/workflows/build.yml` تلقائياً عند كل Push:
- لبناء APK موقّع بمفتاح الإنتاج الدائم، أضف الأسرار التالية في إعدادات المستودع (`Settings → Secrets and variables → Actions`):
  - `KEYSTORE_BASE64`
  - `KEYSTORE_PASSWORD`
  - `KEY_ALIAS`
  - `KEY_PASSWORD`
- في حال عدم إعداد الأسرار، يولّد الـ CI مفتاح توقيع Release مؤقتاً ويبني APK موقّعاً وجاهزاً للتثبيت مع التحقق عبر `apksigner`.
