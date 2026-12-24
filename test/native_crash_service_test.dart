import 'dart:io';

import 'package:flrd/core/localization/app_strings.dart';
import 'package:flrd/features/studio/services/error_explainer_service.dart';
import 'package:flrd/features/studio/services/native_crash_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

// Stack real capturada do Habits Hero via FLRD Logcat (2026-12-24).
const heroCrashLog = [
  '[logcat] 12-24 18:00:25.628  5690  5690 E AndroidRuntime: FATAL EXCEPTION: main',
  '[logcat] 12-24 18:00:25.628  5690  5690 E AndroidRuntime: Process: com.habits.hero, PID: 5690',
  '[logcat] 12-24 18:00:25.628  5690  5690 E AndroidRuntime: java.lang.RuntimeException: Unable to get provider androidx.startup.InitializationProvider',
  '[logcat] 12-24 18:00:25.628  5690  5690 E AndroidRuntime: \tat android.app.ActivityThread.installProvider(ActivityThread.java:10234)',
  '[logcat] 12-24 18:00:25.628  5690  5690 E AndroidRuntime: Caused by: java.lang.RuntimeException: Failed to create an instance of androidx.work.impl.WorkDatabase',
  '[logcat] 12-24 18:00:25.628  5690  5690 E AndroidRuntime: \tat androidx.work.WorkManagerInitializer.b(r8-map-id-abc:27)',
];

void main() {
  setUp(() => AppStrings.current = AppLanguage.en);
  tearDown(() => AppStrings.current = AppLanguage.en);
  const matcher = NativeCrashMatcher();

  group('matcher de crashes nativos', () {
    test('reconhece o crash real do Hero (WorkManager/Room + R8)', () {
      final d = matcher.match(heroCrashLog);
      expect(d, isNotNull);
      expect(d!.signature.id, 'workmanager_workdatabase_r8');
      expect(d.keepRules, workManagerKeepRules);
      expect(d.hasAutoFix, isTrue);
      expect(d.evidence, contains('WorkDatabase'));
    });

    test('Room genérico gera keep rule da classe *_Impl capturada', () {
      final d = matcher.match([
        'E AndroidRuntime: Caused by: java.lang.RuntimeException: '
            'Failed to create an instance of com.example.AppDatabase',
        'E AndroidRuntime: Caused by: java.lang.RuntimeException: '
            'Failed to create an instance of com.example.AppDatabase_Impl',
      ]);
      expect(d!.signature.id, 'room_impl_r8');
      expect(d.keepRules, [
        '-keep class com.example.AppDatabase_Impl { <init>(); }',
      ]);
    });

    test('InitializationProvider sem causa conhecida explica sem corrigir', () {
      final d = matcher.match([
        'E AndroidRuntime: java.lang.RuntimeException: Unable to get '
            'provider androidx.startup.InitializationProvider',
      ]);
      expect(d!.signature.id, 'initialization_provider_unknown');
      expect(d.hasAutoFix, isFalse);
      expect(d.keepRules, isEmpty);
    });

    test('log comum não casa', () {
      expect(
        matcher.match(['Launching lib/main.dart', 'Syncing files...']),
        isNull,
      );
      expect(matcher.match(const []), isNull);
    });

    test('explicador prioriza crash nativo e expõe keep rules', () {
      final e = const ErrorExplainerService().explain(heroCrashLog);
      expect(e!.id, 'workmanager_workdatabase_r8');
      expect(e.hasAutoFix, isTrue);
      expect(e.keepRules, workManagerKeepRules);
      expect(e.titulo, contains('WorkManager'));
    });
  });

  group('merge de keep rules (idempotente)', () {
    test('cria conteúdo do zero', () {
      final merged = mergeKeepRules('', workManagerKeepRules);
      for (final rule in workManagerKeepRules) {
        expect(merged, contains(rule));
      }
    });

    test('aplicar de novo não duplica nem muda', () {
      final once = mergeKeepRules(
        '# existing\n-keep class Foo { *; }\n',
        workManagerKeepRules,
      );
      final twice = mergeKeepRules(once, workManagerKeepRules);
      expect(twice, once);
      expect(
        '-keep class androidx.work.impl.WorkDatabase_Impl'
            .allMatches(twice)
            .length,
        1,
      );
    });

    test('regra existente com espaços diferentes conta como presente', () {
      const existing =
          '-keep   class   androidx.work.impl.WorkDatabase_Impl   {   <init>();   }\n';
      expect(missingKeepRules(existing, workManagerKeepRules), [
        workManagerKeepRules[1],
      ]);
    });

    test('applyKeepRulesToProject cria arquivo e é idempotente', () async {
      final dir = await Directory.systemTemp.createTemp('flrd_crashfix_');
      addTearDown(() => dir.delete(recursive: true));
      final first = await applyKeepRulesToProject(
        projectPath: dir.path,
        rules: workManagerKeepRules,
      );
      expect(first.createdFile, isTrue);
      expect(first.addedRules, workManagerKeepRules);
      final file = File(
        p.join(dir.path, 'android', 'app', 'proguard-rules.pro'),
      );
      final contentAfterFirst = await file.readAsString();

      final second = await applyKeepRulesToProject(
        projectPath: dir.path,
        rules: workManagerKeepRules,
      );
      expect(second.changed, isFalse);
      expect(await file.readAsString(), contentAfterFirst);
    });
  });

  group('diagnóstico preventivo', () {
    const pubspecAds = '''
name: hero
dependencies:
  flutter:
    sdk: flutter
  google_mobile_ads: ^9.3.0
''';
    const gradleMinify = '''
android {
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
        }
    }
}
''';

    test('AdMob + minify sem keep rule = risco', () {
      final risk = evaluateNativeCrashRisk(
        pubspecContent: pubspecAds,
        gradleContent: gradleMinify,
        proguardContent: '',
      );
      expect(risk, isNotNull);
      expect(risk!.missingRules, workManagerKeepRules);
    });

    test('com keep rules presentes não há risco', () {
      final risk = evaluateNativeCrashRisk(
        pubspecContent: pubspecAds,
        gradleContent: gradleMinify,
        proguardContent: workManagerKeepRules.join('\n'),
      );
      expect(risk, isNull);
    });

    test('sem AdMob ou sem minify não há risco', () {
      expect(
        evaluateNativeCrashRisk(
          pubspecContent: 'name: app\ndependencies:\n  provider: ^6.0.0\n',
          gradleContent: gradleMinify,
          proguardContent: '',
        ),
        isNull,
      );
      expect(
        evaluateNativeCrashRisk(
          pubspecContent: pubspecAds,
          gradleContent: 'isMinifyEnabled = false',
          proguardContent: '',
        ),
        isNull,
      );
    });

    test('checkProject lê pubspec/gradle/proguard do disco', () async {
      final dir = await Directory.systemTemp.createTemp('flrd_risk_');
      addTearDown(() => dir.delete(recursive: true));
      await File(p.join(dir.path, 'pubspec.yaml')).writeAsString(pubspecAds);
      final appDir = Directory(p.join(dir.path, 'android', 'app'));
      await appDir.create(recursive: true);
      await File(p.join(appDir.path, 'build.gradle.kts'))
          .writeAsString(gradleMinify);

      final risk = await checkProjectNativeCrashRisk(dir.path);
      expect(risk, isNotNull);
      expect(risk!.missingRules, workManagerKeepRules);

      await applyKeepRulesToProject(
        projectPath: dir.path,
        rules: workManagerKeepRules,
      );
      expect(await checkProjectNativeCrashRisk(dir.path), isNull);
    });
  });
}
