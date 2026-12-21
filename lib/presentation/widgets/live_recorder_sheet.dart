import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../core/utils/formatters.dart';

class LiveRecorderSheet extends StatefulWidget {
  const LiveRecorderSheet({super.key});

  @override
  State<LiveRecorderSheet> createState() => _LiveRecorderSheetState();
}

class _LiveRecorderSheetState extends State<LiveRecorderSheet> {
  final AudioRecorder _recorder = AudioRecorder();
  bool _isRecording = false;
  bool _isPaused = false;
  Duration _elapsed = Duration.zero;
  double _amplitudeDb = -60;
  String? _error;
  Timer? _timer;
  StreamSubscription<Amplitude>? _ampSub;

  @override
  void dispose() {
    _timer?.cancel();
    _ampSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    setState(() => _error = null);
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      setState(() => _error = 'يرجى منح إذن الميكروفون للتسجيل المباشر.');
      return;
    }

    try {
      final docs = await getApplicationDocumentsDirectory();
      final recDir = Directory(p.join(docs.path, 'recordings'));
      if (!await recDir.exists()) {
        await recDir.create(recursive: true);
      }
      final filePath = p.join(
        recDir.path,
        'تسجيل_${DateTime.now().millisecondsSinceEpoch}.wav',
      );

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: filePath,
      );

      _elapsed = Duration.zero;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_isPaused && mounted) {
          setState(() => _elapsed += const Duration(seconds: 1));
        }
      });

      _ampSub = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 140))
          .listen((amp) {
        if (mounted) {
          setState(() => _amplitudeDb = amp.current);
        }
      });

      setState(() {
        _isRecording = true;
        _isPaused = false;
      });
    } catch (e) {
      setState(() => _error = 'تعذر بدء التسجيل: $e');
    }
  }

  Future<void> _togglePause() async {
    if (!_isRecording) return;
    try {
      if (_isPaused) {
        await _recorder.resume();
        if (mounted) setState(() => _isPaused = false);
      } else {
        await _recorder.pause();
        if (mounted) setState(() => _isPaused = true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تغيير حالة التسجيل: $e');
    }
  }

  Future<void> _stopAndReturn() async {
    _timer?.cancel();
    await _ampSub?.cancel();
    String? path;
    try {
      path = await _recorder.stop();
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ التسجيل: $e');
      return;
    }
    if (mounted) {
      Navigator.of(context).pop(path);
    }
  }

  Future<void> _cancelAndClose() async {
    _timer?.cancel();
    await _ampSub?.cancel();
    if (_isRecording) {
      try {
        final path = await _recorder.stop();
        if (path != null) {
          final f = File(path);
          if (await f.exists()) await f.delete();
        }
      } catch (_) {}
    }
    if (mounted) {
      Navigator.of(context).pop(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final normalizedLevel = ((_amplitudeDb + 60) / 60).clamp(0.05, 1.0);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'تسجيل صوتي مباشر (16kHz WAV)',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 84 + (normalizedLevel * 28),
              height: 84 + (normalizedLevel * 28),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (_isRecording && !_isPaused ? cs.error : cs.primary)
                    .withValues(alpha: 0.18),
              ),
              child: Center(
                child: CircleAvatar(
                  radius: 34,
                  backgroundColor:
                      _isRecording && !_isPaused ? cs.error : cs.primary,
                  child: Icon(
                    _isRecording ? Icons.mic_rounded : Icons.mic_none_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              Formatters.formatDuration(_elapsed),
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              !_isRecording
                  ? 'اضغط بدء لتسجيل صوتك مباشرة ثم إضافته للتفريغ'
                  : (_isPaused ? 'التسجيل متوقف مؤقتاً' : 'جاري التسجيل...'),
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: cs.error, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 22),
            if (!_isRecording)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _cancelAndClose,
                      child: const Text('إغلاق'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _startRecording,
                      icon: const Icon(Icons.fiber_manual_record_rounded),
                      label: const Text('بدء التسجيل'),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'إلغاء وحذف',
                    onPressed: _cancelAndClose,
                    icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _togglePause,
                      icon: Icon(
                        _isPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                      ),
                      label: Text(_isPaused ? 'استئناف' : 'إيقاف مؤقت'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _stopAndReturn,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('إنهاء وحفظ'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
