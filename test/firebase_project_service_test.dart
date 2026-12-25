import 'dart:io';

import 'package:flrd/core/localization/app_strings.dart';
import 'package:flrd/features/projects/models/registered_project.dart';
import 'package:flrd/features/studio/presentation/firebase_hub.dart';
import 'package:flrd/features/studio/services/firebase_project_service.dart';
import 'package:flrd/features/wizard/models/project_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Future<Directory> _fixture(Map<String, String> files) async {
  final dir = await Directory.systemTemp.createTemp('flrd_firebase_test_');
  for (final entry in files.entries) {
    final file = File(p.join(dir.path, entry.key));
    await file.parent.create(recursive: true);
    await file.writeAsString(entry.value);
  }
  return dir;
}

/// Fixture no formato do BrilhoCar real: deps Firebase presentes,
/// firebase_options placeholder, firebase.json/rules/functions existentes,
/// sem google-services.json nem .firebaserc.
Map<String, String> _brilhoCarLike() => {
      'pubspec.yaml': '''
name: brilhocar
description: "BrilhoCar"
version: 1.0.0+1
environment:
  sdk: ^3.13.7
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  firebase_core: ^5.2.0
  cloud_firestore: ^7.2.0
  firebase_auth: ^7.1.0
dev_dependencies:
  flutter_test:
    sdk: flutter
flutter:
  uses-material-design: true
''',
      'lib/firebase_options.dart': '''
class DefaultFirebaseOptions {
  static const web = FirebaseOptions(
    apiKey: 'REPLACE_WITH_WEB_API_KEY',
    appId: '1:000000000000:web:0000000000000000000000',
    projectId: 'brilhocar-saas',
  );
}
''',
      'firebase.json': '''
{
  "firestore": {
    "rules": "firestore.rules",
    "indexes": "firestore.indexes.json",
    "database": "(default)",
    "location": "southamerica-east1"
  },
  "hosting": {"public": "build/web"},
  "functions": [{"source": "functions", "runtime": "nodejs20"}]
}
''',
      'firestore.rules': 'rules_version = \'2\';',
      'firestore.indexes.json': '{"indexes": []}',
      'functions/package.json': '{"name": "functions"}',
      'android/app/build.gradle.kts': '''
android {
    defaultConfig {
        applicationId = "com.brilhocar"
    }
}
''',
    };

Map<String, String> _configuredLike() => {
      'pubspec.yaml': '''
name: meuapp
dependencies:
  flutter:
    sdk: flutter
  firebase_core: ^3.0.0
  firebase_auth: ^5.0.0
  cloud_firestore: ^5.0.0
  firebase_storage: ^12.0.0
  firebase_messaging: ^15.0.0
  cloud_functions: ^5.0.0
''',
      'lib/firebase_options.dart': '''
class DefaultFirebaseOptions {
  static const android = FirebaseOptions(
    apiKey: 'AIzaSyRealKeyForTestOnly1234567890',
    appId: '1:123456789012:android:abcdef',
    projectId: 'meuapp-prod',
  );
}
''',
      'firebase.json':
          '{"firestore": {}, "hosting": {"public": "build/web"}, "storage": {}}',
      '.firebaserc': '{"projects": {"default": "meuapp-prod"}}',
      'android/app/google-services.json': '{"project_info": {}}',
      'firestore.rules': 'rules_version = \'2\';',
      'storage.rules': 'rules_version = \'2\';',
      'android/app/build.gradle.kts':
          'android { defaultConfig { applicationId = "com.empresa.meuapp" } }',
    };

const _freeOptions = FirebaseProvisionOptions(
  projectId: 'brilhocar-saas',
  displayName: 'BrilhoCar',
);

