import 'package:audio_studio/core/errors/app_failure.dart';
import 'package:audio_studio/data/services/audio_editor_service.dart';
import 'package:audio_studio/domain/entities/audio_edit_options.dart';
import 'package:audio_studio/engines/whisper/whisper_engine_plugin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Stage 6 Audio Editor FFmpeg Filters & Fixes', () {
    test('buildAtempoFilterChain chains filters within FFmpeg 0.5-2.0 limits', () {
      expect(AudioEditorService.buildAtempoFilterChain(1.25), 'atempo=1.250');
      expect(
        AudioEditorService.buildAtempoFilterChain(2.5),
        'atempo=2.0,atempo=1.250',
      );
      expect(
        AudioEditorService.buildAtempoFilterChain(0.25),
        'atempo=0.5,atempo=0.500',
      );
    });

    test('buildRemoveSilenceArgs builds valid silenceremove filter', () {
      final args = AudioEditorService.buildRemoveSilenceArgs(
        inputPath: '/tmp/in.mp3',
        outputPath: '/tmp/out.mp3',
        options: const SilenceRemovalOptions(
          thresholdDb: -32,
          minSilenceSeconds: 0.6,
          keepPaddingSeconds: 0.15,
          outputFormat: OutputAudioFormat.mp3,
        ),
      );
      final afIndex = args.indexOf('-af');
      expect(afIndex, isNonNegative);
      final filter = args[afIndex + 1];
      expect(filter, contains('silenceremove='));
      expect(filter, contains('start_threshold=-32.0dB'));
      expect(filter, contains('stop_duration=0.60'));
      expect(filter, contains('stop_silence=0.15'));
    });

    test('buildDenoiseArgs applies bandpass, valid afftdn range, and loudnorm', () {
      for (final strength in DenoiseStrength.values) {
        expect(strength.noiseFloorDb, inInclusiveRange(-80, -20));
        expect(strength.noiseReductionDb, inInclusiveRange(1, 97));
      }
      final args = AudioEditorService.buildDenoiseArgs(
        inputPath: '/tmp/in.wav',
        outputPath: '/tmp/out.wav',
        options: const DenoiseOptions(
          strength: DenoiseStrength.strong,
          speechBandpass: true,
          normalizeLoudness: true,
          outputFormat: OutputAudioFormat.wav,
        ),
      );
      final filter = args[args.indexOf('-af') + 1];
      expect(filter, contains('highpass=f=80'));
      expect(filter, contains('lowpass=f=8000'));
      expect(filter, contains('afftdn=nr=24:nf=-24'));
      expect(filter, contains('loudnorm='));
    });

    test('buildExtractVocalsArgs uses Mid extraction for stereo and skips pan for mono', () {
      final stereoArgs = AudioEditorService.buildExtractVocalsArgs(
        inputPath: '/tmp/song.mp3',
        outputPath: '/tmp/vocals.mp3',
        isStereo: true,
        options: const SeparationOptions(
          mode: SeparationMode.extractVocals,
          applyDenoise: true,
        ),
      );
      final stereoFilter = stereoArgs[stereoArgs.indexOf('-af') + 1];
      expect(stereoFilter, contains('pan=mono|c0=0.5*c0+0.5*c1'));
      expect(stereoFilter, contains('afftdn='));

      final monoArgs = AudioEditorService.buildExtractVocalsArgs(
        inputPath: '/tmp/voice.wav',
        outputPath: '/tmp/vocals.wav',
        isStereo: false,
        options: const SeparationOptions(
          mode: SeparationMode.extractVocals,
          applyDenoise: false,
        ),
      );
      final monoFilter = monoArgs[monoArgs.indexOf('-af') + 1];
      expect(monoFilter, isNot(contains('pan=mono')));
      expect(monoFilter, isNot(contains('afftdn=')));
    });

    test('buildExtractMusicArgs cancels center channel for karaoke extraction', () {
      final args = AudioEditorService.buildExtractMusicArgs(
        inputPath: '/tmp/song.mp3',
        outputPath: '/tmp/music.mp3',
        options: const SeparationOptions(mode: SeparationMode.extractMusic),
      );
      final filter = args[args.indexOf('-af') + 1];
      expect(filter, contains('pan=stereo|c0=c0-c1|c1=c1-c0'));
    });

    test('buildTrimArgs and buildVolumeNormalizeArgs generate expected arguments', () {
      final trimArgs = AudioEditorService.buildTrimArgs(
        inputPath: '/tmp/in.mp3',
        outputPath: '/tmp/trim.mp3',
        options: const TrimOptions(
          start: Duration(seconds: 5),
          end: Duration(seconds: 20),
        ),
      );
      expect(trimArgs, containsAllInOrder(['-ss', '5.000', '-i', '/tmp/in.mp3', '-t', '15.000']));

      final volArgs = AudioEditorService.buildVolumeNormalizeArgs(
        inputPath: '/tmp/in.mp3',
        outputPath: '/tmp/norm.mp3',
        options: const VolumeNormalizeOptions(gainDb: 4.5, normalizeLoudness: true),
      );
      final filter = volArgs[volArgs.indexOf('-af') + 1];
      expect(filter, contains('volume=4.5dB'));
      expect(filter, contains('loudnorm='));
    });

    test('ArabicErrorMapper handles content:// URIs and corrupt GGML errors', () {
      final uriFailure = ArabicErrorMapper.map(Exception('content://com.whatsapp/audio/123'));
      expect(uriFailure.code, FailureCode.invalidAudioFormat);

      final ggmlFailure = ArabicErrorMapper.map(Exception('failed to load ggml model header'));
      expect(ggmlFailure.code, FailureCode.modelLoadFailed);
      expect(ggmlFailure.arabicMessage, contains('إعادة التحميل'));
    });

    test('Whisper model URLs are pinned to immutable revision', () {
      for (final model in [
        WhisperEnginePlugin.tinyModel,
        WhisperEnginePlugin.baseMultilingualModel,
        WhisperEnginePlugin.smallModel,
        WhisperEnginePlugin.mediumModel,
        WhisperEnginePlugin.largeV3TurboQuantizedModel,
      ]) {
        expect(model.artifacts.first.url, contains('5359861c739e955e79d9a303bcbc70fb988958b1'));
        expect(model.sizeBytes, greaterThan(50 * 1024 * 1024));
      }
    });
  });
}
