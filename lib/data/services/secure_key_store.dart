import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// واجهة تخزين المفاتيح السرية بشكل مشفر.
abstract class ApiKeyStore {
  Future<String?> readCohereApiKey();
  Future<void> saveCohereApiKey(String apiKey);
  Future<void> deleteCohereApiKey();
  Future<bool> hasCohereApiKey();

  Future<String?> readElevenLabsApiKey();
  Future<void> saveElevenLabsApiKey(String apiKey);
  Future<void> deleteElevenLabsApiKey();
  Future<bool> hasElevenLabsApiKey();
}

/// تنفيذ آمن يستخدم Android Keystore (AES-GCM + RSA-OAEP) عبر flutter_secure_storage.
class SecureApiKeyStore implements ApiKeyStore {
  SecureApiKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
            );

  static const String _cohereApiKeyStorageKey = 'audio_studio_cohere_api_key';
  static const String _elevenLabsApiKeyStorageKey =
      'audio_studio_elevenlabs_api_key';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readCohereApiKey() async {
    final value = await _storage.read(key: _cohereApiKeyStorageKey);
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  @override
  Future<void> saveCohereApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await deleteCohereApiKey();
      return;
    }
    await _storage.write(key: _cohereApiKeyStorageKey, value: trimmed);
  }

  @override
  Future<void> deleteCohereApiKey() async {
    await _storage.delete(key: _cohereApiKeyStorageKey);
  }

  @override
  Future<bool> hasCohereApiKey() async {
    final key = await readCohereApiKey();
    return key != null && key.isNotEmpty;
  }

  @override
  Future<String?> readElevenLabsApiKey() async {
    final value = await _storage.read(key: _elevenLabsApiKeyStorageKey);
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  @override
  Future<void> saveElevenLabsApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await deleteElevenLabsApiKey();
      return;
    }
    await _storage.write(key: _elevenLabsApiKeyStorageKey, value: trimmed);
  }

  @override
  Future<void> deleteElevenLabsApiKey() async {
    await _storage.delete(key: _elevenLabsApiKeyStorageKey);
  }

  @override
  Future<bool> hasElevenLabsApiKey() async {
    final key = await readElevenLabsApiKey();
    return key != null && key.isNotEmpty;
  }
}
