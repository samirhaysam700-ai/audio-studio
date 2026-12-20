import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/utils/formatters.dart';
import '../../data/services/export_service.dart';
import '../../domain/entities/transcript_record.dart';
import '../../domain/entities/transcription_segment.dart';
import '../controllers/history_controller.dart';

/// محرر نص متزامن مع مشغل الصوت، يدعم القفز بالوقت وتعديل المقاطع والتصدير بـ 5 صيغ.
class SyncedEditorScreen extends StatefulWidget {
  const SyncedEditorScreen({
    super.key,
    required this.record,
    required this.historyController,
    required this.exportService,
  });

  final TranscriptRecord record;
  final HistoryController historyController;
  final ExportService exportService;

  @override
  State<SyncedEditorScreen> createState() => _SyncedEditorScreenState();
}

class _SyncedEditorScreenState extends State<SyncedEditorScreen> {
  final AudioPlayer _player = AudioPlayer();
  late TranscriptRecord _record;
  late List<TranscriptionSegment> _segments;
  late TextEditingController _fullTextController;

  bool _audioLoaded = false;
  bool _audioUnavailable = false;
  bool _fullTextMode = false;
  bool _hasUnsavedChanges = false;
  bool _isExporting = false;

  Duration _position = Duration.zero;
  Duration _totalDuration = Duration.zero;
  bool _isPlaying = false;
  double _speed = 1.0;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
    _segments = List<TranscriptionSegment>.from(_record.segments);
    _fullTextController = TextEditingController(text: _record.fullText);
    _totalDuration = _record.audioDuration;
    _initAudio();
  }

  Future<void> _initAudio() async {
    final file = File(_record.audioPath);
    if (!await file.exists()) {
      if (mounted) setState(() => _audioUnavailable = true);
      return;
    }

    try {
      final duration = await _player.setFilePath(_record.audioPath);
      _posSub = _player.positionStream.listen((pos) {
        if (mounted) setState(() => _position = pos);
      });
      _durSub = _player.durationStream.listen((dur) {
        if (dur != null && mounted) setState(() => _totalDuration = dur);
      });
      _stateSub = _player.playerStateStream.listen((state) {
        if (mounted) {
          setState(() => _isPlaying = state.playing);
        }
      });
      if (mounted) {
        setState(() {
          _audioLoaded = true;
          if (duration != null) _totalDuration = duration;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _audioUnavailable = true);
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    _fullTextController.dispose();
    super.dispose();
  }

  int get _activeSegmentIndex {
    if (_segments.isEmpty) return -1;
    final posMs = _position.inMilliseconds;
    for (var i = 0; i < _segments.length; i++) {
      final seg = _segments[i];
      if (posMs >= seg.start.inMilliseconds &&
          posMs <= seg.end.inMilliseconds) {
        return i;
      }
    }
    return -1;
  }

  Future<void> _seekTo(Duration target, {bool playAfter = true}) async {
    if (!_audioLoaded) return;
    final clamped = Duration(
      milliseconds: target.inMilliseconds.clamp(
        0,
        _totalDuration.inMilliseconds > 0
            ? _totalDuration.inMilliseconds
            : target.inMilliseconds,
      ),
    );
    await _player.seek(clamped);
    if (playAfter && !_isPlaying) {
      unawaited(_player.play());
    }
  }

  Future<void> _cycleSpeed() async {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final nextIdx = (speeds.indexOf(_speed) + 1) % speeds.length;
    final next = speeds[nextIdx];
    await _player.setSpeed(next);
    setState(() => _speed = next);
  }

  Future<void> _saveChanges() async {
    final updatedText = _fullTextMode
        ? _fullTextController.text.trim()
        : (_segments.isNotEmpty
            ? _segments.map((s) => s.text).join('\n')
            : _fullTextController.text.trim());

    final updated = _record.copyWith(
      fullText: updatedText,
      segments: _segments,
      updatedAt: DateTime.now(),
    );
    await widget.historyController.updateRecord(updated);
    if (mounted) {
      setState(() {
        _record = updated;
        _fullTextController.text = updatedText;
        _hasUnsavedChanges = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ التعديلات في السجل المحلي.')),
      );
    }
  }

  Future<void> _editSegmentDialog(int idx) async {
    final seg = _segments[idx];
    final textCtrl = TextEditingController(text: seg.text);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تعديل المقطع (${Formatters.formatDuration(seg.start)})'),
        content: TextField(
          controller: textCtrl,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'عدّل نص المقطع...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
            child: const Text('تطبيق'),
          ),
        ],
      ),
    );
    textCtrl.dispose();

    if (updated != null && updated != seg.text) {
      setState(() {
        _segments[idx] = seg.copyWith(text: updated);
        _fullTextController.text = _segments.map((s) => s.text).join('\n');
        _hasUnsavedChanges = true;
      });
    }
  }

  Future<void> _showExportSheet() async {
    if (_hasUnsavedChanges) {
      await _saveChanges();
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تصدير ومشاركة التفريغ',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                ...ExportFormat.values.map(
                  (fmt) => ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        fmt.label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text(fmt.arabicDescription),
                    subtitle: Text('.${fmt.extension}'),
                    trailing: const Icon(Icons.share_rounded),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _runExport(fmt);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _runExport(ExportFormat format) async {
    setState(() => _isExporting = true);
    try {
      await widget.exportService.exportAndShare(_record, format);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر التصدير (${format.label}): $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeIdx = _activeSegmentIndex;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _record.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: _fullTextMode ? 'عرض المقاطع المتزامنة' : 'تحرير النص الكامل',
            onPressed: () => setState(() => _fullTextMode = !_fullTextMode),
            icon: Icon(
              _fullTextMode
                  ? Icons.format_list_bulleted_rounded
                  : Icons.edit_note_rounded,
            ),
          ),
          if (_hasUnsavedChanges)
            IconButton(
              tooltip: 'حفظ التعديلات',
              onPressed: _saveChanges,
              icon: Icon(Icons.save_rounded, color: cs.primary),
            ),
          IconButton(
            tooltip: 'نسخ الكل',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _fullTextController.text));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم نسخ النص الكامل.')),
              );
            },
            icon: const Icon(Icons.copy_rounded),
          ),
          IconButton(
            tooltip: 'تصدير (TXT / DOCX / PDF / SRT / VTT)',
            onPressed: _isExporting ? null : _showExportSheet,
            icon: _isExporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildPlayerBar(cs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Chip(
                  label: Text(
                    _record.modelDisplayName,
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                Chip(
                  label: Text(
                    'وقت المعالجة: ${Formatters.formatProcessingTime(_record.processingTime)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          Expanded(
            child: _fullTextMode || _segments.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      controller: _fullTextController,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(fontSize: 16, height: 1.8),
                      decoration: const InputDecoration(
                        hintText: 'اكتب أو عدّل النص هنا...',
                      ),
                      onChanged: (_) {
                        if (!_hasUnsavedChanges) {
                          setState(() => _hasUnsavedChanges = true);
                        }
                      },
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _segments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final seg = _segments[idx];
                      final isActive = idx == activeIdx;
                      return Card(
                        color: isActive
                            ? cs.primary.withValues(alpha: 0.16)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: isActive
                                ? cs.primary
                                : Colors.white.withValues(alpha: 0.06),
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => _seekTo(seg.start),
                          onLongPress: () => _editSegmentDialog(idx),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? cs.primary
                                        : cs.primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    Formatters.formatDuration(seg.start),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          isActive ? cs.onPrimary : cs.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    seg.text,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      height: 1.65,
                                      fontWeight: isActive
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'تعديل المقطع',
                                  onPressed: () => _editSegmentDialog(idx),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBar(ColorScheme cs) {
    if (_audioUnavailable) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Text(
          'ملف الصوت الأصلي غير متاح للتشغيل، لكن يمكنك تعديل وتصدير النص بالكامل.',
          style: TextStyle(fontSize: 12.5),
        ),
      );
    }

    final maxMs = _totalDuration.inMilliseconds > 0
        ? _totalDuration.inMilliseconds.toDouble()
        : 1.0;
    final currentMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          children: [
            Slider(
              value: currentMs,
              max: maxMs,
              onChanged: _audioLoaded
                  ? (v) => _seekTo(
                        Duration(milliseconds: v.round()),
                        playAfter: false,
                      )
                  : null,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  Formatters.formatDuration(_position),
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'رجوع 5 ثوانٍ',
                      onPressed: _audioLoaded
                          ? () => _seekTo(
                                _position - const Duration(seconds: 5),
                                playAfter: false,
                              )
                          : null,
                      icon: const Icon(Icons.replay_5_rounded),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: const EdgeInsets.all(12),
                      ),
                      onPressed: !_audioLoaded
                          ? null
                          : () {
                              if (_isPlaying) {
                                _player.pause();
                              } else {
                                _player.play();
                              }
                            },
                      child: Icon(
                        _isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: 'تقديم 5 ثوانٍ',
                      onPressed: _audioLoaded
                          ? () => _seekTo(
                                _position + const Duration(seconds: 5),
                                playAfter: false,
                              )
                          : null,
                      icon: const Icon(Icons.forward_5_rounded),
                    ),
                    TextButton(
                      onPressed: _audioLoaded ? _cycleSpeed : null,
                      child: Text('${_speed}x'),
                    ),
                  ],
                ),
                Text(
                  Formatters.formatDuration(_totalDuration),
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
