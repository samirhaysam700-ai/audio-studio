import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../domain/entities/queue_item.dart';
import '../../domain/entities/transcript_record.dart';
import '../controllers/studio_controller.dart';
import '../widgets/live_recorder_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onOpenModelManager,
    required this.onOpenEditor,
    this.onEditAudioFile,
  });

  final StudioController controller;
  final VoidCallback onOpenModelManager;
  final void Function(TranscriptRecord record) onOpenEditor;
  final void Function(String filePath)? onEditAudioFile;

  Future<void> _openLiveRecorder(BuildContext context) async {
    final recordedPath = await showModalBottomSheet<String?>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      builder: (_) => const LiveRecorderSheet(),
    );
    if (recordedPath != null && recordedPath.isNotEmpty) {
      controller.enqueueFile(recordedPath);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تمت إضافة التسجيل المباشر إلى طابور التفريغ.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildActiveModelCard(context, cs),
            const SizedBox(height: 14),
            _buildInputActionsCard(context, cs),
            const SizedBox(height: 14),
            if (controller.errorMessage != null) ...[
              _buildErrorBanner(context, controller.errorMessage!),
              const SizedBox(height: 14),
            ],
            _buildQueueCard(context, cs),
            const SizedBox(height: 14),
            _buildQueueControlButton(context, cs),
            if (controller.latestRecord != null) ...[
              const SizedBox(height: 18),
              _buildLatestRecordPreview(context, cs, controller.latestRecord!),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _buildActiveModelCard(BuildContext context, ColorScheme cs) {
    final model = controller.selectedModel;
    final ready = controller.isSelectedModelReady;
    final mm = controller.modelManager;
    final progress = mm.downloadProgress(model.id);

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
                  child: Icon(
                    model.isOffline
                        ? Icons.memory_rounded
                        : Icons.cloud_queue_rounded,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.displayName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${Formatters.formatBytes(model.sizeBytes)} • ${Formatters.formatRamMb(model.requiredRamMb)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onOpenModelManager,
                  child: const Text('تغيير'),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: progress.fraction > 0 ? progress.fraction : null,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 4),
              Text(
                'جاري التحميل... ${(progress.fraction * 100).round()}%',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ] else if (!ready && model.isOffline) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () => mm.downloadModel(model),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(
                    'تحميل النموذج (${Formatters.formatBytes(model.sizeBytes)})',
                  ),
                ),
              ),
            ] else if (!ready && !model.isOffline) ...[
              const SizedBox(height: 10),
              Text(
                'أضف مفتاح API الخاص بهذا المحرك في تبويب الإعدادات لتفعيله.',
                style: TextStyle(fontSize: 12, color: cs.secondary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputActionsCard(BuildContext context, ColorScheme cs) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'مصدر الصوت أو الفيديو',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'يدعم MP3, WAV, M4A, OGG, OPUS, AAC, FLAC, MP4 ومشاركة رسائل واتساب الصوتية.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: controller.pickFilesForQueue,
                    icon: const Icon(Icons.playlist_add_rounded),
                    label: const Text('إضافة ملفات'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openLiveRecorder(context),
                    icon: const Icon(Icons.mic_rounded),
                    label: const Text('تسجيل مباشر'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Text(
                  'اللغة:',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    children: [
                      _langChip('ar', 'العربية'),
                      _langChip('auto', 'تلقائي'),
                      _langChip('en', 'إنجليزي'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'تفعيل VAD وتقسيم الملفات الطويلة',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'تخطي الصمت وتقسيم التسجيلات الطويلة تلقائياً',
                style: TextStyle(fontSize: 11.5),
              ),
              value: controller.enableVad,
              onChanged: controller.isProcessingQueue
                  ? null
                  : controller.setEnableVad,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'تنقية الصوت وعزل الضوضاء قبل التفريغ',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'يحسّن دقة Whisper في التسجيلات المزعجة تلقائياً',
                style: TextStyle(fontSize: 11.5),
              ),
              value: controller.enhanceSpeech,
              onChanged: controller.isProcessingQueue
                  ? null
                  : controller.setEnhanceSpeech,
            ),
          ],
        ),
      ),
    );
  }

  Widget _langChip(String code, String label) {
    final selected = controller.selectedLanguage == code;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: controller.isProcessingQueue
          ? null
          : (_) => controller.setLanguage(code),
    );
  }

  Widget _buildQueueCard(BuildContext context, ColorScheme cs) {
    final items = controller.queue;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.queue_music_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'طابور الملفات (${items.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (items.any((i) =>
                    i.status == QueueItemStatus.completed ||
                    i.status == QueueItemStatus.failed ||
                    i.status == QueueItemStatus.cancelled))
                  TextButton(
                    onPressed: controller.clearCompletedQueueItems,
                    child: const Text('مسح المكتمل'),
                  ),
              ],
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: Text(
                    'الطابور فارغ. أضف ملفات أو سجّل صوتاً أو شارك رسالة صوتية من واتساب.',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...items.map((item) => _buildQueueItemRow(context, cs, item)),
          ],
        ),
      ),
    );
  }

  Widget _buildQueueItemRow(
    BuildContext context,
    ColorScheme cs,
    QueueItem item,
  ) {
    IconData icon;
    Color color;
    switch (item.status) {
      case QueueItemStatus.pending:
        icon = Icons.schedule_rounded;
        color = cs.onSurfaceVariant;
      case QueueItemStatus.converting:
      case QueueItemStatus.transcribing:
        icon = Icons.graphic_eq_rounded;
        color = cs.primary;
      case QueueItemStatus.completed:
        icon = Icons.check_circle_rounded;
        color = cs.primary;
      case QueueItemStatus.failed:
        icon = Icons.error_rounded;
        color = cs.error;
      case QueueItemStatus.cancelled:
        icon = Icons.cancel_outlined;
        color = cs.secondary;
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        item.fromShareIntent
                            ? 'مشارك من تطبيق خارجي • ${item.statusMessage}'
                            : item.statusMessage,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.status == QueueItemStatus.completed &&
                    item.record != null)
                  IconButton(
                    tooltip: 'فتح بالمحرر المتزامن',
                    onPressed: () => onOpenEditor(item.record!),
                    icon: Icon(Icons.open_in_new_rounded, color: cs.primary),
                  )
                else if (item.status == QueueItemStatus.failed ||
                    item.status == QueueItemStatus.cancelled)
                  IconButton(
                    tooltip: 'إعادة المحاولة',
                    onPressed: () => controller.retryQueueItem(item.id),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                if (onEditAudioFile != null && !item.isActive)
                  IconButton(
                    tooltip: 'تعديل الصوت (سكتات / ضوضاء / موسيقى)',
                    onPressed: () => onEditAudioFile!(item.filePath),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                  ),
                if (!item.isActive)
                  IconButton(
                    tooltip: 'إزالة',
                    onPressed: () => controller.removeQueueItem(item.id),
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
            if (item.isActive) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: item.progress > 0 ? item.progress : null,
                borderRadius: BorderRadius.circular(6),
              ),
            ],
            if (item.errorMessage != null) ...[
              const SizedBox(height: 4),
              Text(
                item.errorMessage!,
                style: TextStyle(fontSize: 11.5, color: cs.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQueueControlButton(BuildContext context, ColorScheme cs) {
    if (controller.isProcessingQueue) {
      return OutlinedButton.icon(
        onPressed: controller.cancelQueueProcessing,
        icon: const Icon(Icons.stop_circle_outlined),
        label: const Text('إيقاف معالجة الطابور'),
      );
    }

    final canStart =
        controller.isSelectedModelReady && controller.hasPendingItems;
    return FilledButton.icon(
      onPressed: canStart ? controller.startQueueProcessing : null,
      icon: const Icon(Icons.auto_awesome_rounded),
      label: const Text('ابدأ تفريغ الطابور'),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    final cs = Theme.of(context).colorScheme;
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
            onPressed: controller.clearError,
            icon: Icon(Icons.close, color: cs.onErrorContainer, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestRecordPreview(
    BuildContext context,
    ColorScheme cs,
    TranscriptRecord record,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'آخر تفريغ مكتمل',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => onOpenEditor(record),
                  icon: const Icon(Icons.play_lesson_rounded, size: 18),
                  label: const Text('المحرر والتصدير'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              record.fullText,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, height: 1.65),
            ),
          ],
        ),
      ),
    );
  }
}
