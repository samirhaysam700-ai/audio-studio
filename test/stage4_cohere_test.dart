import 'package:audio_studio/core/errors/app_failure.dart';
import 'package:audio_studio/data/services/secure_key_store.dart';
import 'package:audio_studio/domain/entities/transcription_request.dart';
import 'package:audio_studio/engines/cohere/cohere_engine_plugin.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryKeyStore implements ApiKeyStore {
  String? _key;

  @override
  Future<void> deleteCohereApiKey() async => _key = null;

  @override
  Future<bool> hasCohereApiKey() async => _key != null && _key!.isNotEmpty;

  @override
  Future<String?> readCohereApiKey() async => _key;

  @override
  Future<void> saveCohereApiKey(String apiKey) async => _key = apiKey;
}

void main() {
  group('Stage 4 Cohere Online Plugin', () {
    test('Supports cohere-transcribe-2.0 and cohere-transcribe-2.0-nano', () async {
      final store = _InMemoryKeyStore();
      final plugin = CohereEnginePlugin(keyStore: store);

      expect(plugin.isOffline, isFalse);
      expect(
        plugin.supportedModels.map((m) => m.id),
        containsAll([
          CohereEnginePlugin.transcribe2ModelId,
          CohereEnginePlugin.transcribe2NanoModelId,
        ]),
      );

      expect(await plugin.isModelReady(CohereEnginePlugin.transcribe2Model), isFalse);
      await store.saveCohereApiKey('test-key-from-user');
      expect(await plugin.isModelReady(CohereEnginePlugin.transcribe2Model), isTrue);
    });

    test('Throws Arabic apiKeyMissing error if key is absent', () async {
      final plugin = CohereEnginePlugin(keyStore: _InMemoryKeyStore());
      const req = TranscriptionRequest(
        sourceFilePath: '/tmp/a.wav',
        preparedWav16kPath: '/tmp/a.wav',
        model: CohereEnginePlugin.transcribe2Model,
      );

      expect(
        () => plugin.transcribe(req),
        throwsA(
          isA<AppFailure>().having((f) => f.code, 'code', FailureCode.apiKeyMissing),
        ),
      );
    });

    test('Parses verbose_json response with segments accurately', () {
      final parsed = CohereEnginePlugin.parseResponse(
        {
          'language': 'ar',
          'text': 'أهلاً وسهلاً بكم في أوديو ستوديو',
          'segments': [
            {'start': 0.0, 'end': 1.5, 'text': 'أهلاً وسهلاً بكم'},
            {'start': 1.5, 'end': 3.2, 'text': 'في أوديو ستوديو'},
          ],
        },
        fallbackLanguage: 'ar',
      );
      expect(parsed.detectedLanguage, 'ar');
      expect(parsed.segments.length, 2);
      expect(parsed.segments[1].start, const Duration(milliseconds: 1500));
      expect(parsed.segments[1].text, 'في أوديو ستوديو');
    });
  });
}
