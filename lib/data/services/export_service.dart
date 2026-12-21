import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../core/utils/formatters.dart';
import '../../domain/entities/transcript_record.dart';

enum ExportFormat {
  txt('TXT', 'txt', 'نص عادي'),
  docx('DOCX', 'docx', 'مستند Word (RTL)'),
  pdf('PDF', 'pdf', 'ملف PDF عربي'),
  srt('SRT', 'srt', 'ترجمة SubRip'),
  vtt('VTT', 'vtt', 'ترجمة WebVTT');

  const ExportFormat(this.label, this.extension, this.arabicDescription);

  final String label;
  final String extension;
  final String arabicDescription;
}

/// خدمة تصدير التفريغ النصي بصيغ TXT و DOCX و PDF عربي و SRT و VTT ومشاركتها.
class ExportService {
  static String buildTxt(TranscriptRecord record) {
    final buf = StringBuffer()
      ..writeln(record.title)
      ..writeln('النموذج: ${record.modelDisplayName}')
      ..writeln(
        'التاريخ: ${DateFormat('yyyy-MM-dd HH:mm').format(record.createdAt)}',
      )
      ..writeln('----------------------------------------')
      ..writeln()
      ..writeln(record.fullText.trim());

    if (record.segments.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('--- المقاطع الزمنية ---');
      for (final seg in record.segments) {
        buf.writeln(
          '[${Formatters.formatDuration(seg.start)} - ${Formatters.formatDuration(seg.end)}] ${seg.text}',
        );
      }
    }
    return buf.toString();
  }

