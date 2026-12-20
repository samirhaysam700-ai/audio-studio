import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/formatters.dart';
import '../../domain/entities/transcript_record.dart';
import '../controllers/history_controller.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.controller,
    required this.onOpenEditor,
  });

  final HistoryController controller;
  final void Function(TranscriptRecord record) onOpenEditor;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _renameRecord(TranscriptRecord record) async {
    final ctrl = TextEditingController(text: record.title);
    final newTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تسمية التسجيل'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'العنوان'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (newTitle != null && newTitle.isNotEmpty) {
      await widget.controller.updateRecord(record.copyWith(title: newTitle));
    }
  }

  Future<void> _confirmDelete(TranscriptRecord record) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف من السجل'),
        content: Text('هل تريد حذف "${record.title}" نهائياً من السجل المحلي؟'),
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
    if (ok == true) {
      await widget.controller.deleteRecord(record.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final records = widget.controller.records;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  hintText: 'ابحث في العناوين أو النصوص المفرّغة...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            widget.controller.load(query: '');
                          },
                          icon: const Icon(Icons.close),
                        )
                      : null,
                ),
                onChanged: (q) => widget.controller.load(query: q),
              ),
            ),
            Expanded(
              child: widget.controller.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : records.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.history_rounded,
                                  size: 56,
                                  color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _searchCtrl.text.isEmpty
                                      ? 'لا توجد تفريغات محفوظة بعد'
                                      : 'لا توجد نتائج مطابقة للبحث',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => widget.controller.load(),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                            itemCount: records.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final record = records[index];
                              return Card(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () => widget.onOpenEditor(record),
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                record.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            PopupMenuButton<String>(
                                              onSelected: (val) {
                                                if (val == 'rename') {
                                                  _renameRecord(record);
                                                } else if (val == 'delete') {
                                                  _confirmDelete(record);
                                                }
                                              },
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                  value: 'rename',
                                                  child: Text('إعادة تسمية'),
                                                ),
                                                PopupMenuItem(
                                                  value: 'delete',
                                                  child: Text('حذف'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        Text(
                                          record.fullText,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: cs.onSurfaceVariant,
                                            height: 1.5,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Text(
                                              record.modelDisplayName,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: cs.primary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              '• ${Formatters.formatDuration(record.audioDuration)}',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                            Text(
                                              '• ${DateFormat('yyyy/MM/dd HH:mm').format(record.createdAt)}',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
            ),
          ],
        );
      },
    );
  }
}
