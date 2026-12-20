import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'data/services/ffmpeg_audio_preprocessor.dart';
import 'data/services/model_storage_service.dart';
import 'domain/engines/engine_registry.dart';
import 'engines/whisper/whisper_engine_plugin.dart';
import 'presentation/controllers/studio_controller.dart';
import 'presentation/screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storageService = ModelStorageService();
  final registry = EngineRegistry()
    ..register(WhisperEnginePlugin(storageService: storageService));
  final audioPreprocessor = FfmpegAudioPreprocessor();

  final controller = StudioController(
    registry: registry,
    storageService: storageService,
    audioPreprocessor: audioPreprocessor,
  );
  await controller.initialize();

  runApp(AudioStudioApp(controller: controller));
}

class AudioStudioApp extends StatelessWidget {
  const AudioStudioApp({super.key, required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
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
          themeMode: controller.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: HomeScreen(controller: controller),
        );
      },
    );
  }
}
