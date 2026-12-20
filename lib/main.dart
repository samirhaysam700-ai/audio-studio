import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'data/services/device_ram_service.dart';
import 'data/services/ffmpeg_audio_preprocessor.dart';
import 'data/services/model_storage_service.dart';
import 'data/services/secure_key_store.dart';
import 'domain/engines/engine_registry.dart';
import 'engines/cohere/cohere_engine_plugin.dart';
import 'engines/sherpa_onnx/sherpa_onnx_engine_plugin.dart';
import 'engines/whisper/whisper_engine_plugin.dart';
import 'presentation/controllers/model_manager_controller.dart';
import 'presentation/controllers/studio_controller.dart';
import 'presentation/screens/app_shell_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storageService = ModelStorageService();
  final deviceRamService = DeviceRamService();
  final apiKeyStore = SecureApiKeyStore();

  final registry = EngineRegistry()
    ..register(WhisperEnginePlugin(storageService: storageService))
    ..register(SherpaOnnxEnginePlugin(storageService: storageService))
    ..register(CohereEnginePlugin(keyStore: apiKeyStore));

  final audioPreprocessor = FfmpegAudioPreprocessor();

  final modelManagerController = ModelManagerController(
    registry: registry,
    storageService: storageService,
    deviceRamService: deviceRamService,
  );
  await modelManagerController.initialize();

  final studioController = StudioController(
    registry: registry,
    modelManager: modelManagerController,
    audioPreprocessor: audioPreprocessor,
  );

  runApp(
    AudioStudioApp(
      studioController: studioController,
      modelManagerController: modelManagerController,
      apiKeyStore: apiKeyStore,
    ),
  );
}

class AudioStudioApp extends StatelessWidget {
  const AudioStudioApp({
    super.key,
    required this.studioController,
    required this.modelManagerController,
    required this.apiKeyStore,
  });

  final StudioController studioController;
  final ModelManagerController modelManagerController;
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
            modelManagerController: modelManagerController,
            apiKeyStore: apiKeyStore,
          ),
        );
      },
    );
  }
}
