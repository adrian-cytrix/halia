import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

import '../../domain/assistant/ai_provider.dart';
import '../../domain/failures.dart';
import '../../domain/repositories/assistant_repository.dart';

/// Assistant settings and API keys in the system's secure storage
/// (Windows Credential Manager, macOS/iOS Keychain, Android Keystore,
/// Linux libsecret). Keys never go into halia.cocoon or its backups.
@LazySingleton(as: AssistantSettingsRepository)
class SecureAssistantSettingsRepository implements AssistantSettingsRepository {
  SecureAssistantSettingsRepository(this._storage);

  final FlutterSecureStorage _storage;

  static const _prefix = 'halia.assistant.';
  static const providerKey = '${_prefix}provider';
  static const consentKey = '${_prefix}consent';
  static String modelKey(AiProvider p) => '${_prefix}model.${p.name}';
  static String apiKeyKey(AiProvider p) => '${_prefix}key.${p.name}';

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on Failure {
      rethrow;
    } catch (e) {
      throw StorageFailure('secure storage: ${e.runtimeType}');
    }
  }

  @override
  Future<AiProvider> getProvider() => _guard(
    () async => AiProvider.byName(await _storage.read(key: providerKey)),
  );

  @override
  Future<void> saveProvider(AiProvider provider) =>
      _guard(() => _storage.write(key: providerKey, value: provider.name));

  @override
  Future<String> getModel(AiProvider provider) => _guard(() async {
    final stored = await _storage.read(key: modelKey(provider));
    return stored == null || stored.trim().isEmpty
        ? provider.defaultModel
        : stored;
  });

  @override
  Future<void> saveModel(AiProvider provider, String model) {
    final m = model.trim();
    if (m.isEmpty) throw const ValidationFailure('Enter a model name.');
    return _guard(() => _storage.write(key: modelKey(provider), value: m));
  }

  @override
  Future<String?> getApiKey(AiProvider provider) =>
      _guard(() => _storage.read(key: apiKeyKey(provider)));

  @override
  Future<void> saveApiKey(AiProvider provider, String key) {
    final k = key.trim();
    if (k.isEmpty) throw const ValidationFailure('Paste your API key.');
    return _guard(() => _storage.write(key: apiKeyKey(provider), value: k));
  }

  @override
  Future<void> deleteApiKey(AiProvider provider) =>
      _guard(() => _storage.delete(key: apiKeyKey(provider)));

  @override
  Future<bool> getConsent() =>
      _guard(() async => await _storage.read(key: consentKey) == 'yes');

  @override
  Future<void> saveConsent(bool consent) => _guard(
    () => consent
        ? _storage.write(key: consentKey, value: 'yes')
        : _storage.delete(key: consentKey),
  );
}
