import 'package:audio_studio/core/errors/app_failure.dart';
import 'package:audio_studio/data/services/secure_key_store.dart';
import 'package:audio_studio/domain/entities/model_spec.dart';
import 'package:audio_studio/domain/entities/transcription_request.dart';
import 'package:audio_studio/engines/elevenlabs/elevenlabs_engine_plugin.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryElevenLabsKeyStore implements ApiKeyStore {
  String? _cohereKey;
  String? _elevenLabsKey;

  @override
  Future<void> deleteCohereApiKey() async => _cohereKey = null;

  @override
  Future<bool> hasCohereApiKey() async =>
      _cohereKey != null && _cohereKey!.isNotEmpty;

  @override
  Future<String?> readCohereApiKey() async => _cohereKey;

  @override
  Future<void> saveCohereApiKey(String apiKey) async => _cohereKey = apiKey;

  @override
  Future<void> deleteElevenLabsApiKey() async => _elevenLabsKey = null;

  @override
  Future<bool> hasElevenLabsApiKey() async =>
      _elevenLabsKey != null && _elevenLabsKey!.isNotEmpty;

  @override
  Future<String?> readElevenLabsApiKey() async => _elevenLabsKey;

  @override
  Future<void> saveElevenLabsApiKey(String apiKey) async =>
      _elevenLabsKey = apiKey;
}

void main() {
  group('Stage 7 ElevenLabs Online Plugin', () {
    test('Supports scribe_v3 and scribe_v2 and checks encrypted key readiness',
        () async {
      final store = _InMemoryElevenLabsKeyStore();
      final plugin = ElevenLabsEnginePlugin(keyStore: store);

      expect(plugin.isOffline, isFalse);
      expect(plugin.kind, EngineKind.elevenLabsOnline);
      expect(
        plugin.supportedModels.map((m) => m.id),
        containsAll([
          ElevenLabsEnginePlugin.scribeV3ModelId,
          ElevenLabsEnginePlugin.scribeV2ModelId,
        ]),
      );

      expect(
        await plugin.isModelReady(ElevenLabsEnginePlugin.scribeV3Model),
        isFalse,
      );
      await store.saveElevenLabsApiKey('sk_test_user_key');
      expect(
        await plugin.isModelReady(ElevenLabsEnginePlugin.scribeV3Model),
        isTrue,
      );
    });

    test('Throws Arabic apiKeyMissing error if key is absent', () async {
      final plugin = ElevenLabsEnginePlugin(
        keyStore: _InMemoryElevenLabsKeyStore(),
        isDiarizeEnabled: () async => false,
      );
      const req = TranscriptionRequest(
        sourceFilePath: '/tmp/a.wav',
        preparedWav16kPath: '/tmp/a.wav',
        model: ElevenLabsEnginePlugin.scribeV3Model,
      );

      expect(
        () => plugin.transcribe(req),
        throwsA(
          isA<AppFailure>()
              .having((f) => f.code, 'code', FailureCode.apiKeyMissing),
        ),
      );
    });

    test('Builds request fields omitting language_code when auto', () {
      final autoFields = ElevenLabsEnginePlugin.buildRequestFields(
        modelId: ElevenLabsEnginePlugin.scribeV3ModelId,
        language: 'auto',
        diarize: false,
      );
      expect(autoFields['model_id'], 'scribe_v3');
      expect(autoFields['timestamps_granularity'], 'word');
      expect(autoFields['diarize'], 'false');
      expect(autoFields.containsKey('language_code'), isFalse);

      final arFields = ElevenLabsEnginePlugin.buildRequestFields(
        modelId: ElevenLabsEnginePlugin.scribeV2ModelId,
        language: 'ar',
        diarize: true,
      );
      expect(arFields['model_id'], 'scribe_v2');
      expect(arFields['language_code'], 'ar');
      expect(arFields['diarize'], 'true');
    });

    test('Parses ElevenLabs words skipping spacing and grouping speakers', () {
      final parsed = ElevenLabsEnginePlugin.parseResponse(
        {
          'language_code': 'ara',
          'text': 'أهلاً بك. كيف حالك؟',
          'words': [
            {
              'text': 'أهلاً',
              'start': 0.1,
              'end': 0.5,
              'type': 'word',
              'speaker_id': 'speaker_0',
            },
            {
              'text': ' ',
              'start': 0.5,
              'end': 0.55,
              'type': 'spacing',
              'speaker_id': 'speaker_0',
            },
            {
              'text': 'بك.',
              'start': 0.55,
              'end': 0.9,
              'type': 'word',
              'speaker_id': 'speaker_0',
            },
            {
              'text': 'كيف',
              'start': 1.2,
              'end': 1.5,
              'type': 'word',
              'speaker_id': 'speaker_1',
            },
            {
              'text': ' ',
              'start': 1.5,
              'end': 1.55,
              'type': 'spacing',
              'speaker_id': 'speaker_1',
            },
            {
              'text': 'حالك؟',
              'start': 1.55,
              'end': 2.0,
              'type': 'word',
              'speaker_id': 'speaker_1',
            },
          ],
        },
        fallbackLanguage: 'ar',
        includeSpeakerLabels: true,
      );

      expect(parsed.detectedLanguage, 'ara');
      expect(parsed.segments.length, 2);
      expect(parsed.segments[0].text, 'المتحدث 1: أهلاً بك.');
      expect(parsed.segments[0].start, const Duration(milliseconds: 100));
      expect(parsed.segments[0].end, const Duration(milliseconds: 900));
      expect(parsed.segments[1].text, 'المتحدث 2: كيف حالك؟');
      expect(parsed.segments[1].start, const Duration(milliseconds: 1200));
      expect(parsed.text, 'المتحدث 1: أهلاً بك.\nالمتحدث 2: كيف حالك؟');
    });

    test('Falls back cleanly to raw text when words list is empty', () {
      final parsed = ElevenLabsEnginePlugin.parseResponse(
        {
          'language_code': 'ar',
          'text': 'تجربة تفريغ سريعة عبر إيليفن لابس',
          'words': const [],
        },
        fallbackLanguage: 'ar',
        fallbackDuration: const Duration(seconds: 4),
      );
      expect(parsed.segments.length, 1);
      expect(parsed.segments.first.end, const Duration(seconds: 4));
      expect(parsed.text, 'تجربة تفريغ سريعة عبر إيليفن لابس');
    });
  });
}
