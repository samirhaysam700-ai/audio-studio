import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../domain/engines/transcription_engine.dart';
import '../../domain/entities/model_spec.dart';
import '../../domain/services/model_recommender.dart';
import '../controllers/model_manager_controller.dart';

class ModelManagerScreen extends StatelessWidget {
  const ModelManagerScreen({super.key, required this.controller});

  final ModelManagerController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        return RefreshIndicator(
          onRefresh: controller.refreshAll,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildDeviceRamCard(context, cs),
              const SizedBox(height: 14),
              if (controller.lastError != null) ...[
                _buildErrorCard(context, controller.lastError!),
                const SizedBox(height: 14),
              ],
              ...controller.registry.engines
                  .map((engine) => _buildEngineSection(context, cs, engine)),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeviceRamCard(BuildContext context, ColorScheme cs) {
    final mem = controller.deviceMemory;
    final rec = controller.recommendation;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                  child: Icon(Icons.memory_rounded, color: cs.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'تحليل ذاكرة الجهاز والاقتراح الذكي',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'إجمالي الرام: ${mem.totalRamGb.toStringAsFixed(1)} ج.ب • المتاحة: ${mem.availableRamGb.toStringAsFixed(1)} ج.ب • ${mem.cpuCores} أنوية',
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
            const SizedBox(height: 10),
            Text(
              'المساحة المستخدمة للنماذج: ${Formatters.formatBytes(controller.totalInstalledBytes)}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            if (rec != null) ...[
              const Divider(height: 22),
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: cs.secondary, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'المقترح لجهازك: ${rec.model.displayName}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                rec.arabicReason,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              if (!controller.isReady(rec.model.id) &&
                  !controller.isDownloading(rec.model.id))
                FilledButton.icon(
                  onPressed: () => controller.downloadModel(rec.model),
                  icon: const Icon(Icons.download_rounded),
                  label: Text(
                    'تحميل النموذج المقترح (${Formatters.formatBytes(rec.model.sizeBytes)})',
                  ),
                )
              else if (controller.isReady(rec.model.id) &&
                  controller.activeModelId != rec.model.id)
                OutlinedButton.icon(
                  onPressed: () => controller.selectActiveModel(rec.model),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: const Text('تفعيل النموذج المقترح'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEngineSection(
    BuildContext context,
    ColorScheme cs,
    TranscriptionEngine engine,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(
            children: [
              Icon(
                engine.isOffline
                    ? Icons.offline_bolt_rounded
                    : Icons.cloud_queue_rounded,
                color: engine.isOffline ? cs.primary : cs.secondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      engine.displayName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      engine.arabicSubtitle,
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
        ),
        ...engine.supportedModels.map(
          (model) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildModelTile(context, cs, model),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildModelTile(
    BuildContext context,
    ColorScheme cs,
    ModelSpec model,
  ) {
    final ready = controller.isReady(model.id);
    final isCorrupt = controller.isCorruptOrIncomplete(model.id);
    final downloading = controller.isDownloading(model.id);
    final progress = controller.downloadProgress(model.id);
    final isActive = controller.activeModelId == model.id && !model.isAuxVad;
    final isRecommended = controller.recommendation?.model.id == model.id;
    final isHeavy =
        ModelRecommender.isHeavyForDevice(model, controller.deviceMemory);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isCorrupt
              ? cs.error.withValues(alpha: 0.7)
              : isActive
                  ? cs.primary
                  : Colors.white.withValues(alpha: 0.08),
          width: (isActive || isCorrupt) ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                      const SizedBox(height: 4),
                      Text(
                        model.arabicDescription,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isActive && !isCorrupt)
                  Chip(
                    label: const Text('مُفعّل', style: TextStyle(fontSize: 11)),
                    backgroundColor: cs.primary.withValues(alpha: 0.2),
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _metaBadge(
                  context,
                  Icons.storage_rounded,
                  Formatters.formatBytes(model.sizeBytes),
                ),
                _metaBadge(
                  context,
                  Icons.memory_rounded,
                  Formatters.formatRamMb(model.requiredRamMb),
                ),
                if (isRecommended)
                  _metaBadge(
                    context,
                    Icons.star_rounded,
                    'موصى به لجهازك',
                    highlightColor: cs.primary,
                  ),
                if (model.isQuantized)
                  _metaBadge(
                    context,
                    Icons.compress_rounded,
                    'مُكمّم Q5',
                    highlightColor: cs.secondary,
                  ),
                if (isHeavy)
                  _metaBadge(
                    context,
                    Icons.warning_amber_rounded,
                    'ثقيل على الرام',
                    highlightColor: cs.error,
                  ),
                if (isCorrupt)
                  _metaBadge(
                    context,
                    Icons.broken_image_outlined,
                    'ملف غير مكتمل أو تالف',
                    highlightColor: cs.error,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (downloading && progress != null) ...[
              LinearProgressIndicator(
                value: progress.fraction > 0 ? progress.fraction : null,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${(progress.fraction * 100).toStringAsFixed(0)}% • ${Formatters.formatBytes(progress.receivedBytes)} / ${Formatters.formatBytes(progress.totalBytes)}',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => controller.cancelDownload(model.id),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('إلغاء'),
                  ),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  if (!model.isOffline) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: ready
                            ? () => controller.selectActiveModel(model)
                            : null,
                        icon: Icon(
                          isActive
                              ? Icons.check_circle_rounded
                              : Icons.cloud_done_rounded,
                          size: 18,
                        ),
                        label: Text(
                          !ready
                              ? 'أضف مفتاح API في الإعدادات'
                              : (isActive ? 'النموذج النشط' : 'استخدام النموذج'),
                        ),
                      ),
                    ),
                  ] else if (isCorrupt) ...[
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: cs.error,
                          foregroundColor: cs.onError,
                        ),
                        onPressed: () => controller.repairModel(model),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('إصلاح وإعادة التحميل'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'حذف النموذج',
                      onPressed: () => _confirmDelete(context, model),
                      icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                    ),
                  ] else if (!ready) ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => controller.downloadModel(model),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('تحميل'),
                      ),
                    ),
                  ] else ...[
                    if (!model.isAuxVad)
                      Expanded(
                        child: isActive
                            ? OutlinedButton.icon(
                                onPressed: null,
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('النموذج النشط'),
                              )
                            : FilledButton.tonalIcon(
                                onPressed: () =>
                                    controller.selectActiveModel(model),
                                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                label: const Text('تفعيل'),
                              ),
                      )
                    else
                      Expanded(
                        child: Text(
                          'جاهز للاستخدام التلقائي مع VAD',
                          style: TextStyle(
                            color: cs.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      tooltip: 'إعادة التحميل',
                      onPressed: () => controller.repairModel(model),
                      icon: const Icon(Icons.refresh_rounded, size: 19),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      tooltip: 'حذف النموذج',
                      onPressed: () => _confirmDelete(context, model),
                      icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metaBadge(
    BuildContext context,
    IconData icon,
    String text, {
    Color? highlightColor,
  }) {
    final cs = Theme.of(context).colorScheme;
    final fg = highlightColor ?? cs.onSurfaceVariant;
    final bg = (highlightColor ?? cs.onSurface).withValues(alpha: 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context, String message) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cs.errorContainer,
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

  Future<void> _confirmDelete(BuildContext context, ModelSpec model) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف النموذج'),
        content: Text(
          'هل تريد حذف ${model.displayName} لتوفير ${Formatters.formatBytes(model.sizeBytes)}؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteModel(model);
    }
  }
}
