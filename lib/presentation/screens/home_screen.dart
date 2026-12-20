import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/formatters.dart';
import '../controllers/studio_controller.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final cs = theme.colorScheme;

        return Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                Icon(Icons.graphic_eq_rounded, color: Color(0xFF10B981)),
                SizedBox(width: 10),
                Text(
                  'Audio Studio',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: controller.isDarkMode ? 'الوضع النهاري' : 'الوضع الليلي',
                onPressed: controller.toggleTheme,
                icon: Icon(
                  controller.isDarkMode
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildModelCard(context, cs),
                const SizedBox(height: 14),
                _buildFileAndLanguageCard(context, cs),
                const SizedBox(height: 14),
                if (controller.errorMessage != null) ...[
                  _buildErrorBanner(context, controller.errorMessage!),
                  const SizedBox(height: 14),
                ],
                _buildActionArea(context, cs),
                if (controller.latestResult != null) ...[
                  const SizedBox(height: 18),
                  _buildResultCard(context, cs),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModelCard(BuildContext context, ColorScheme cs) {
    final model = controller.selectedModel;
    final ready = controller.isModelDownloaded;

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
                      Text(
                        model.displayName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${Formatters.formatBytes(model.sizeBytes)} • ${Formatters.formatRamMb(model.requiredRamMb)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Chip(
                  label: Text(
                    ready ? 'جاهز أوفلاين' : 'غير محمّل',
                    style: const TextStyle(fontSize: 12),
                  ),
                  backgroundColor: ready
                      ? cs.primary.withValues(alpha: 0.18)
                      : cs.secondary.withValues(alpha: 0.18),
                  side: BorderSide.none,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              model.arabicDescription,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            if (controller.isDownloadingModel) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: controller.downloadProgress > 0
                    ? controller.downloadProgress
                    : null,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    controller.downloadStatus,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  TextButton.icon(
                    onPressed: controller.cancelModelDownload,
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('إلغاء'),
                  ),
                ],
              ),
            ] else if (!ready) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: controller.downloadSelectedModel,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(
                    'تحميل النموذج (${Formatters.formatBytes(model.sizeBytes)})',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFileAndLanguageCard(BuildContext context, ColorScheme cs) {
    final hasFile = controller.selectedFileName != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'الملف الصوتي أو الفيديو',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: controller.isTranscribing
                  ? null
                  : controller.pickAudioOrVideoFile,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: hasFile
                        ? cs.primary.withValues(alpha: 0.6)
                        : cs.outline.withValues(alpha: 0.35),
                  ),
                  color: cs.primary.withValues(alpha: hasFile ? 0.08 : 0.03),
                ),
                child: Row(
                  children: [
                    Icon(
                      hasFile
                          ? Icons.audio_file_rounded
                          : Icons.upload_file_rounded,
                      color: cs.primary,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            controller.selectedFileName ??
                                'اضغط لاختيار ملف صوتي أو فيديو',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'MP3, WAV, M4A, OGG, OPUS, AAC, FLAC, MP4',
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'لغة التفريغ',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _langChip('ar', 'العربية'),
                _langChip('auto', 'اكتشاف تلقائي'),
                _langChip('en', 'الإنجليزية'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _langChip(String code, String label) {
    final selected = controller.selectedLanguage == code;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: controller.isTranscribing
          ? null
          : (_) => controller.setLanguage(code),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.85),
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

  Widget _buildActionArea(BuildContext context, ColorScheme cs) {
    if (controller.isTranscribing) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      controller.transcribeStatus,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${(controller.transcribeProgress * 100).round()}%',
                    style: TextStyle(
                      color: cs.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: controller.transcribeProgress,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: controller.cancelTranscription,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('إلغاء التفريغ'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final canStart =
        controller.isModelDownloaded && controller.selectedFilePath != null;

    return FilledButton.icon(
      onPressed: canStart ? controller.startTranscription : null,
      icon: const Icon(Icons.auto_awesome_rounded),
      label: const Text('ابدأ التفريغ النصي'),
    );
  }

  Widget _buildResultCard(BuildContext context, ColorScheme cs) {
    final result = controller.latestResult!;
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
                    'نتيجة التفريغ',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'نسخ النص',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: result.fullText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم نسخ النص بنجاح')),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(
                  label: Text(
                    'الوقت: ${Formatters.formatProcessingTime(result.processingTime)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Chip(
                  label: Text(
                    'الكلمات: ${result.wordCount}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SelectableText(
              result.fullText.isEmpty ? 'لم يُكتشف كلام في المقطع.' : result.fullText,
              style: const TextStyle(fontSize: 16, height: 1.7),
            ),
            if (result.segments.isNotEmpty) ...[
              const Divider(height: 28),
              const Text(
                'المقاطع الزمنية',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...result.segments.map(
                (seg) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          Formatters.formatDuration(seg.start),
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(seg.text, style: const TextStyle(height: 1.5)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
