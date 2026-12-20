import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:audio_studio/data/services/export_service.dart';
import 'package:audio_studio/domain/entities/transcript_record.dart';
import 'package:audio_studio/domain/entities/transcription_segment.dart';
import 'package:audio_studio/domain/services/vad_chunking_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sampleRecord = TranscriptRecord(
    id: 'rec-1',
    title: 'اجتماع الفريق الصباحي',
    audioPath: '/tmp/sample.wav',
    engineId: 'whisper_cpp',
    modelId: 'whisper-base',
    modelDisplayName: 'Whisper Base (متعدد اللغات)',
    detectedLanguage: 'ar',
    audioDuration: const Duration(seconds: 12),
    processingTime: const Duration(seconds: 3),
    fullText: 'السلام عليكم ورحمة الله وبركاته\nأهلاً بكم في أوديو ستوديو',
    segments: const [
      TranscriptionSegment(
        index: 0,
        start: Duration(seconds: 0),
        end: Duration(seconds: 5),
        text: 'السلام عليكم ورحمة الله وبركاته',
      ),
      TranscriptionSegment(
        index: 1,
        start: Duration(seconds: 5),
        end: Duration(seconds: 12),
        text: 'أهلاً بكم في أوديو ستوديو',
      ),
    ],
    createdAt: DateTime(2026, 12, 20, 12, 0),
    updatedAt: DateTime(2026, 12, 20, 12, 0),
  );

  group('Stage 5 Exports, VAD Chunking & History Serialization', () {
    test('Exports TXT, SRT, and VTT cleanly with timestamps', () {
      final txt = ExportService.buildTxt(sampleRecord);
      expect(txt, contains('اجتماع الفريق الصباحي'));
      expect(txt, contains('السلام عليكم'));

      final srt = ExportService.buildSrt(sampleRecord);
      expect(srt, contains('00:00:00,000 --> 00:00:05,000'));
      expect(srt, contains('00:00:05,000 --> 00:00:12,000'));

      final vtt = ExportService.buildVtt(sampleRecord);
      expect(vtt, startsWith('WEBVTT'));
      expect(vtt, contains('00:00:00.000 --> 00:00:05.000'));
    });

    test('Exports valid RTL OOXML DOCX archive containing Arabic text and bidi tags', () {
      final docxBytes = ExportService.buildDocxBytes(sampleRecord);
      final decoded = ZipDecoder().decodeBytes(docxBytes);
      final docEntry = decoded.findFile('word/document.xml');
      expect(docEntry, isNotNull);
      final xml = utf8.decode(docEntry!.content);
      expect(xml, contains('<w:bidi/>'));
      expect(xml, contains('<w:rtl/>'));
      expect(xml, contains('اجتماع الفريق الصباحي'));
    });

    test('Exports valid Arabic PDF using bundled NotoNaskhArabic TTF fonts', () async {
      final regularBytes =
          await File('assets/fonts/NotoNaskhArabic-Regular.ttf').readAsBytes();
      final boldBytes =
          await File('assets/fonts/NotoNaskhArabic-Bold.ttf').readAsBytes();

      final pdfBytes = await ExportService.buildArabicPdfBytes(
        sampleRecord,
        regularFontOverride: ByteData.sublistView(regularBytes),
        boldFontOverride: ByteData.sublistView(boldBytes),
      );
      expect(pdfBytes.length, greaterThan(1000));
      expect(ascii.decode(pdfBytes.sublist(0, 5)), '%PDF-');
    });

    test('RMS VAD detects distinct speech spans across silence and encodes valid WAV', () {
      const sr = VadChunkingService.sampleRate;
      final samples = Float32List(sr * 5); // 5 seconds
      // Speech from 0.5s to 1.5s and from 3.0s to 4.2s
      for (var i = (sr * 0.5).round(); i < (sr * 1.5).round(); i++) {
        samples[i] = 0.25;
      }
      for (var i = (sr * 3.0).round(); i < (sr * 4.2).round(); i++) {
        samples[i] = 0.30;
      }

      final spans = VadChunkingService.detectSpeechByRmsEnergy(samples);
      expect(spans.length, 2);

      final wavBytes = VadChunkingService.encodePcm16kToWavBytes(samples);
      expect(ascii.decode(wavBytes.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wavBytes.sublist(8, 12)), 'WAVE');
      expect(wavBytes.length, 44 + samples.length * 2);
    });

    test('TranscriptRecord round-trips cleanly through SQLite map', () {
      final map = sampleRecord.toDbMap();
      final restored = TranscriptRecord.fromDbMap(map);
      expect(restored.id, sampleRecord.id);
      expect(restored.title, sampleRecord.title);
      expect(restored.segments.length, 2);
      expect(restored.segments[1].text, 'أهلاً بكم في أوديو ستوديو');
    });
  });
}
