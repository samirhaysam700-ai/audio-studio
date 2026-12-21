import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/utils/formatters.dart';
import '../../domain/entities/audio_edit_options.dart';
import '../controllers/audio_editor_controller.dart';

/// شاشة استوديو تعديل الصوت: حذف السكتات، عزل الضوضاء وتنقية الصوت، فصل الصوت عن الموسيقى،
/// القص، رفع وتطبيع الصوت، تغيير السرعة، وتحويل الصيغ — أوفلاين بالكامل عبر FFmpeg.
class AudioEditorScreen extends StatefulWidget {
  const AudioEditorScreen({
    super.key,
    required this.controller,
    required this.onSendToTranscription,
  });

  final AudioEditorController controller;
  final void Function(String path, {String? displayName}) onSendToTranscription;

  @override
  State<AudioEditorScreen> createState() => _AudioEditorScreenState();
}

class _AudioEditorScreenState extends State<AudioEditorScreen> {
  final AudioPlayer _player = AudioPlayer();
  String? _playingPath;
  bool _isPlaying = false;
  StreamSubscription<PlayerState>? _playerSub;

  @override
  void initState() {
    super.initState();
    _playerSub = _player.playerStateStream.listen((state) {
      if (!mounted) return;
      final completed = state.processingState == ProcessingState.completed;
      setState(() {
        _isPlaying = state.playing && !completed;
        if (completed) _playingPath = null;
      });
    });
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay(String path) async {
    try {
      if (_playingPath == path && _isPlaying) {
        await _player.pause();
        return;
      }
      if (_playingPath != path) {
        await _player.setFilePath(path);
        _playingPath = path;
      }
      unawaited(_player.play());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تشغيل المقطع: $e')),
        );
      }
    }
  }

  IconData _toolIcon(AudioEditTool tool) {
    return switch (tool) {
      AudioEditTool.removeSilence => Icons.content_cut_rounded,
      AudioEditTool.denoiseEnhance => Icons.noise_aware_rounded,
      AudioEditTool.separateVocalsMusic => Icons.call_split_rounded,
      AudioEditTool.trim => Icons.straighten_rounded,
      AudioEditTool.volumeNormalize => Icons.volume_up_rounded,
      AudioEditTool.speedChange => Icons.speed_rounded,
      AudioEditTool.convertFormat => Icons.transform_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final c = widget.controller;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildSourceCard(context, cs, c),
            const SizedBox(height: 14),
            _buildToolSelector(context, cs, c),
            const SizedBox(height: 14),
            _buildToolSettingsCard(context, cs, c),
            const SizedBox(height: 14),
            if (c.errorMessage != null) ...[
              _buildErrorBanner(cs, c.errorMessage!),
              const SizedBox(height: 14),
            ],
            _buildActionButton(cs, c),
            if (c.lastResult != null) ...[
              const SizedBox(height: 18),
              _buildResultCard(context, cs, c, c.lastResult!),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _buildSourceCard(
    BuildContext context,
    ColorScheme cs,
    AudioEditorController c,
  ) {
    final info = c.inputInfo;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.tune_rounded, color: cs.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info?.displayName ?? 'استوديو تعديل الصوت (أوفلاين)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        info == null
                            ? 'اختر ملف صوت أو فيديو لحذف السكتات، عزل الضوضاء، فصل الموسيقى والمزيد.'
                            : '${Formatters.formatDuration(info.duration)} • ${info.isStereo ? 'ستيريو (${info.channels} قنوات)' : 'أحادي (Mono)'} • ${Formatters.formatBytes(info.sizeBytes)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: c.isProcessing ? null : c.pickFile,
                    icon: const Icon(Icons.audio_file_rounded, size: 18),
                    label: Text(info == null ? 'اختيار ملف صوتي' : 'تغيير الملف'),
                  ),
                ),
                if (info != null) ...[
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'تشغيل الأصل',
                    onPressed: () => _togglePlay(info.path),
                    icon: Icon(
                      _playingPath == info.path && _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.outlined(
                    tooltip: 'إرسال للتفريغ النصي',
                    onPressed: () {
                      widget.onSendToTranscription(
                        info.path,
                        displayName: info.displayName,
                      );
                    },
                    icon: const Icon(Icons.subtitles_rounded),
                  ),
                ],
              ],
            ),
            if (c.isProbing) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildToolSelector(
    BuildContext context,
    ColorScheme cs,
    AudioEditorController c,
  ) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: AudioEditTool.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tool = AudioEditTool.values[index];
          final selected = c.selectedTool == tool;
          return ChoiceChip(
            avatar: Icon(
              _toolIcon(tool),
              size: 17,
              color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
            ),
            label: Text(tool.arabicTitle),
            selected: selected,
            onSelected: c.isProcessing ? null : (_) => c.selectTool(tool),
          );
        },
      ),
    );
  }

  Widget _buildToolSettingsCard(
    BuildContext context,
    ColorScheme cs,
    AudioEditorController c,
  ) {
    final tool = c.selectedTool;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_toolIcon(tool), color: cs.primary, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tool.arabicTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tool.arabicSubtitle,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
            const Divider(height: 22),
            ...switch (tool) {
              AudioEditTool.removeSilence => _buildSilenceControls(cs, c),
              AudioEditTool.denoiseEnhance => _buildDenoiseControls(cs, c),
              AudioEditTool.separateVocalsMusic =>
                _buildSeparationControls(cs, c),
              AudioEditTool.trim => _buildTrimControls(cs, c),
              AudioEditTool.volumeNormalize => _buildVolumeControls(cs, c),
              AudioEditTool.speedChange => _buildSpeedControls(cs, c),
              AudioEditTool.convertFormat => _buildFormatOnlyControls(cs, c),
            },
            if (tool != AudioEditTool.convertFormat) ...[
              const SizedBox(height: 12),
              const Text(
                'صيغة الحفظ:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: OutputAudioFormat.values.map((fmt) {
                  return ChoiceChip(
                    label: Text(fmt.label, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    selected: c.outputFormat == fmt,
                    onSelected:
                        c.isProcessing ? null : (_) => c.setOutputFormat(fmt),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSilenceControls(ColorScheme cs, AudioEditorController c) {
    return [
      Text(
        'حساسية اعتبار الصوت "صمتاً": ${c.silenceThresholdDb.round()} dB',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      Slider(
        value: c.silenceThresholdDb,
        min: -55,
        max: -15,
        divisions: 40,
        label: '${c.silenceThresholdDb.round()} dB',
        onChanged: c.isProcessing ? null : c.setSilenceThresholdDb,
      ),
      Text(
        'أقل مدة سكتة تُحذف: ${c.minSilenceSeconds.toStringAsFixed(2)} ثانية',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      Slider(
        value: c.minSilenceSeconds,
        min: 0.2,
        max: 2.5,
        divisions: 23,
        label: '${c.minSilenceSeconds.toStringAsFixed(2)}s',
        onChanged: c.isProcessing ? null : c.setMinSilenceSeconds,
      ),
      Text(
        'الوقفة الطبيعية المتبقية: ${c.keepPaddingSeconds.toStringAsFixed(2)} ثانية',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      Slider(
        value: c.keepPaddingSeconds,
        min: 0.0,
        max: 0.5,
        divisions: 20,
        label: '${c.keepPaddingSeconds.toStringAsFixed(2)}s',
        onChanged: c.isProcessing ? null : c.setKeepPaddingSeconds,
      ),
    ];
  }

  List<Widget> _buildDenoiseControls(ColorScheme cs, AudioEditorController c) {
    return [
      const Text(
        'قوة عزل الضوضاء:',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: DenoiseStrength.values.map((s) {
          return ChoiceChip(
            label: Text(s.arabicLabel),
            selected: c.denoiseStrength == s,
            onSelected: c.isProcessing ? null : (_) => c.setDenoiseStrength(s),
          );
        }).toList(),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('عزل ترددات الكلام البشري (80Hz - 8kHz)'),
        subtitle: const Text('يزيل طنين المراوح والهواء والضوضاء الحادة'),
        value: c.denoiseBandpass,
        onChanged: c.isProcessing ? null : c.setDenoiseBandpass,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('تطبيع وتوضيح مستوى الصوت (Loudnorm)'),
        subtitle: const Text('يرفع الأجزاء الضعيفة ويوازن الصوت بشكل احترافي'),
        value: c.denoiseNormalize,
        onChanged: c.isProcessing ? null : c.setDenoiseNormalize,
      ),
    ];
  }

  List<Widget> _buildSeparationControls(
    ColorScheme cs,
    AudioEditorController c,
  ) {
    final isMono = c.inputInfo != null && !c.inputInfo!.isStereo;
    return [
      if (isMono)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.secondaryContainer.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'ملاحظة: هذا الملف أحادي القناة (Mono). يعمل استخراج وتنقية الصوت البشري بشكل طبيعي، بينما استخراج الموسيقى (كاريوكي) يتطلب ملفاً ستيريو.',
            style: TextStyle(fontSize: 12, color: cs.onSecondaryContainer),
          ),
        ),
      RadioGroup<SeparationMode>(
        groupValue: c.separationMode,
        onChanged: (v) {
          if (v != null && !c.isProcessing) c.setSeparationMode(v);
        },
        child: Column(
          children: SeparationMode.values
              .map(
                (mode) => RadioListTile<SeparationMode>(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: mode,
                  title: Text(
                    mode.arabicLabel,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    mode.arabicHint,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('تطبيق تنقية إضافية على الصوت البشري'),
        value: c.separationDenoise,
        onChanged: c.isProcessing ? null : c.setSeparationDenoise,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'يعتمد الفصل المحلي (أوفلاين) على معالجة Mid/Side والفلترة الطيفية، ويعطي أفضل نتيجة مع التسجيلات الستيريو التي يكون فيها الصوت في المنتصف.',
          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
        ),
      ),
    ];
  }

  List<Widget> _buildTrimControls(ColorScheme cs, AudioEditorController c) {
    final totalMs = (c.inputInfo?.duration.inMilliseconds ?? 10000).toDouble();
    final safeMax = totalMs > 100 ? totalMs : 10000.0;
    final startMs = c.trimStart.inMilliseconds.toDouble().clamp(0.0, safeMax);
    final endMs =
        c.trimEnd.inMilliseconds.toDouble().clamp(startMs, safeMax);

    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'البداية: ${Formatters.formatDuration(Duration(milliseconds: startMs.round()))}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Text(
            'النهاية: ${Formatters.formatDuration(Duration(milliseconds: endMs.round()))}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
      RangeSlider(
        values: RangeValues(startMs, endMs),
        min: 0,
        max: safeMax,
        onChanged: (c.isProcessing || c.inputInfo == null)
            ? null
            : (values) {
                c.setTrimRange(
                  Duration(milliseconds: values.start.round()),
                  Duration(milliseconds: values.end.round()),
                );
              },
      ),
      Text(
        'المدة المختارة: ${Formatters.formatDuration(Duration(milliseconds: (endMs - startMs).round()))}',
        style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
      ),
    ];
  }

  List<Widget> _buildVolumeControls(ColorScheme cs, AudioEditorController c) {
    final sign = c.gainDb > 0 ? '+' : '';
    return [
      Text(
        'تعديل مستوى الصوت: $sign${c.gainDb.toStringAsFixed(1)} dB',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      Slider(
        value: c.gainDb,
        min: -12,
        max: 18,
        divisions: 60,
        label: '$sign${c.gainDb.toStringAsFixed(1)} dB',
        onChanged: c.isProcessing ? null : c.setGainDb,
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text('تطبيع احترافي (EBU R128 Loudnorm)'),
        subtitle: const Text('يمنع التشويش (Clipping) ويوحّد علو الصوت'),
        value: c.volumeNormalize,
        onChanged: c.isProcessing ? null : c.setVolumeNormalize,
      ),
    ];
  }

  List<Widget> _buildSpeedControls(ColorScheme cs, AudioEditorController c) {
    return [
      Text(
        'سرعة الصوت: ${c.speed.toStringAsFixed(2)}x',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      Slider(
        value: c.speed,
        min: 0.5,
        max: 2.5,
        divisions: 40,
        label: '${c.speed.toStringAsFixed(2)}x',
        onChanged: c.isProcessing ? null : c.setSpeed,
      ),
      Wrap(
        spacing: 8,
        children: [0.75, 1.0, 1.25, 1.5, 2.0].map((preset) {
          return ChoiceChip(
            label: Text('${preset}x'),
            visualDensity: VisualDensity.compact,
            selected: (c.speed - preset).abs() < 0.01,
            onSelected: c.isProcessing ? null : (_) => c.setSpeed(preset),
          );
        }).toList(),
      ),
    ];
  }

  List<Widget> _buildFormatOnlyControls(
    ColorScheme cs,
    AudioEditorController c,
  ) {
    return [
      const Text(
        'اختر الصيغة المطلوبة:',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: OutputAudioFormat.values.map((fmt) {
          return ChoiceChip(
            label: Text(fmt.label),
            selected: c.outputFormat == fmt,
            onSelected: c.isProcessing ? null : (_) => c.setOutputFormat(fmt),
          );
        }).toList(),
      ),
    ];
  }

  Widget _buildActionButton(ColorScheme cs, AudioEditorController c) {
    if (c.isProcessing) {
      return Column(
        children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          if (c.statusMessage != null)
            Text(
              c.statusMessage!,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: c.cancelProcessing,
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('إلغاء المعالجة'),
          ),
        ],
      );
    }

    return FilledButton.icon(
      onPressed: c.inputInfo != null ? c.applyCurrentTool : null,
      icon: Icon(_toolIcon(c.selectedTool)),
      label: Text('تنفيذ "${c.selectedTool.arabicTitle}"'),
    );
  }

  Widget _buildErrorBanner(ColorScheme cs, String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: cs.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: cs.onErrorContainer, fontSize: 13),
            ),
          ),
          IconButton(
            onPressed: widget.controller.clearError,
            icon: Icon(Icons.close, color: cs.onErrorContainer, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(
    BuildContext context,
    ColorScheme cs,
    AudioEditorController c,
    AudioEditResult result,
  ) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.primary, width: 1.3),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'النتيجة: ${result.tool.arabicTitle}',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  Formatters.formatProcessingTime(result.processingTime),
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            if (result.tool == AudioEditTool.removeSilence &&
                result.savedDuration.inMilliseconds > 500) ...[
              const SizedBox(height: 6),
              Text(
                'تم توفير ${Formatters.formatDuration(result.savedDuration)} من السكتات (${Formatters.formatDuration(result.originalDuration)} ← ${Formatters.formatDuration(result.primaryOutput.duration)})',
                style: TextStyle(
                  fontSize: 12.5,
                  color: cs.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (result.warningMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                result.warningMessage!,
                style: TextStyle(fontSize: 12, color: cs.secondary),
              ),
            ],
            const SizedBox(height: 10),
            ...result.outputs.map((out) {
              final playing = _playingPath == out.path && _isPlaying;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton.filledTonal(
                          onPressed: () => _togglePlay(out.path),
                          icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                out.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${Formatters.formatDuration(out.duration)} • ${Formatters.formatBytes(out.sizeBytes)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.layers_rounded, size: 16),
                          label: const Text('تعديل إضافي'),
                          onPressed: () => c.useOutputAsNextInput(out),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.subtitles_rounded, size: 16),
                          label: const Text('تفريغ نصي'),
                          onPressed: () => widget.onSendToTranscription(
                            out.path,
                            displayName: out.label,
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.share_rounded, size: 16),
                          label: const Text('مشاركة'),
                          onPressed: () => c.shareOutput(out),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
