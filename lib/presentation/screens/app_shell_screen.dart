import 'dart:async';

import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../data/services/export_service.dart';
import '../../data/services/secure_key_store.dart';
import '../../domain/entities/transcript_record.dart';
import '../controllers/audio_editor_controller.dart';
import '../controllers/compare_controller.dart';
import '../controllers/history_controller.dart';
import '../controllers/model_manager_controller.dart';
import '../controllers/studio_controller.dart';
import 'audio_editor_screen.dart';
import 'compare_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'model_manager_screen.dart';
import 'settings_screen.dart';
import 'synced_editor_screen.dart';

class AppShellScreen extends StatefulWidget {
  const AppShellScreen({
    super.key,
    required this.studioController,
    required this.audioEditorController,
    required this.modelManagerController,
    required this.compareController,
    required this.historyController,
    required this.exportService,
    required this.apiKeyStore,
  });

  final StudioController studioController;
  final AudioEditorController audioEditorController;
  final ModelManagerController modelManagerController;
  final CompareController compareController;
  final HistoryController historyController;
  final ExportService exportService;
  final ApiKeyStore apiKeyStore;

  @override
  State<AppShellScreen> createState() => _AppShellScreenState();
}

class _AppShellScreenState extends State<AppShellScreen> {
  int _tabIndex = 0;
  StreamSubscription<List<SharedMediaFile>>? _shareSub;

  @override
  void initState() {
    super.initState();
    _initShareIntentReceiver();
  }

  void _initShareIntentReceiver() {
    _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen(
      _handleSharedMedia,
      onError: (_) {},
    );

    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      if (files.isNotEmpty) {
        _handleSharedMedia(files);
        ReceiveSharingIntent.instance.reset();
      }
    }).catchError((_) {});
  }

  void _handleSharedMedia(List<SharedMediaFile> files) {
    if (files.isEmpty) return;
    var addedCount = 0;
    for (final file in files) {
      if (file.path.trim().isEmpty) continue;
      widget.studioController.enqueueFile(
        file.path,
        fromShareIntent: true,
      );
      addedCount++;
    }
    if (addedCount > 0 && mounted) {
      setState(() => _tabIndex = 0);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            addedCount == 1
                ? 'تم استلام ملف صوتي مشارك وإضافته إلى الطابور.'
                : 'تم استلام $addedCount ملفات مشاركة وإضافتها إلى الطابور.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    super.dispose();
  }

  void _openSyncedEditor(TranscriptRecord record) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SyncedEditorScreen(
          record: record,
          historyController: widget.historyController,
          exportService: widget.exportService,
        ),
      ),
    );
  }

  void _sendToAudioEditor(String path) {
    widget.audioEditorController.loadFile(path);
    setState(() => _tabIndex = 1);
  }

  void _sendToTranscription(String path, {String? displayName}) {
    widget.studioController.enqueueFile(path, displayName: displayName);
    setState(() => _tabIndex = 0);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إرسال الملف إلى طابور التفريغ النصي.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studioController,
      builder: (context, _) {
        const titles = [
          'Audio Studio',
          'تعديل الصوت',
          'مقارنة النماذج',
          'السجل المحلي',
          'مدير النماذج',
          'الإعدادات',
        ];
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded, color: Color(0xFF10B981)),
                const SizedBox(width: 10),
                Text(
                  titles[_tabIndex],
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: widget.studioController.isDarkMode
                    ? 'الوضع النهاري'
                    : 'الوضع الليلي',
                onPressed: widget.studioController.toggleTheme,
                icon: Icon(
                  widget.studioController.isDarkMode
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              HomeScreen(
                controller: widget.studioController,
                onOpenModelManager: () => setState(() => _tabIndex = 4),
                onOpenEditor: _openSyncedEditor,
                onEditAudioFile: _sendToAudioEditor,
              ),
              AudioEditorScreen(
                controller: widget.audioEditorController,
                onSendToTranscription: _sendToTranscription,
              ),
              CompareScreen(
                controller: widget.compareController,
                onOpenEditor: _openSyncedEditor,
                onOpenModelManager: () => setState(() => _tabIndex = 4),
              ),
              HistoryScreen(
                controller: widget.historyController,
                onOpenEditor: _openSyncedEditor,
              ),
              ModelManagerScreen(controller: widget.modelManagerController),
              SettingsScreen(
                apiKeyStore: widget.apiKeyStore,
                studioController: widget.studioController,
                modelManagerController: widget.modelManagerController,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.mic_none_rounded),
                selectedIcon: Icon(Icons.mic_rounded),
                label: 'تفريغ',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_rounded),
                selectedIcon: Icon(Icons.tune_rounded),
                label: 'تعديل',
              ),
              NavigationDestination(
                icon: Icon(Icons.compare_arrows_outlined),
                selectedIcon: Icon(Icons.compare_arrows_rounded),
                label: 'مقارنة',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history_rounded),
                label: 'السجل',
              ),
              NavigationDestination(
                icon: Icon(Icons.model_training_outlined),
                selectedIcon: Icon(Icons.model_training_rounded),
                label: 'النماذج',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'الإعدادات',
              ),
            ],
          ),
        );
      },
    );
  }
}
