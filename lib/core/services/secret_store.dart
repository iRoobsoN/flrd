import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Storage for secrets (auth tokens, user API keys).
///
/// Secrets must never land in plain JSON files under `~/.flrd/`.
/// The default implementation uses the OS credential vault
/// (Windows Credential Manager / DPAPI, macOS Keychain, libsecret).
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// OS-vault backed [SecretStore]. Failures are swallowed (logged):
/// a broken vault must degrade to "logged out / no key", never crash.
class VaultSecretStore implements SecretStore {
  final FlutterSecureStorage _storage;

  const VaultSecretStore([this._storage = const FlutterSecureStorage()]);

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      debugPrint('[SecretStore] read failed: $e');
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (e) {
      debugPrint('[SecretStore] write failed: $e');
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      debugPrint('[SecretStore] delete failed: $e');
    }
  }
}

/// In-memory [SecretStore] for tests.
class MemorySecretStore implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

final MemorySecretStore _testStore = MemorySecretStore();

/// Default store: OS vault in the app, in-memory under `flutter test`
/// (platform channels are unavailable there).
SecretStore defaultSecretStore() {
  if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
    return _testStore;
  }
  return const VaultSecretStore();
}

/// Well-known secret keys.
abstract final class SecretKeys {
  static const String authIdToken = 'flrd.auth.idToken';
  static const String authRefreshToken = 'flrd.auth.refreshToken';
  static const String geminiApiKey = 'flrd.ai.geminiApiKey';
}