void main() {
  setUp(() => AppStrings.current = AppLanguage.en);
  tearDown(() => AppStrings.current = AppLanguage.en);
  final service = FirebaseProjectService(isWindows: false);

  group('diagnóstico local', () {
    test(
      'placeholder tipo BrilhoCar é detectado como não configurado',
      () async {
        final dir = await _fixture(_brilhoCarLike());
        addTearDown(() => dir.delete(recursive: true));

        final d = await service.diagnose(dir.path);
        expect(d.isFlutterProject, isTrue);
        expect(d.pubspecName, 'brilhocar');
        expect(
          d.firebasePackages,
          containsAll(['firebase_core', 'cloud_firestore', 'firebase_auth']),
        );
        expect(d.firebaseOptionsExists, isTrue);
        expect(d.firebaseOptionsIsPlaceholder, isTrue);
        expect(d.isConfigured, isFalse);
        expect(d.projectIdFromOptions, 'brilhocar-saas');
        expect(d.effectiveProjectId, 'brilhocar-saas');
        expect(
          d.firebaseJsonServices,
          containsAll(['firestore', 'hosting', 'functions']),
        );
        expect(d.hostingPublicDir, 'build/web');
        expect(d.firestoreLocation, 'southamerica-east1');
        expect(d.googleServicesJsonExists, isFalse);
        expect(d.firestoreRulesExists, isTrue);
        expect(d.functionsPackageExists, isTrue);
        expect(d.androidApplicationId, 'com.brilhocar');
        // Auth/Firestore/Hosting já têm deps; Storage/Messaging/Functions não.
        expect(
          d.missingPackagesFor({
            FirebaseService.auth,
            FirebaseService.firestore,
            FirebaseService.hosting,
          }),
          isEmpty,
        );
        expect(
          d.missingPackagesFor({
            FirebaseService.storage,
            FirebaseService.messaging,
            FirebaseService.functions,
          }),
          ['firebase_storage', 'firebase_messaging', 'cloud_functions'],
        );
        expect(
          d.missingScaffoldFiles,
          containsAll(['.firebaserc', 'storage.rules']),
        );
        expect(d.missingScaffoldFiles, isNot(contains('firebase.json')));
      },
    );

    test('projeto configurado de verdade é reconhecido', () async {
      final dir = await _fixture(_configuredLike());
      addTearDown(() => dir.delete(recursive: true));

      final d = await service.diagnose(dir.path);
      expect(d.isConfigured, isTrue);
      expect(d.firebaseOptionsIsPlaceholder, isFalse);
      expect(d.effectiveProjectId, 'meuapp-prod');
      expect(d.googleServicesJsonExists, isTrue);
      expect(d.missingScaffoldFiles, isEmpty);
      expect(d.androidApplicationId, 'com.empresa.meuapp');
    });

    test('iOS placeholder não condena config real Android/Web', () async {
      final files = _configuredLike();
      files['lib/firebase_options.dart'] =
          "${files['lib/firebase_options.dart']}\n"
          "const ios = FirebaseOptions(apiKey: 'REPLACE_WITH_IOS_KEY', "
          "appId: '1:000000000000:ios:0', messagingSenderId: '0', "
          "projectId: 'meuapp-prod');\n";
      final dir = await _fixture(files);
      addTearDown(() => dir.delete(recursive: true));

      final d = await service.diagnose(dir.path);
      expect(d.firebaseOptionsIsPlaceholder, isFalse);
      expect(d.isConfigured, isTrue);
    });

    test('pasta sem pubspec não é projeto Flutter', () async {
      final dir = await _fixture({'README.md': 'oi'});
      addTearDown(() => dir.delete(recursive: true));
      final d = await service.diagnose(dir.path);
      expect(d.isFlutterProject, isFalse);
      expect(d.firebasePackages, isEmpty);
    });
  });

  group('validações', () {
    test('projectId segue a regra GCP/Firebase', () {
      expect(
        FirebaseProjectService.validateProjectId('brilhocar-saas'),
        isNull,
      );
      expect(FirebaseProjectService.validateProjectId('abc123'), isNull);
      for (final bad in [
        'BrilhoCar',
        'ab',
        '-brilhocar',
        'brilhocar-',
        'brilho_car',
        'brilho car',
        'a' * 31,
        'brilhocar; rm -rf /',
      ]) {
        expect(
          FirebaseProjectService.validateProjectId(bad),
          isNotNull,
          reason: bad,
        );
      }
    });

    test('display name, região, package e domínio', () {
      expect(FirebaseProjectService.validateDisplayName('BrilhoCar'), isNull);
      expect(FirebaseProjectService.validateDisplayName(''), isNotNull);
      expect(FirebaseProjectService.validateDisplayName('a' * 31), isNotNull);
      expect(
        FirebaseProjectService.validateDisplayName('nome "com aspas"'),
        isNotNull,
      );

      expect(
        FirebaseProjectService.validateRegion('southamerica-east1'),
        isNull,
      );
      expect(FirebaseProjectService.validateRegion('nam5'), isNull);
      expect(FirebaseProjectService.validateRegion('São Paulo'), isNotNull);
      expect(FirebaseProjectService.validateRegion(''), isNotNull);

      expect(
        FirebaseProjectService.validateAndroidPackage('com.brilhocar'),
        isNull,
      );
      expect(
        FirebaseProjectService.validateAndroidPackage('brilhocar'),
        isNotNull,
      );
      expect(
        FirebaseProjectService.validateAndroidPackage('Com.BrilhoCar'),
        isNotNull,
      );

      expect(FirebaseProjectService.validateCustomDomain(''), isNull);
      expect(
        FirebaseProjectService.validateCustomDomain('app.empresa.com.br'),
        isNull,
      );
      expect(
        FirebaseProjectService.validateCustomDomain(
          'https://app.empresa.com.br',
        ),
        isNotNull,
      );
      expect(FirebaseProjectService.validateCustomDomain('empresa'), isNotNull);
      expect(
        FirebaseProjectService.validateCustomDomain('app.empresa.com/x'),
        isNotNull,
      );
    });

    test('validateOptions exige plataforma e serviço', () {
      final errors = service.validateOptions(
        const FirebaseProvisionOptions(
          projectId: 'brilhocar-saas',
          displayName: 'BrilhoCar',
          platforms: {},
          services: {},
        ),
      );
      expect(errors.keys, containsAll(['platforms', 'services']));
      expect(service.validateOptions(_freeOptions), isEmpty);
    });
  });

  group('plano de provisionamento', () {
    Future<List<FirebasePlanStep>> planFor(
      FirebaseProvisionOptions options,
    ) async {
      final dir = await _fixture(_brilhoCarLike());
      addTearDown(() => dir.delete(recursive: true));
      final diagnosis = await service.diagnose(dir.path);
      return service.buildPlan(options: options, diagnosis: diagnosis);
    }

    test(
      'plano gratuito Auth+Firestore+Hosting: ordem e confirmações',
      () async {
        final plan = await planFor(_freeOptions);
        final ids = plan.map((s) => s.id).toList();

        expect(ids.first, 'check_firebase_cli');
        expect(
          ids,
          containsAllInOrder([
            'firebase_login',
            'list_projects',
            'create_project',
            'flutterfire_configure',
            'firestore_check',
            'firestore_create',
            'auth_providers_console',
            'deploy_firestore_rules',
            'deploy_hosting',
          ]),
        );
        // Sem Functions: nenhum passo exige Blaze.
        expect(plan.where((s) => s.requiresBlaze), isEmpty);
        expect(ids, isNot(contains('deploy_functions')));
        // Deps já presentes: sem passo de pub add.
        expect(ids, isNot(contains('add_dependencies')));

        final byId = {for (final s in plan) s.id: s};
        expect(byId['list_projects']!.kind, FirebaseStepKind.readOnly);
        expect(byId['list_projects']!.requiresConfirmation, isFalse);
        expect(byId['create_project']!.kind, FirebaseStepKind.cloudMutation);
        expect(byId['create_project']!.requiresConfirmation, isTrue);
        expect(byId['create_project']!.arguments, [
          'projects:create',
          'brilhocar-saas',
          '--display-name',
          'BrilhoCar',
        ]);
        expect(byId['flutterfire_configure']!.arguments, [
          'configure',
          '--project=brilhocar-saas',
          '--platforms=android,web',
          '--yes',
        ]);
        expect(byId['firestore_create']!.arguments, [
          'firestore:databases:create',
          '(default)',
          '--location=southamerica-east1',
          '--project=brilhocar-saas',
        ]);
        // Auth é guiado no console, sem comando executável.
        expect(
          byId['auth_providers_console']!.kind,
          FirebaseStepKind.consoleGuided,
        );
        expect(byId['auth_providers_console']!.isExecutable, isFalse);
        expect(
          byId['auth_providers_console']!.consoleUrl,
          contains('authentication/providers'),
        );
        // Deploy em dry-run por padrão.
        expect(
          byId['deploy_firestore_rules']!.arguments,
          contains('--dry-run'),
        );
        expect(byId['deploy_hosting']!.arguments, contains('--dry-run'));
        expect(byId['deploy_hosting']!.requiresConfirmation, isTrue);
      },
    );

    test('dry-run desligado remove a flag e mantém confirmação', () async {
      final plan = await planFor(_freeOptions.copyWith(dryRunDeploy: false));
      final deploy = plan.firstWhere((s) => s.id == 'deploy_hosting');
      expect(deploy.arguments, isNot(contains('--dry-run')));
      expect(deploy.requiresConfirmation, isTrue);
    });

    test('Functions marca Blaze no passo guiado e no deploy', () async {
      final plan = await planFor(
        _freeOptions.copyWith(
          services: {
            FirebaseService.auth,
            FirebaseService.firestore,
            FirebaseService.hosting,
            FirebaseService.functions,
          },
        ),
      );
      final byId = {for (final s in plan) s.id: s};
      expect(byId['functions_blaze_console']!.requiresBlaze, isTrue);
      expect(
        byId['functions_blaze_console']!.kind,
        FirebaseStepKind.consoleGuided,
      );
      expect(byId['deploy_functions']!.requiresBlaze, isTrue);
      expect(byId['deploy_functions']!.requiresConfirmation, isTrue);
      // cloud_functions falta no fixture: entra no pub add.
      expect(byId['add_dependencies']!.arguments, [
        'pub',
        'add',
        'cloud_functions',
      ]);
    });

    test('domínio customizado vira passo guiado com DNS', () async {
      final plan = await planFor(
        _freeOptions.copyWith(customDomain: 'app.brilhocar.com.br'),
      );
      final step = plan.firstWhere(
        (s) => s.id == 'hosting_custom_domain_console',
      );
      expect(step.kind, FirebaseStepKind.consoleGuided);
      expect(step.isExecutable, isFalse);
      expect(step.description(), contains('DNS'));
      expect(step.consoleUrl, contains('/hosting'));
    });

    test('comandos são listas de args, sem interpolação de shell', () async {
      final plan = await planFor(
        _freeOptions.copyWith(
          displayName: 'Brilho Car; echo hacked',
          services: {FirebaseService.storage, FirebaseService.messaging},
        ),
      );
      for (final step in plan.where((s) => s.executable != null)) {
        // Nenhum argumento carrega separador de shell como comando embutido:
        // o display name vai como UM argumento só.
        expect(step.arguments.where((a) => a.contains('&&')), isEmpty);
      }
      final create = plan.firstWhere((s) => s.id == 'create_project');
      expect(create.arguments.last, 'Brilho Car; echo hacked');
      expect(create.displayCommand, contains('"Brilho Car; echo hacked"'));
    });
  });

  group('execução e scaffold', () {
    test('scaffold cria só o que falta e nunca sobrescreve rules', () async {
      final dir = await _fixture(_brilhoCarLike());
      addTearDown(() => dir.delete(recursive: true));
      final diagnosis = await service.diagnose(dir.path);
      final options = _freeOptions.copyWith(
        services: {
          FirebaseService.firestore,
          FirebaseService.storage,
          FirebaseService.hosting,
        },
      );
      final plan = service.buildPlan(options: options, diagnosis: diagnosis);
      final step = plan.firstWhere((s) => s.id == 'scaffold_local_files');

      final result = await service.runStep(
        step: step,
        options: options,
        diagnosis: diagnosis,
      );
      expect(result.success, isTrue);
      // firebase.json já existia: preservado. .firebaserc/storage.rules criados.
      expect(File(p.join(dir.path, '.firebaserc')).existsSync(), isTrue);
      expect(File(p.join(dir.path, 'storage.rules')).existsSync(), isTrue);
      expect(
        File(p.join(dir.path, 'firestore.rules')).readAsStringSync(),
        'rules_version = \'2\';',
      );
      final firebaserc =
          File(p.join(dir.path, '.firebaserc')).readAsStringSync();
      expect(firebaserc, contains('brilhocar-saas'));

      // Segunda execução: idempotente, não recria nem quebra.
      final again = await service.runStep(
        step: step,
        options: options,
        diagnosis: diagnosis,
      );
      expect(again.success, isTrue);
      expect(again.output, contains('preserved'));
    });

    test('runner recebe executable+args e saída é sanitizada', () async {
      final dir = await _fixture(_brilhoCarLike());
      addTearDown(() => dir.delete(recursive: true));
      final diagnosis = await service.diagnose(dir.path);

      String? seenExe;
      List<String>? seenArgs;
      final fakeService = FirebaseProjectService(
        isWindows: false,
        runner: (exe, args, {workingDirectory}) async {
          seenExe = exe;
          seenArgs = args;
          return ProcessResult(
            1,
            0,
            'Logged in as robson.david@gmail.com '
                'key=AIzaSyRealKeyForTestOnly1234567890',
            '',
          );
        },
      );
      final plan = fakeService.buildPlan(
        options: _freeOptions,
        diagnosis: diagnosis,
      );
      final step = plan.firstWhere((s) => s.id == 'list_projects');
      final result = await fakeService.runStep(
        step: step,
        options: _freeOptions,
        diagnosis: diagnosis,
      );

      expect(seenExe, 'firebase');
      expect(seenArgs, ['projects:list']);
      expect(result.success, isTrue);
      expect(result.output, isNot(contains('robson.david@gmail.com')));
      expect(result.output, contains('ro***@gmail.com'));
      expect(result.output, isNot(contains('AIzaSy')));
    });

    test('passo guiado não executa processo', () async {
      final dir = await _fixture(_brilhoCarLike());
      addTearDown(() => dir.delete(recursive: true));
      final diagnosis = await service.diagnose(dir.path);
      final plan = service.buildPlan(
        options: _freeOptions,
        diagnosis: diagnosis,
      );
      final step = plan.firstWhere((s) => s.id == 'auth_providers_console');
      final result = await service.runStep(
        step: step,
        options: _freeOptions,
        diagnosis: diagnosis,
      );
      expect(result.success, isFalse);
      expect(result.output, contains('Console-guided'));
    });
  });

  group('ferramentas', () {
    test('detectTools usa args e mascara a conta logada', () async {
      final fakeService = FirebaseProjectService(
        isWindows: false,
        runner: (exe, args, {workingDirectory}) async {
          if (exe == 'firebase' && args.contains('login:list')) {
            return ProcessResult(
              1,
              0,
              'Logged in as robson.david@gmail.com',
              '',
            );
          }
          if (exe == 'flutterfire') {
            return ProcessResult(1, 1, '', 'not found');
          }
          return ProcessResult(1, 0, '$exe 1.2.3', '');
        },
      );
      final tools = await fakeService.detectTools();
      final byId = {for (final t in tools) t.id: t};
      expect(
        byId.keys,
        containsAll(['firebase', 'flutterfire', 'node', 'java', 'flutter']),
      );
      expect(byId['firebase']!.installed, isTrue);
      expect(byId['firebase']!.loggedInAccountMasked, 'ro***@gmail.com');
      expect(byId['flutterfire']!.installed, isFalse);
      expect(byId['flutterfire']!.installHint, contains('flutterfire_cli'));
    });

    test('executáveis do Windows usam os shims certos', () {
      final windows = FirebaseProjectService(isWindows: true);
      expect(windows.executableFor('firebase'), 'firebase.cmd');
      expect(windows.executableFor('flutterfire'), 'flutterfire.bat');
      expect(windows.executableFor('flutter'), 'flutter.bat');
      expect(windows.executableFor('node'), 'node.exe');
    });

    test('sanitizeOutput remove token e chave', () {
      final out = FirebaseProjectService.sanitizeOutput(
        'token: 1//0gSecretRefreshTokenValue apiKey=AIzaSy1234567890abcdef '
        'user a@b.com',
      );
      expect(out, isNot(contains('0gSecret')));
      expect(out, isNot(contains('AIzaSy')));
      expect(out, contains('a***@b.com'));
    });
  });

  testWidgets('aba Firebase renderiza diagnóstico e plano em inglês',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Fixture e diagnóstico usam I/O real: fora do fake-async do
    // testWidgets, senão o teste trava esperando o disco.
    late final Directory dir;
    await tester.runAsync(() async {
      dir = await _fixture(_brilhoCarLike());
    });
    addTearDown(() => dir.delete(recursive: true));
    final fakeService = FirebaseProjectService(
      isWindows: false,
      runner: (exe, args, {workingDirectory}) async =>
          ProcessResult(1, 0, '$exe 1.0.0', ''),
    );
    final project = RegisteredProject(
      id: 'brilhocar',
      name: 'BrilhoCar',
      orgId: 'com.brilhocar',
      path: dir.path,
      preset: PresetType.boutiqueService,
      navigationStyle: NavigationStyle.tabs,
      permissions: const {},
      lastModified: DateTime(2026, 12, 25),
      routeCount: 13,
    );

    await tester.pumpWidget(
      MaterialApp(
          home: Scaffold(
              body: FirebaseHub(project: project, service: fakeService))),
    );
    // O diagnóstico lê arquivos reais: deixa o I/O completar fora do
    // fake-async antes de renderizar o estado carregado.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump();

    expect(find.text('Firebase — guided provisioning'), findsOneWidget);
    expect(find.textContaining('still a placeholder'), findsOneWidget);
    expect(find.text('Project and services'), findsOneWidget);
    expect(find.text('Provisioning plan'), findsOneWidget);
    expect(find.text('Run selected'), findsOneWidget);
    // Sem mistura PT/EN no modo inglês.
    expect(find.textContaining('Provisionamento'), findsNothing);
    expect(find.textContaining('Executar'), findsNothing);
  });
}
