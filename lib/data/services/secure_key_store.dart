import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// واجهة تخزين المفاتيح السرية بشكل مشفر.
abstract class ApiKeyStore {
  Future<String?> readCohereApiKey();
  Future<void> saveCohereApiKey(String apiKey);
  Future<void> deleteCohereApiKey();
  Future<bool> hasCohereApiKey();
}

/// تنفيذ آمن يستخدم Android Keystore (AES-GCM + RSA-OAEP) عبر flutter_secure_storage.
class SecureApiKeyStore implements ApiKeyStore {
  SecureApiKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
            );

  static const String _cohereApiKeyStorageKey = 'audio_studio_cohere_api_key';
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
}
