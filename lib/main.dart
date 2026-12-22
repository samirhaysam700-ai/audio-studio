import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'data/repositories/history_repository.dart';
import 'data/services/device_ram_service.dart';
import 'data/services/export_service.dart';
import 'data/services/ffmpeg_audio_preprocessor.dart';
import 'data/services/model_storage_service.dart';
import 'data/services/secure_key_store.dart';
import 'domain/engines/engine_registry.dart';
import 'domain/services/transcription_pipeline.dart';
import 'engines/cohere/cohere_engine_plugin.dart';
import 'engines/elevenlabs/elevenlabs_engine_plugin.dart';
import 'engines/sherpa_onnx/sherpa_onnx_engine_plugin.dart';
import 'engines/whisper/whisper_engine_plugin.dart';
import 'presentation/controllers/audio_editor_controller.dart';
import 'presentation/controllers/compare_controller.dart';
import 'presentation/controllers/history_controller.dart';
import 'presentation/controllers/model_manager_controller.dart';
import 'presentation/controllers/studio_controller.dart';
import 'presentation/screens/app_shell_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storageService = ModelStorageService();
  final deviceRamService = DeviceRamService();
  final apiKeyStore = SecureApiKeyStore();
  final exportService = ExportService();
  final historyRepository = HistoryRepository();
  final pipeline = TranscriptionPipeline();

  final registry = EngineRegistry()
    ..register(WhisperEnginePlugin(storageService: storageService))
    ..register(SherpaOnnxEnginePlugin(storageService: storageService))
    ..register(ElevenLabsEnginePlugin(keyStore: apiKeyStore))
    ..register(CohereEnginePlugin(keyStore: apiKeyStore));

  final audioPreprocessor = FfmpegAudioPreprocessor();

  final modelManagerController = ModelManagerController(
    registry: registry,
    storageService: storageService,
    deviceRamService: deviceRamService,
  );
  await modelManagerController.initialize();

  final historyController = HistoryController(repository: historyRepository);
  await historyController.load();

  final studioController = StudioController(
    registry: registry,
    modelManager: modelManagerController,
    audioPreprocessor: audioPreprocessor,
    pipeline: pipeline,
    historyController: historyController,
  );

  final compareController = CompareController(
    registry: registry,
    modelManager: modelManagerController,
    audioPreprocessor: audioPreprocessor,
    pipeline: pipeline,
    historyController: historyController,
  );

  final audioEditorController = AudioEditorController();

  runApp(
    AudioStudioApp(
      studioController: studioController,
      audioEditorController: audioEditorController,
      modelManagerController: modelManagerController,
      compareController: compareController,
      historyController: historyController,
      exportService: exportService,
      apiKeyStore: apiKeyStore,
    ),
  );
}

class AudioStudioApp extends StatelessWidget {
  const AudioStudioApp({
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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studioController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Audio Studio',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.lightTheme(),
          darkTheme: AppTheme.darkTheme(),
          themeMode:
              studioController.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: AppShellScreen(
            studioController: studioController,
            audioEditorController: audioEditorController,
            modelManagerController: modelManagerController,
            compareController: compareController,
            historyController: historyController,
            exportService: exportService,
            apiKeyStore: apiKeyStore,
          ),
        );
      },
    );
  }
}
