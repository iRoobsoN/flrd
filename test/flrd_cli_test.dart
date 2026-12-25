import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flrd/cli/flrd_cli.dart';

/// Runner falso: responde versões por executável, sem depender da máquina.
CliCommandRunner fakeRunner({
  Set<String> missing = const {},
  String adbDevices = 'List of devices attached\nemulator-5554\tdevice\n',
}) {
  return (executable, arguments, {workingDirectory}) async {
    final id = executable.replaceAll(RegExp(r'\.(bat|cmd|exe)$'), '');
    if (missing.contains(id)) {
      throw ProcessException(executable, arguments, 'not found');
    }
    if (id == 'adb' && arguments.contains('devices')) {
      return ProcessResult(0, 0, adbDevices, '');
    }
    return ProcessResult(0, 0, '$id version 1.2.3\n', '');
  };
}

Future<Directory> brilhoCarFixture() async {
  final dir = await Directory.systemTemp.createTemp('flrd_cli_test_');
  Future<void> write(String relative, String content) async {
    final file = File(p.join(dir.path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsString(content);
  }

  await write('pubspec.yaml', '''
name: brilhocar
description: fixture
environment:
  sdk: ^3.0.0
dependencies:
  flutter:
    sdk: flutter
  firebase_core: ^5.2.0
  cloud_firestore: ^7.2.0
  firebase_auth: ^7.1.0
dev_dependencies:
  flutter_test:
    sdk: flutter
''');
  await write('lib/main.dart', '''
import 'package:go_router/go_router.dart';
final router = GoRouter(routes: [
  GoRoute(path: '/', builder: (c, s) => throw UnimplementedError()),
  GoRoute(path: '/dashboard', builder: (c, s) => throw UnimplementedError()),
]);
''');
  await write('lib/firebase_options.dart', '''
class DefaultFirebaseOptions {
  static const android = FirebaseOptions(
    apiKey: 'AIza-real-android-key',
    projectId: 'brilhocar-saas',
  );
  static const ios = FirebaseOptions(
    apiKey: 'REPLACE_WITH_IOS_KEY',
    projectId: 'brilhocar-saas',
  );
}
''');
  await write(
    'android/app/src/main/AndroidManifest.xml',
    '<manifest><uses-permission android:name="android.permission.INTERNET"/>'
        '<uses-permission android:name="android.permission.CAMERA"/></manifest>',
  );
  await write(
    'android/app/build.gradle.kts',
    'android { defaultConfig { applicationId = "com.brilhocar" } }',
  );
  await write('android/app/google-services.json', '{}');
  await write(
    'firebase.json',
    '{"firestore":{"rules":"firestore.rules","location":"southamerica-east1"},'
        '"hosting":{"public":"build/web"}}',
  );
  await write('.firebaserc', '{"projects":{"default":"brilhocar-saas"}}');
  await write('firestore.rules', 'rules_version = "2";');
  return dir;
}

void main() {
  group('doctor', () {
    test('--json emite JSON puro versionado e exit 0 quando pronto', () async {
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run(['doctor', '--json']);
      expect(outcome.exitCode, 0);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect(json['schemaVersion'], 1);
      expect(json['command'], 'doctor');
      expect(json['ok'], isTrue);
      expect(json['ready'], isTrue);
      final tools = (json['tools'] as List).cast<Map<String, dynamic>>();
      expect(
        tools.map((t) => t['id']),
        containsAll([
          'flutter',
          'dart',
          'java',
          'adb',
          'firebase',
          'node',
          'flutterfire',
        ]),
      );
      expect(tools.every((t) => t['installed'] == true), isTrue);
      final devices = (json['devices'] as List).cast<Map<String, dynamic>>();
      expect(devices.single['state'], 'device');
    });

    test('sem flutter/dart: exit 2 e ready false', () async {
      final cli = FlrdCli(
        runner: fakeRunner(missing: {'flutter', 'dart', 'adb'}),
        isWindows: false,
      );
      final outcome = await cli.run(['doctor', '--json']);
      expect(outcome.exitCode, 2);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect(json['ready'], isFalse);
      expect(json['devices'], isEmpty);
      expect((json['nextSteps'] as List), isNotEmpty);
    });

    test('dispositivo unauthorized aparece no JSON', () async {
      final cli = FlrdCli(
        runner: fakeRunner(
          adbDevices: 'List of devices attached\nABC123\tunauthorized\n',
        ),
        isWindows: false,
      );
      final outcome = await cli.run(['doctor', '--json']);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      final devices = (json['devices'] as List).cast<Map<String, dynamic>>();
      expect(devices.single['state'], 'unauthorized');
    });

    test('argumento extra é erro de uso em JSON, exit 1', () async {
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run(['doctor', 'extra', '--json']);
      expect(outcome.exitCode, 1);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect(json['ok'], isFalse);
      expect((json['error'] as Map)['code'], 'usage');
    });
  });

  group('project inspect', () {
    test('fixture tipo BrilhoCar', () async {
      final dir = await brilhoCarFixture();
      addTearDown(() => dir.delete(recursive: true));
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run(['project', 'inspect', dir.path, '--json']);
      expect(outcome.exitCode, 0);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect(json['schemaVersion'], 1);
      expect(json['command'], 'project inspect');
      final project = json['project'] as Map<String, dynamic>;
      expect(project['name'], 'brilhocar');
      expect(project['androidApplicationId'], 'com.brilhocar');
      expect(
        (project['dependencies'] as Map).keys,
        containsAll(['firebase_core', 'cloud_firestore', 'firebase_auth']),
      );
      expect(
        project['androidPermissions'],
        containsAll([
          'android.permission.INTERNET',
          'android.permission.CAMERA',
        ]),
      );
      final routes = json['routes'] as Map<String, dynamic>;
      expect(routes['count'], 2);
      expect(routes['paths'], containsAll(['/', '/dashboard']));
      final firebase = json['firebase'] as Map<String, dynamic>;
      // iOS placeholder não condena config real Android.
      expect(firebase['configured'], isTrue);
      expect(firebase['projectId'], 'brilhocar-saas');
      expect(firebase['googleServicesJsonExists'], isTrue);
    });

    test('caminho inválido é erro JSON claro, exit 1', () async {
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run([
        'project',
        'inspect',
        '/nao/existe/mesmo',
        '--json',
      ]);
      expect(outcome.exitCode, 1);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect(json['ok'], isFalse);
      expect((json['error'] as Map)['code'], 'invalid_path');
    });

    test('pasta sem pubspec é erro JSON claro', () async {
      final dir = await Directory.systemTemp.createTemp('flrd_cli_empty_');
      addTearDown(() => dir.delete(recursive: true));
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run(['project', 'inspect', dir.path, '--json']);
      expect(outcome.exitCode, 1);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect((json['error'] as Map)['message'], contains('pubspec.yaml'));
    });
  });

  group('firebase plan', () {
    test('plano somente leitura, sem executar nada', () async {
      final dir = await brilhoCarFixture();
      addTearDown(() => dir.delete(recursive: true));
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run(['firebase', 'plan', dir.path, '--json']);
      expect(outcome.exitCode, 0);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect(json['command'], 'firebase plan');
      expect(json['executed'], isFalse);
      final options = json['options'] as Map<String, dynamic>;
      expect(options['projectId'], 'brilhocar-saas');
      expect(options['region'], 'southamerica-east1');
      expect(options['services'], ['auth', 'firestore', 'hosting']);
      final steps = (json['steps'] as List).cast<Map<String, dynamic>>();
      expect(steps, isNotEmpty);
      expect(steps.every((s) => s.containsKey('kind')), isTrue);
      // Escopo gratuito padrão: nenhum passo exige Blaze.
      expect(steps.any((s) => s['requiresBlaze'] == true), isFalse);
    });

    test('serviço desconhecido é erro de validação', () async {
      final dir = await brilhoCarFixture();
      addTearDown(() => dir.delete(recursive: true));
      final cli = FlrdCli(runner: fakeRunner(), isWindows: false);
      final outcome = await cli.run([
        'firebase',
        'plan',
        dir.path,
        '--services=auth,banana',
        '--json',
      ]);
      expect(outcome.exitCode, 1);
      final json = jsonDecode(outcome.stdoutText) as Map<String, dynamic>;
      expect((json['error'] as Map)['code'], 'invalid_service');
    });
  });

  test('shims Windows resolvidos sem shell', () {
    final cli = FlrdCli(runner: fakeRunner(), isWindows: true);
    expect(cli.executableFor('flutter'), 'flutter.bat');
    expect(cli.executableFor('dart'), 'dart.bat');
    expect(cli.executableFor('firebase'), 'firebase.cmd');
    expect(cli.executableFor('flutterfire'), 'flutterfire.bat');
    expect(cli.executableFor('adb'), 'adb.exe');
  });
}
