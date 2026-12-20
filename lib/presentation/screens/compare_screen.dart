import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/formatters.dart';
import '../../domain/entities/transcript_record.dart';
import '../controllers/compare_controller.dart';

class CompareScreen extends StatelessWidget {
  const CompareScreen({
    super.key,
    required this.controller,
    required this.onOpenEditor,
    required this.onOpenModelManager,
  });

  final CompareController controller;
  final void Function(TranscriptRecord record) onOpenEditor;
  final VoidCallback onOpenModelManager;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final readyModels = controller.readyModels;
        final fastest = controller.fastestEntry;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'مقارنة النماذج على نفس المقطع',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'اختر مقطعاً صوتياً وحدد نموذجين أو أكثر لمقارنة جودة التفريغ والوقت المستغرق جنباً إلى جنب.',
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: controller.isRunning ? null : controller.pickFile,
                      icon: const Icon(Icons.audio_file_rounded),
                      label: Text(
                        controller.fileName ?? 'اختر ملفاً صوتياً للمقارنة',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'النماذج الجاهزة للمقارنة:',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    if (readyModels.length < 2)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تحتاج إلى نموذجين جاهزين على الأقل (محملين أوفلاين أو مفتاح Cohere). لديك حالياً ${readyModels.length}.',
                            style: TextStyle(fontSize: 12.5, color: cs.secondary),
                          ),
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                            onPressed: onOpenModelManager,
                            icon: const Icon(Icons.download_rounded),
                            label: const Text('الذهاب إلى مدير النماذج'),
                          ),
                        ],
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: readyModels.map((m) {
                          final selected =
                              controller.selectedModelIds.contains(m.id);
                          return FilterChip(
                            label: Text(m.displayName),
                            selected: selected,
                            onSelected: controller.isRunning
                                ? null
                                : (_) => controller.toggleModelSelection(m.id),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 14),
                    if (controller.errorMessage != null) ...[
                      Text(
                        controller.errorMessage!,
                        style: TextStyle(color: cs.error, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (controller.isRunning) ...[
                      LinearProgressIndicator(
                        value: controller.progress,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        controller.status,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: controller.cancelComparison,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: const Text('إيقاف المقارنة'),
                      ),
                    ] else
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: (controller.filePath != null &&
                                  controller.selectedModelIds.length >= 2)
                              ? controller.startComparison
                              : null,
                          icon: const Icon(Icons.compare_arrows_rounded),
                          label: const Text('بدء المقارنة'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (controller.entries.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'نتائج المقارنة',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ...controller.entries.map((entry) {
                final isFastest =
                    fastest != null && fastest.model.id == entry.model.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        color: isFastest
                            ? cs.primary
                            : Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.model.displayName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (entry.isRunning)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              else if (isFastest)
                                Chip(
                                  label: const Text(
                                    'الأسرع',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  backgroundColor:
                                      cs.primary.withValues(alpha: 0.2),
                                  side: BorderSide.none,
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                          if (entry.errorMessage != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              entry.errorMessage!,
                              style: TextStyle(color: cs.error, fontSize: 13),
                            ),
                          ] else if (entry.result != null) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Chip(
                                  label: Text(
                                    'الوقت: ${Formatters.formatProcessingTime(entry.result!.processingTime)}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    'الكلمات: ${entry.result!.wordCount}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                ),
                                if (entry.result!.realTimeFactor != null)
                                  Chip(
                                    label: Text(
                                      'RTF: ${entry.result!.realTimeFactor!.toStringAsFixed(2)}x',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SelectableText(
                              entry.result!.fullText.isEmpty
                                  ? 'لا يوجد نص'
                                  : entry.result!.fullText,
                              style: const TextStyle(fontSize: 14.5, height: 1.65),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(text: entry.result!.fullText),
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('تم نسخ نتيجة النموذج.'),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.copy_rounded, size: 17),
                                  label: const Text('نسخ'),
                                ),
                                if (entry.record != null)
                                  TextButton.icon(
                                    onPressed: () => onOpenEditor(entry.record!),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 17,
                                    ),
                                    label: const Text('فتح بالمحرر'),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ],
        );
      },
    );
  }
}
