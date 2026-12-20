import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart'
    show WhisperAudio, WhisperVad;

class SpeechChunkSpan {
  const SpeechChunkSpan({
    required this.startSample,
    required this.endSample,
    required this.sampleRate,
  });

  final int startSample;
  final int endSample;
  final int sampleRate;

  Duration get start =>
      Duration(milliseconds: ((startSample / sampleRate) * 1000).round());

  Duration get end =>
      Duration(milliseconds: ((endSample / sampleRate) * 1000).round());

  Duration get duration => end - start;
}

class PreparedWavChunk {
  const PreparedWavChunk({
    required this.wavPath,
    required this.offset,
    required this.duration,
  });

  final String wavPath;
  final Duration offset;
  final Duration duration;
}

/// خدمة اكتشاف النشاط الصوتي (VAD) وتقسيم الملفات الصوتية الطويلة إلى مقاطع كلامية متزنة.
class VadChunkingService {
  static const int sampleRate = 16000;

  /// يكتشف مقاطع الكلام في الصوت (باستخدام Silero VAD إذا توفر، أو كاشف طاقة RMS مدمج).
  static List<SpeechChunkSpan> detectSpeechChunks(
    Float32List pcm16k, {
    String? sileroVadModelPath,
    Duration maxChunkDuration = const Duration(minutes: 4),
    double rmsThreshold = 0.014,
  }) {
    if (pcm16k.isEmpty) return const [];

    final maxSamples = maxChunkDuration.inSeconds * sampleRate;
    List<SpeechChunkSpan> rawSpans = [];

    if (sileroVadModelPath != null && File(sileroVadModelPath).existsSync()) {
      WhisperVad? vad;
      try {
        vad = WhisperVad.load(sileroVadModelPath, useGpu: false, threads: 2);
        final segs = vad.segments(
          pcm16k,
          threshold: 0.45,
          minSpeechMs: 250,
          minSilenceMs: 350,
          maxSpeechSeconds: maxChunkDuration.inSeconds.toDouble(),
          speechPadMs: 120,
        );
        rawSpans = segs
            .map(
              (s) => SpeechChunkSpan(
                startSample:
                    ((s.start.inMilliseconds / 1000.0) * sampleRate)
                        .round()
                        .clamp(0, pcm16k.length),
                endSample: ((s.end.inMilliseconds / 1000.0) * sampleRate)
                    .round()
                    .clamp(0, pcm16k.length),
                sampleRate: sampleRate,
              ),
            )
            .where((s) => s.endSample > s.startSample)
            .toList();
      } catch (_) {
        rawSpans = [];
      } finally {
        vad?.dispose();
      }
    }

    if (rawSpans.isEmpty) {
      rawSpans = detectSpeechByRmsEnergy(
        pcm16k,
        rmsThreshold: rmsThreshold,
      );
    }

    if (rawSpans.isEmpty) {
      // Fallback: split evenly by maxSamples
      return _splitSpanToMax(
        SpeechChunkSpan(
          startSample: 0,
          endSample: pcm16k.length,
          sampleRate: sampleRate,
        ),
        maxSamples,
      );
    }

    return mergeSpansIntoBalancedChunks(
      rawSpans,
      maxChunkSamples: maxSamples,
      maxGapSamples: sampleRate * 2,
    );
  }

  /// كاشف نشاط صوتي محلي يعتمد على طاقة RMS لتخطي فترات الصمت الطويلة بدون تحميل أي نموذج إضافي.
  static List<SpeechChunkSpan> detectSpeechByRmsEnergy(
    Float32List pcm16k, {
    double rmsThreshold = 0.014,
    int frameMs = 30,
    int minSilenceMs = 450,
    int padMs = 150,
  }) {
    if (pcm16k.isEmpty) return const [];
    final frameSize = (sampleRate * frameMs) ~/ 1000;
    final minSilenceFrames = (minSilenceMs / frameMs).ceil();
    final padSamples = (sampleRate * padMs) ~/ 1000;

    final spans = <SpeechChunkSpan>[];
    int? speechStart;
    var silenceCount = 0;

    for (var pos = 0; pos < pcm16k.length; pos += frameSize) {
      final end = math.min(pos + frameSize, pcm16k.length);
      var sumSq = 0.0;
      for (var i = pos; i < end; i++) {
        final v = pcm16k[i];
        sumSq += v * v;
      }
      final rms = math.sqrt(sumSq / math.max(1, end - pos));
      final isSpeech = rms >= rmsThreshold;

      if (isSpeech) {
        speechStart ??= math.max(0, pos - padSamples);
        silenceCount = 0;
      } else if (speechStart != null) {
        silenceCount++;
        if (silenceCount >= minSilenceFrames) {
          final speechEnd = math.min(
            pcm16k.length,
            pos - (silenceCount - 1) * frameSize + padSamples,
          );
          if (speechEnd > speechStart) {
            spans.add(
              SpeechChunkSpan(
                startSample: speechStart,
                endSample: speechEnd,
                sampleRate: sampleRate,
              ),
            );
          }
          speechStart = null;
          silenceCount = 0;
        }
      }
    }

    if (speechStart != null) {
      spans.add(
        SpeechChunkSpan(
          startSample: speechStart,
          endSample: pcm16k.length,
          sampleRate: sampleRate,
        ),
      );
    }

    return spans;
  }

