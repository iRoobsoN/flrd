import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flrd/core/services/secret_store.dart';
import 'package:flrd/features/auth/domain/user_account.dart';
import 'package:flrd/features/auth/services/firebase_auth_service.dart';

void main() {
  group('Secret vault persistence', () {
    late Directory tempDir;
    late MemorySecretStore secrets;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('flrd_secret_test');
      secrets = MemorySecretStore();
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('auth session file never contains tokens', () async {
      final path = '${tempDir.path}/auth_session.json';
      final service = FirebaseAuthService(
        apiKey: 'test',
        sessionFilePath: path,
        secretStore: secrets,
      );
      await service.saveSession(
        const UserAccount(
          uid: 'u1',
          email: 'a@b.c',
          idToken: 'ID-SECRET',
          refreshToken: 'REFRESH-SECRET',
        ),
      );
      final content = await File(path).readAsString();
      expect(content, isNot(contains('ID-SECRET')));
      expect(content, isNot(contains('REFRESH-SECRET')));
      expect(secrets.values[SecretKeys.authIdToken], 'ID-SECRET');

      final restored = await service.restoreSession();
      expect(restored?.idToken, 'ID-SECRET');
      expect(restored?.refreshToken, 'REFRESH-SECRET');

      await service.clearSession();
      expect(secrets.values, isEmpty);
    });

    test('legacy plaintext tokens migrate to vault and file is scrubbed',
        () async {
      final path = '${tempDir.path}/auth_session.json';
      await File(path).writeAsString(jsonEncode({
        'uid': 'u1',
        'email': 'a@b.c',
        'idToken': 'LEGACY-ID',
        'refreshToken': 'LEGACY-REFRESH',
      }));
      final service = FirebaseAuthService(
        apiKey: 'test',
        sessionFilePath: path,
        secretStore: secrets,
      );
      final restored = await service.restoreSession();
      expect(restored?.idToken, 'LEGACY-ID');
      expect(secrets.values[SecretKeys.authRefreshToken], 'LEGACY-REFRESH');
      final content = await File(path).readAsString();
      expect(content, isNot(contains('LEGACY')));
    });
  });
}