  static String buildSrt(TranscriptRecord record) {
    final segments = record.segments;
    if (segments.isEmpty) {
      final end = record.audioDuration > Duration.zero
          ? record.audioDuration
          : const Duration(seconds: 5);
      return '1\n${Formatters.formatSrtTimestamp(Duration.zero)} --> ${Formatters.formatSrtTimestamp(end)}\n${record.fullText.trim()}\n';
    }

    final buf = StringBuffer();
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      buf
        ..writeln(i + 1)
        ..writeln(
          '${Formatters.formatSrtTimestamp(seg.start)} --> ${Formatters.formatSrtTimestamp(seg.end)}',
        )
        ..writeln(seg.text.trim())
        ..writeln();
    }
    return buf.toString();
  }

  static String buildVtt(TranscriptRecord record) {
    final buf = StringBuffer()..writeln('WEBVTT')..writeln();
    final segments = record.segments;
    if (segments.isEmpty) {
      final end = record.audioDuration > Duration.zero
          ? record.audioDuration
          : const Duration(seconds: 5);
      buf
        ..writeln(
          '${Formatters.formatVttTimestamp(Duration.zero)} --> ${Formatters.formatVttTimestamp(end)}',
        )
        ..writeln(record.fullText.trim())
        ..writeln();
      return buf.toString();
    }

    for (final seg in segments) {
      buf
        ..writeln(
          '${Formatters.formatVttTimestamp(seg.start)} --> ${Formatters.formatVttTimestamp(seg.end)}',
        )
        ..writeln(seg.text.trim())
        ..writeln();
    }
    return buf.toString();
  }

  /// ينشئ ملف DOCX (OOXML) صالح مع خصائص RTL عربية (`<w:bidi/>` و `<w:rtl/>`).
  static Uint8List buildDocxBytes(TranscriptRecord record) {
    String escapeXml(String input) {
      return input
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .replaceAll('"', '&quot;')
          .replaceAll("'", '&apos;');
    }

    String rtlParagraph(
      String text, {
      bool bold = false,
      int fontSizeHalfPt = 24,
    }) {
      final boldTag = bold ? '<w:b/><w:bCs/>' : '';
      return '<w:p>'
          '<w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr>'
          '<w:r>'
          '<w:rPr><w:rtl/>$boldTag'
          '<w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/>'
          '<w:sz w:val="$fontSizeHalfPt"/><w:szCs w:val="$fontSizeHalfPt"/>'
          '</w:rPr>'
          '<w:t xml:space="preserve">${escapeXml(text)}</w:t>'
          '</w:r>'
          '</w:p>';
    }

    final bodyBuffer = StringBuffer()
      ..write(rtlParagraph(record.title, bold: true, fontSizeHalfPt: 34))
      ..write(
        rtlParagraph(
          'النموذج: ${record.modelDisplayName} | المدة: ${Formatters.formatDuration(record.audioDuration)} | التاريخ: ${DateFormat('yyyy-MM-dd HH:mm').format(record.createdAt)}',
          fontSizeHalfPt: 20,
        ),
      )
      ..write(rtlParagraph(''))
      ..write(rtlParagraph('النص الكامل', bold: true, fontSizeHalfPt: 28));

    for (final line in record.fullText.split('\n')) {
      bodyBuffer.write(rtlParagraph(line.trim(), fontSizeHalfPt: 24));
    }

    if (record.segments.isNotEmpty) {
      bodyBuffer
        ..write(rtlParagraph(''))
        ..write(rtlParagraph('المقاطع الزمنية', bold: true, fontSizeHalfPt: 26));
      for (final seg in record.segments) {
        bodyBuffer.write(
          rtlParagraph(
            '[${Formatters.formatDuration(seg.start)} - ${Formatters.formatDuration(seg.end)}] ${seg.text}',
            fontSizeHalfPt: 22,
          ),
        );
      }
    }

    const contentTypesXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

    const rootRelsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

    final documentXml =
        '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    $bodyBuffer
    <w:sectPr><w:bidi/></w:sectPr>
  </w:body>
</w:document>''';

    final archive = Archive();
    void addTextFile(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    addTextFile('[Content_Types].xml', contentTypesXml);
    addTextFile('_rels/.rels', rootRelsXml);
    addTextFile('word/document.xml', documentXml);

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// ينشئ ملف PDF عربي كامل بترميز RTL وتشكيل حروف صحيح باستخدام خط NotoNaskhArabic.
  static Future<Uint8List> buildArabicPdfBytes(
    TranscriptRecord record, {
    ByteData? regularFontOverride,
    ByteData? boldFontOverride,
  }) async {
    final regularData = regularFontOverride ??
        await rootBundle.load('assets/fonts/NotoNaskhArabic-Regular.ttf');
    final boldData = boldFontOverride ??
        await rootBundle.load('assets/fonts/NotoNaskhArabic-Bold.ttf');

    final regularFont = pw.Font.ttf(regularData);
    final boldFont = pw.Font.ttf(boldData);

    final doc = pw.Document(
      title: record.title,
      author: 'Audio Studio',
    );

    final dateLabel = DateFormat('yyyy-MM-dd HH:mm').format(record.createdAt);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(
          base: regularFont,
          bold: boldFont,
          fontFallback: [pw.Font.helvetica()],
        ),
        header: (context) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(
                record.title,
                style: pw.TextStyle(
                  font: boldFont,
                  fontSize: 18,
                  color: PdfColors.teal900,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'النموذج: ${record.modelDisplayName}  |  المدة: ${Formatters.formatDuration(record.audioDuration)}  |  $dateLabel',
                style: pw.TextStyle(
                  font: regularFont,
                  fontSize: 10,
                  color: PdfColors.grey700,
                ),
              ),
              pw.Divider(color: PdfColors.grey400),
              pw.SizedBox(height: 6),
            ],
          ),
        ),
        footer: (context) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Audio Studio',
                style: pw.TextStyle(
                  font: regularFont,
                  fontSize: 9,
                  color: PdfColors.grey600,
                ),
              ),
              pw.Text(
                'صفحة ${context.pageNumber} من ${context.pagesCount}',
                style: pw.TextStyle(
                  font: regularFont,
                  fontSize: 9,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
        ),
        build: (context) {
          final widgets = <pw.Widget>[
            pw.Text(
              'النص الكامل',
              style: pw.TextStyle(font: boldFont, fontSize: 14),
            ),
            pw.SizedBox(height: 6),
            ...record.fullText.split('\n').map(
                  (paragraph) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 6),
                    child: pw.Text(
                      paragraph.trim(),
                      style: pw.TextStyle(
                        font: regularFont,
                        fontSize: 12.5,
                        lineSpacing: 5,
                      ),
                    ),
                  ),
                ),
          ];

          if (record.segments.isNotEmpty) {
            widgets
              ..add(pw.SizedBox(height: 14))
              ..add(
                pw.Text(
                  'المقاطع الزمنية',
                  style: pw.TextStyle(font: boldFont, fontSize: 13.5),
                ),
              )
              ..add(pw.SizedBox(height: 8));

            for (final seg in record.segments) {
              widgets.add(
                pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 6),
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Text(
                        '${Formatters.formatDuration(seg.start)} - ${Formatters.formatDuration(seg.end)}',
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 9.5,
                          color: PdfColors.teal800,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        seg.text,
                        style: pw.TextStyle(
                          font: regularFont,
                          fontSize: 11.5,
                          lineSpacing: 4,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
          }
          return widgets;
        },
      ),
    );

    return doc.save();
  }

  Future<File> exportToFile(
    TranscriptRecord record,
    ExportFormat format,
  ) async {
    final docs = await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(docs.path, 'exports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }

    final safeBase = record.title
        .replaceAll(RegExp(r'[^\w\u0600-\u06FF\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final fileName =
        '${safeBase.isEmpty ? 'transcript' : safeBase}_${DateTime.now().millisecondsSinceEpoch}.${format.extension}';
    final outFile = File(p.join(exportDir.path, fileName));

    switch (format) {
      case ExportFormat.txt:
        await outFile.writeAsString(buildTxt(record), encoding: utf8);
      case ExportFormat.srt:
        await outFile.writeAsString(buildSrt(record), encoding: utf8);
      case ExportFormat.vtt:
        await outFile.writeAsString(buildVtt(record), encoding: utf8);
      case ExportFormat.docx:
        final bytes = buildDocxBytes(record);
        await outFile.writeAsBytes(bytes, flush: true);
      case ExportFormat.pdf:
        final bytes = await buildArabicPdfBytes(record);
        await outFile.writeAsBytes(bytes, flush: true);
    }
    return outFile;
  }

  Future<File> exportAndShare(
    TranscriptRecord record,
    ExportFormat format,
  ) async {
    final file = await exportToFile(record, format);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        title: record.title,
        text: 'تم التصدير من Audio Studio (${format.label})',
      ),
    );
    return file;
  }
}