  /// يدمج المقاطع الكلامية المتقاربة في كتل لا تتجاوز الحد الأقصى للمدة.
  static List<SpeechChunkSpan> mergeSpansIntoBalancedChunks(
    List<SpeechChunkSpan> spans, {
    required int maxChunkSamples,
    required int maxGapSamples,
  }) {
    if (spans.isEmpty) return const [];
    final merged = <SpeechChunkSpan>[];
    var currentStart = spans.first.startSample;
    var currentEnd = spans.first.endSample;

    void flushCurrent() {
      merged.addAll(
        _splitSpanToMax(
          SpeechChunkSpan(
            startSample: currentStart,
            endSample: currentEnd,
            sampleRate: sampleRate,
          ),
          maxChunkSamples,
        ),
      );
    }

    for (var i = 1; i < spans.length; i++) {
      final next = spans[i];
      final gap = next.startSample - currentEnd;
      final combinedLen = next.endSample - currentStart;

      if (gap <= maxGapSamples && combinedLen <= maxChunkSamples) {
        currentEnd = math.max(currentEnd, next.endSample);
      } else {
        flushCurrent();
        currentStart = next.startSample;
        currentEnd = next.endSample;
      }
    }
    flushCurrent();
    return merged;
  }

  static List<SpeechChunkSpan> _splitSpanToMax(
    SpeechChunkSpan span,
    int maxSamples,
  ) {
    final result = <SpeechChunkSpan>[];
    var cursor = span.startSample;
    while (cursor < span.endSample) {
      final nextEnd = math.min(cursor + maxSamples, span.endSample);
      result.add(
        SpeechChunkSpan(
          startSample: cursor,
          endSample: nextEnd,
          sampleRate: span.sampleRate,
        ),
      );
      cursor = nextEnd;
    }
    return result;
  }

  /// يحفظ شريحة PCM Float32 كملف WAV 16kHz 16-bit Mono قياسي.
  static Uint8List encodePcm16kToWavBytes(Float32List samples) {
    final dataLength = samples.length * 2;
    final buffer = ByteData(44 + dataLength);

    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        buffer.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    buffer.setUint32(4, 36 + dataLength, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little); // PCM header size
    buffer.setUint16(20, 1, Endian.little); // PCM format
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
    buffer.setUint16(32, 2, Endian.little); // Block align
    buffer.setUint16(34, 16, Endian.little); // Bits per sample
    writeAscii(36, 'data');
    buffer.setUint32(40, dataLength, Endian.little);

    var byteOffset = 44;
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      final intSample = (clamped * 32767.0).round().clamp(-32768, 32767);
      buffer.setInt16(byteOffset, intSample, Endian.little);
      byteOffset += 2;
    }

    return buffer.buffer.asUint8List();
  }

  /// يجهز ملفات WAV مقطّعة للملفات الطويلة أو عند تفعيل VAD.
  Future<List<PreparedWavChunk>> splitWavFileIfNeeded(
    String wavPath, {
    required bool enableVad,
    String? sileroVadModelPath,
    Duration maxChunkDuration = const Duration(minutes: 4),
  }) async {
    final pcm = await WhisperAudio.readWav(File(wavPath));
    final totalDuration = Duration(
      milliseconds: ((pcm.length / sampleRate) * 1000).round(),
    );

    if (!enableVad && totalDuration <= maxChunkDuration) {
      return [
        PreparedWavChunk(
          wavPath: wavPath,
          offset: Duration.zero,
          duration: totalDuration,
        ),
      ];
    }

    final spans = detectSpeechChunks(
      pcm,
      sileroVadModelPath: sileroVadModelPath,
      maxChunkDuration: maxChunkDuration,
    );

    if (spans.length <= 1 &&
        spans.isNotEmpty &&
        spans.first.startSample == 0 &&
        spans.first.endSample == pcm.length) {
      return [
        PreparedWavChunk(
          wavPath: wavPath,
          offset: Duration.zero,
          duration: totalDuration,
        ),
      ];
    }

    final tempDir = await getTemporaryDirectory();
    final chunkDir = Directory(
      p.join(
        tempDir.path,
        'audio_studio_chunks_${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    await chunkDir.create(recursive: true);

    final outputs = <PreparedWavChunk>[];
    for (var i = 0; i < spans.length; i++) {
      final span = spans[i];
      final slice = Float32List.sublistView(
        pcm,
        span.startSample,
        span.endSample,
      );
      final bytes = encodePcm16kToWavBytes(slice);
      final outPath = p.join(chunkDir.path, 'chunk_$i.wav');
      await File(outPath).writeAsBytes(bytes, flush: true);
      outputs.add(
        PreparedWavChunk(
          wavPath: outPath,
          offset: span.start,
          duration: span.duration,
        ),
      );
    }
    return outputs;
  }
}
