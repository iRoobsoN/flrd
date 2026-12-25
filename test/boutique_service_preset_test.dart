import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

import 'package:flrd/features/ai/models/ai_execution_plan.dart';
import 'package:flrd/features/ai/services/gemini_ai_service.dart';
import 'package:flrd/features/ai/services/project_context_snapshot_service.dart';
import 'package:flrd/features/generator/injectors/android_manifest_injector.dart';
import 'package:flrd/features/generator/injectors/native_gradle_and_ios_injector.dart';
import 'package:flrd/features/generator/pipeline/project_generator.dart';
import 'package:flrd/features/marketplace/presentation/widgets/template_details_modal.dart';
import 'package:flrd/features/marketplace/providers/marketplace_provider.dart';
import 'package:flrd/features/projects/services/project_analyzer_service.dart';
import 'package:flrd/features/wizard/models/project_config.dart';
import 'package:flrd/features/wizard/presentation/controllers/wizard_controller.dart';
import 'package:flrd/features/wizard/presentation/tabs/preset_tab.dart';
import 'package:flrd/features/wizard/presentation/tabs/theme_tab.dart';

/// Creates a minimal host-SDK-like project shell so injectors (AndroidManifest,
/// MainActivity.kt, web/index.html, web/manifest.json, pubspec.yaml) can run cleanly.
Future<void> _seedHostScaffold(
  Directory root, {
  required String projectName,
  required String orgId,
  bool includeFirebaseDeps = true,
}) async {
  final pubspec = File(p.join(root.path, 'pubspec.yaml'));
  await pubspec.writeAsString('''
name: $projectName
description: Generated test project
version: 1.0.0+1

environment:
  sdk: ">=3.2.0 <4.0.0"

dependencies:
  flutter:
    sdk: flutter
  http: ^1.2.2
  shared_preferences: ^2.3.3
  google_fonts: ^6.2.1
  url_launcher: ^6.3.1
${includeFirebaseDeps ? '  firebase_core: ^3.0.0\n  cloud_firestore: ^5.0.0\n' : ''}
flutter:
  uses-material-design: true
''');

  final manifest = File(
    p.join(root.path, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'),
  );
  await manifest.parent.create(recursive: true);
  await manifest.writeAsString('''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="$projectName"
        android:name="\${applicationName}">
        <activity android:name=".MainActivity" android:exported="true" />
    </application>
</manifest>
''');

  final orgDirs = orgId.split('.');
  final mainActivity = File(
    p.joinAll([
      root.path,
      'android',
      'app',
      'src',
      'main',
      'kotlin',
      ...orgDirs,
      projectName,
      'MainActivity.kt',
    ]),
  );
  await mainActivity.parent.create(recursive: true);
  await mainActivity.writeAsString('''
package $orgId.$projectName

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
''');

  final webIndex = File(p.join(root.path, 'web', 'index.html'));
  await webIndex.parent.create(recursive: true);
  await webIndex.writeAsString('''
<!DOCTYPE html>
<html>
<head>
  <meta charset="UTF-8">
  <title>$projectName</title>
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
''');

  final webManifest = File(p.join(root.path, 'web', 'manifest.json'));
  await webManifest.writeAsString(
    jsonEncode({
      'name': projectName,
      'short_name': projectName,
      'background_color': '#0175C2',
      'theme_color': '#0175C2',
    }),
  );

  // Default counter test created by `flutter create` should be cleaned up automatically.
  final counterTest = File(p.join(root.path, 'test', 'widget_test.dart'));
  await counterTest.parent.create(recursive: true);
  await counterTest.writeAsString('''
void main() {
  // Counter increments smoke test
  const app = MyApp();
}
''');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NichePack & ProjectConfig contracts', () {
    test(
        'Ships 6 curated built-in packs with valid hex palettes and WCAG contrast >= 4.5',
        () {
      expect(NichePack.builtInPacks.length, 6);
      for (final pack in NichePack.builtInPacks) {
        expect(pack.seedCatalog.length, 6);
        expect(pack.seedCustomers.length, 4);
        final ratio = NichePalette.contrastRatio(
          pack.branding.palette.inkColor,
          pack.branding.palette.backgroundColor,
        );
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: '${pack.nicheId} must satisfy WCAG AA contrast',
        );
      }
      expect(NichePack.byId('barbearia').nicheId, 'barbearia_premium');
      expect(NichePack.byId('odonto').nicheId, 'odontologia');
      expect(NichePack.byId('pet').nicheId, 'petshop');
    });

    test(
        'plannedDependencies for boutiqueService omits go_router/supabase and keeps Firebase optional',
        () {
      const cfg = ProjectConfig(
        projectName: 'lumiere_studio',
        preset: PresetType.boutiqueService,
      );
      final names = cfg.resolvedPackagesToInstall;
      expect(names, isNot(contains('go_router')));
      expect(names, isNot(contains('supabase_flutter')));
      expect(
        names,
        containsAll([
          'http',
          'shared_preferences',
          'google_fonts',
          'url_launcher',
          'firebase_core',
          'cloud_firestore',
        ]),
      );
      expect(cfg.boutiqueUsesFirebase, isTrue);

      final offlineOnly = cfg.copyWith(
        excludedPackages: const {
          'firebase_core',
          'cloud_firestore',
          'google_fonts'
        },
      );
      expect(offlineOnly.shouldSynthesizeMinimalApp, isFalse);
      expect(offlineOnly.boutiqueUsesFirebase, isFalse);
    });
  });

  group('BoutiqueServicePreset synthesis & injectors', () {
    test(
        'Generates Estética & Barbearia projects with Firebase, Android Kotlin, Web bridge, and .flrd/manifest.json',
        () async {
      final esteticaDir = Directory.systemTemp.createTempSync('flrd_estetica_');
      final barbeariaDir =
          Directory.systemTemp.createTempSync('flrd_barbearia_');
      addTearDown(() {
        if (esteticaDir.existsSync()) esteticaDir.deleteSync(recursive: true);
        if (barbeariaDir.existsSync()) barbeariaDir.deleteSync(recursive: true);
      });

      // 1. Estética (Demo Single-Tenant mode)
      await _seedHostScaffold(
        esteticaDir,
        projectName: 'lumiere_estetica',
        orgId: 'com.lumiere',
      );
      final esteticaConfig = ProjectConfig(
        projectName: 'lumiere_estetica',
        orgId: 'com.lumiere',
        preset: PresetType.boutiqueService,
        navigationStyle: NavigationStyle.adaptiveRail,
        nichePack: NichePack.byId('estetica'),
        firebaseConfig: const FirebaseBlueprintConfig(
          enabled: true,
          projectId: 'lumiere-prod-sp',
          tenantId: 'elda_studio',
          authMode: FirebaseAuthMode.demoSingleTenant,
        ),
      );
      await ProjectGenerator.synthesizeProjectCode(
          esteticaDir.path, esteticaConfig);

      // Verify Firebase scaffolding
      final firebaseJson = jsonDecode(
        File(p.join(esteticaDir.path, 'firebase.json')).readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(firebaseJson['firestore']['location'], 'southamerica-east1');
      expect(firebaseJson['hosting']['public'], 'build/web');
      expect(
          firebaseJson['hosting']['rewrites'][0]['destination'], '/index.html');

      expect(
          File(p.join(esteticaDir.path, 'firestore.indexes.json')).existsSync(),
          isTrue);
      expect(File(p.join(esteticaDir.path, '.firebaserc')).readAsStringSync(),
          contains('lumiere-prod-sp'));

      final demoRules =
          File(p.join(esteticaDir.path, 'firestore.rules')).readAsStringSync();
      expect(demoRules, contains("'elda_studio'"));
      expect(demoRules, isNot(contains('{{TENANT_ID}}')));
      expect(demoRules, contains('geminiApiKey'));
      expect(demoRules, contains('allow list: if false;'));
      expect(demoRules, contains('match /{document=**}'));

      // Verify Android Manifest XML permissions + FCM default channel
      final androidManifest = File(
        p.join(esteticaDir.path, 'android', 'app', 'src', 'main',
            'AndroidManifest.xml'),
      ).readAsStringSync();
      for (final perm in [
        'android.permission.INTERNET',
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.VIBRATE',
        'android.permission.RECEIVE_BOOT_COMPLETED',
        'android.permission.WAKE_LOCK',
      ]) {
        expect(androidManifest, contains(perm));
      }
      expect(
        androidManifest,
        contains(
            'com.google.firebase.messaging.default_notification_channel_id'),
      );
      expect(androidManifest, contains('high_importance_bookings'));

      // Verify Android Kotlin MethodChannel voice player
      final mainActivity = File(
        p.join(
          esteticaDir.path,
          'android',
          'app',
          'src',
          'main',
          'kotlin',
          'com',
          'lumiere',
          'lumiere_estetica',
          'MainActivity.kt',
        ),
      ).readAsStringSync();
      expect(mainActivity, contains('package com.lumiere.lumiere_estetica'));
      expect(mainActivity, contains('"lumiere_estetica/voice"'));
      expect(mainActivity, contains('CONTENT_TYPE_SPEECH'));
      expect(mainActivity, contains('MediaPlayer'));

      // Verify Web JS bridges + manifest.json
      final webHtml = File(p.join(esteticaDir.path, 'web', 'index.html'))
          .readAsStringSync();
      for (final fn in [
        'window.lumiereEsteticaPlayChime',
        'window.lumiereEsteticaPlayVoice',
        'window.lumiereEsteticaStopVoice',
        'window.lumiereEsteticaNotifyPermissionStatus',
        'window.lumiereEsteticaRequestNotifyPermission',
        'window.lumiereEsteticaNotify',
      ]) {
        expect(webHtml, contains(fn));
      }
      expect(webHtml, contains('#FAF6F2'));
      expect(webHtml, contains('#734A3D'));

      final webManifest = jsonDecode(
        File(p.join(esteticaDir.path, 'web', 'manifest.json'))
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(webManifest['name'], 'Lumière Estética');
      expect(webManifest['background_color'], '#FAF6F2');

      // Verify voice assets registered in pubspec.yaml & default widget_test cleaned up
      final pubspecYaml =
          File(p.join(esteticaDir.path, 'pubspec.yaml')).readAsStringSync();
      expect(pubspecYaml, contains('assets/audio/voice/'));
      expect(
          File(p.join(
                  esteticaDir.path, 'assets', 'audio', 'voice', 'README.md'))
              .existsSync(),
          isTrue);
      expect(
          File(p.join(esteticaDir.path, 'test', 'widget_test.dart'))
              .existsSync(),
          isFalse);
      expect(
          File(p.join(esteticaDir.path, 'test', 'app_test.dart')).existsSync(),
          isTrue);

      // Verify NO leftover {{TOKEN}} placeholders, NO deprecated .withOpacity(, NO dart:html
      final libDir = Directory(p.join(esteticaDir.path, 'lib'));
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      expect(dartFiles.length, greaterThanOrEqualTo(30));
      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(
          RegExp(r'\{\{[A-Z0-9_]+\}\}').hasMatch(content),
          isFalse,
          reason: 'Unrendered placeholder found in ${file.path}',
        );
        expect(
          content.contains('.withOpacity('),
          isFalse,
          reason: 'Deprecated .withOpacity found in ${file.path}',
        );
        expect(
          content.contains("dart:html"),
          isFalse,
          reason: 'Deprecated dart:html found in ${file.path}',
        );
      }

      // 2. Barbearia (Production Multi-Tenant Auth mode)
      await _seedHostScaffold(
        barbeariaDir,
        projectName: 'navalha_ouro',
        orgId: 'com.navalha',
      );
      final barbeariaConfig = ProjectConfig(
        projectName: 'navalha_ouro',
        orgId: 'com.navalha',
        preset: PresetType.boutiqueService,
        navigationStyle: NavigationStyle.adaptiveRail,
        nichePack: NichePack.byId('barbearia_premium'),
        firebaseConfig: const FirebaseBlueprintConfig(
          enabled: true,
          tenantId: 'navalha_sp',
          authMode: FirebaseAuthMode.productionMultiTenant,
        ),
      );
      await ProjectGenerator.synthesizeProjectCode(
          barbeariaDir.path, barbeariaConfig);

      final barbeariaConfigDart = File(
        p.join(barbeariaDir.path, 'lib', 'config', 'niche_config.dart'),
      ).readAsStringSync();
      expect(barbeariaConfigDart, contains('Atelier Navalha & Ouro'));
      expect(barbeariaConfigDart, contains('barbearia_premium'));
      expect(barbeariaConfigDart, contains('Icons.content_cut_rounded'));

      final prodRules =
          File(p.join(barbeariaDir.path, 'firestore.rules')).readAsStringSync();
      expect(prodRules, contains('request.auth.token.tenantId == tenantId'));
      expect(prodRules, contains('public_slots'));
      expect(prodRules, contains('booking_requests'));
      expect(prodRules, contains('geminiApiKey'));

      // 3. ProjectAnalyzerService detection & Studio route discovery
      final analyzed =
          await ProjectAnalyzerService.analyzeProject(esteticaDir.path);
      expect(analyzed.project.preset, PresetType.boutiqueService);
      expect(analyzed.project.navigationStyle, NavigationStyle.adaptiveRail);
      final titles = analyzed.routeNodes.map((n) => n.title).toSet();
      expect(titles.length, greaterThanOrEqualTo(7)); // root + 6 screens
      expect(
        analyzed.routeNodes.map((n) => n.filePath),
        containsAll([
          'lib/screens/dashboard_screen.dart',
          'lib/screens/agenda_screen.dart',
          'lib/screens/customers_screen.dart',
          'lib/screens/services_finance_screen.dart',
          'lib/screens/ai_studio_screen.dart',
          'lib/screens/public_booking_screen.dart',
        ]),
      );

      // 4. ProjectContextSnapshot reads manifest aiPromptRules & sets flags accurately
      final snapshot = await ProjectContextSnapshotService.capture(
        projectPath: esteticaDir.path,
      );
      expect(snapshot.hasAppColors, isTrue);
      expect(snapshot.hasGoRouter, isFalse);
      expect(snapshot.aiPromptRules.length, 7);
      expect(snapshot.toPromptSummary(), contains('showAdaptiveLuxuryModal()'));
    });

    test(
        'Supports 100% offline-only & no-google-fonts mode without forbidden imports',
        () async {
      final dir = Directory.systemTemp.createTempSync('flrd_boutique_offline_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      await _seedHostScaffold(
        dir,
        projectName: 'studio_local',
        orgId: 'com.local',
        includeFirebaseDeps: false,
      );

      const cfg = ProjectConfig(
        projectName: 'studio_local',
        orgId: 'com.local',
        preset: PresetType.boutiqueService,
        firebaseConfig: FirebaseBlueprintConfig(enabled: false),
        excludedPackages: {'google_fonts'},
        includeOfflineVoicePack: false,
      );

      await ProjectGenerator.synthesizeProjectCode(dir.path, cfg);

      final mainDart =
          File(p.join(dir.path, 'lib', 'main.dart')).readAsStringSync();
      final syncDart = File(
        p.join(dir.path, 'lib', 'services', 'firestore_sync_service.dart'),
      ).readAsStringSync();
      final themeDart = File(
        p.join(dir.path, 'lib', 'theme', 'app_theme.dart'),
      ).readAsStringSync();

      expect(mainDart, isNot(contains('firebase_core')));
      expect(syncDart, isNot(contains('cloud_firestore')));
      expect(themeDart, isNot(contains('google_fonts')));
      expect(
          File(p.join(dir.path, 'lib', 'firebase_options.dart')).existsSync(),
          isFalse);
    });

    test(
        'ProjectAnalyzerService detects boutiqueService from pubspec dependencies even without manifest',
        () async {
      final dir = Directory.systemTemp.createTempSync('flrd_boutique_detect_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      await File(p.join(dir.path, 'pubspec.yaml')).writeAsString('''
name: clinic_app
dependencies:
  flutter:
    sdk: flutter
  cloud_firestore: ^5.0.0
  shared_preferences: ^2.3.3
''');

      final res = await ProjectAnalyzerService.analyzeProject(dir.path);
      expect(res.project.preset, PresetType.boutiqueService);
    });
  });

  group('GeminiAiService.generateNichePack', () {
    test('Falls back deterministically offline when API key is missing',
        () async {
      final outcome = await GeminiAiService.generateNichePack(
        nicheDescription: 'Estúdio de Tatuagem em SP',
        apiKey: null,
      );
      expect(outcome.source, AiResultSource.offlineFallback);
      expect(outcome.data, isNotNull);
      expect(outcome.data!.nicheLabel, 'Estúdio de Tatuagem em SP');
      expect(outcome.data!.branding.brandIcon, 'brush_rounded');
      expect(outcome.data!.seedCatalog.length, 6);
      expect(outcome.data!.seedCustomers.length, 4);
    });

    test('Parses live Gemini JSON NichePack and normalizes palette safely',
        () async {
      final mockClient = MockClient((request) async {
        final fakeNicheJson = jsonEncode({
          'nicheId': 'tattoo_atelier',
          'nicheLabel': 'Estúdio de Tatuagem',
          'branding': {
            'defaultBusinessName': 'Ink & Bronze Atelier',
            'defaultOwnerName': 'Caio',
            'defaultAssistantName': 'Nina',
            'brandIcon': 'brush_rounded',
            'palette': {
              'background': '#F7F5F2',
              'surface': '#FFFFFF',
              'surfaceWarm': '#EFECE7',
              'border': '#E0DBD3',
              'primary': '#B45309',
              'primaryDark': '#78350F',
              'primarySoft': '#FEF3C7',
              'secondary': '#3F3F46',
              'secondarySoft': '#F4F4F5',
              'accent': '#D97706',
              'accentSoft': '#FEF3C7',
              'ink': '#18181B',
              'muted': '#52525B',
              'alert': '#B84A4A',
              'alertSoft': '#FBECEC',
            },
          },
          'seedCatalog': [
            {
              'id': 'srv_fineline',
              'name': 'Tattoo Fineline Minimalista',
              'price': 350,
              'durationMinutes': 90,
              'returnCycleDays': 45,
              'description': 'Traço delicado com agulha estéril.',
              'restrictions': 'Informar alergia a pigmentos ou látex.',
            },
          ],
          'seedCustomers': [
            {
              'id': 'cli_lara',
              'name': 'Lara Souza',
              'phone': '11988881111',
              'profileTag': 'Antebraço / Fineline',
              'criticalAlertText': 'Alergia a esparadrapo comum',
              'specialFlag': false,
              'recordNotes': 'Retoque gratuito em 45 dias.',
              'daysSinceLastVisit': 52,
              'lastServiceId': 'srv_fineline',
            },
          ],
        });
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '```json\n$fakeNicheJson\n```'},
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final outcome = await GeminiAiService.generateNichePack(
        nicheDescription: 'Estúdio de Tatuagem',
        apiKey: 'test-key-123',
        httpClient: mockClient,
      );

      expect(outcome.source, AiResultSource.liveAi);
      expect(outcome.data?.nicheId, 'tattoo_atelier');
      expect(
          outcome.data?.branding.defaultBusinessName, 'Ink & Bronze Atelier');
      expect(outcome.data?.seedCatalog.first.price, 350.0);
    });
  });

  group('Wizard UI & Marketplace integration', () {
    testWidgets(
        'PresetTab opens BoutiqueNicheConfigPanel, switches niches, and generates offline niche without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: PresetTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boutiqueCard =
          find.byKey(const ValueKey('preset_card_boutique_service'));
      await tester.ensureVisible(boutiqueCard);
      await tester.tap(boutiqueCard);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('boutique_niche_config_panel')),
          findsOneWidget);
      expect(container.read(wizardProvider).config.preset,
          PresetType.boutiqueService);
      expect(container.read(wizardProvider).config.navigationStyle,
          NavigationStyle.adaptiveRail);

      final barbeariaChip =
          find.byKey(const ValueKey('niche_chip_barbearia_premium'));
      await tester.ensureVisible(barbeariaChip);
      await tester.tap(barbeariaChip);
      await tester.pumpAndSettle();
      expect(
        container.read(wizardProvider).config.effectiveNichePack.nicheId,
        'barbearia_premium',
      );

      final promptField =
          find.byKey(const ValueKey('custom_niche_prompt_input'));
      await tester.ensureVisible(promptField);
      await tester.enterText(promptField, 'Estética Automotiva');
      await tester
          .tap(find.byKey(const ValueKey('generate_custom_niche_button')));
      await tester.pumpAndSettle();

      expect(
        container.read(wizardProvider).config.effectiveNichePack.nicheLabel,
        'Estética Automotiva',
      );
      expect(tester.takeException(), isNull);
    });

    test(
        'Marketplace registers official Boutique Service OS template with NichePack',
        () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final templates = container.read(marketplaceProvider).templates;
      final boutique =
          templates.firstWhere((t) => t.id == 'boutique-service-os');
      expect(boutique.preset, PresetType.boutiqueService);
      expect(boutique.navigationStyle, NavigationStyle.adaptiveRail);
      expect(boutique.isLocked, isTrue);
      expect(boutique.isFree, isFalse);
      expect(boutique.initialNichePack, isNotNull);
      expect(boutique.manifest.screenNames.length, 6);
    });

    testWidgets(
        'TemplateDetailsModal never leaks prior minimalScaffold or excludedPackages',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(wizardProvider.notifier).updateConfig(
            (c) => c.copyWith(
              outputPath: 'C:/MyApps',
              minimalScaffold: true,
              excludedPackages: const {'google_fonts', 'http'},
            ),
          );
      // Official templates ship locked; use an unlocked copy to keep
      // covering the install flow that unlocks with direct sales.
      final boutique = container
          .read(marketplaceProvider)
          .templates
          .firstWhere((t) => t.id == 'boutique-service-os')
          .copyWith(isLocked: false);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        TemplateDetailsModal.show(context, boutique),
                    child: const Text('OpenModal'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OpenModal'));
      await tester.pumpAndSettle();

      final installBtn = find.textContaining('Use this starting point');
      expect(installBtn, findsOneWidget);
      await tester.tap(installBtn);
      await tester.pumpAndSettle();

      // Let toast settle
      await tester.pump(const Duration(seconds: 5));

      final nextCfg = container.read(wizardProvider).config;
      expect(nextCfg.minimalScaffold, isFalse);
      expect(nextCfg.excludedPackages, isEmpty);
      expect(nextCfg.outputPath, 'C:/MyApps');
      expect(nextCfg.preset, PresetType.boutiqueService);
    });

    testWidgets(
        'ThemeTab computes real WCAG contrast badge and toggles dark mode',
        (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      // Low-contrast bright amber against white text (~2.15:1)
      container.read(wizardProvider.notifier).updateConfig(
            (c) => c.copyWith(
              seedColor: const Color(0xFFF59E0B),
              enableDarkTheme: false,
            ),
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: ThemeTab())),
        ),
      );
      await tester.pumpAndSettle();

      final badgeFinder = find.byKey(const ValueKey('theme_wcag_badge'));
      expect(badgeFinder, findsOneWidget);
      expect(find.textContaining('WCAG AAA COMPLIANT'), findsNothing);

      final darkSwitch = find.byKey(const ValueKey('theme_enable_dark_switch'));
      await tester.ensureVisible(darkSwitch);
      await tester.tap(darkSwitch);
      await tester.pumpAndSettle();
      expect(container.read(wizardProvider).config.enableDarkTheme, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 1-4 SaaS, Minimal Shell & Native Injectors', () {
    test(
        'Multi-Tenant SaaS honors custom seedColor, NavigationStyle, SeedMode, Dark Theme, Cloud Functions & bootstrap scripts',
        () async {
      final dir = Directory.systemTemp.createTempSync('flrd_mt_saas_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      await _seedHostScaffold(
        dir,
        projectName: 'wash_pro_saas',
        orgId: 'com.washpro',
      );

      final cfg = ProjectConfig(
        projectName: 'wash_pro_saas',
        orgId: 'com.washpro',
        preset: PresetType.boutiqueService,
        navigationStyle: NavigationStyle.drawer,
        seedColor: const Color(0xFF0EA5E9),
        useCustomSeedForBoutique: true,
        enableDarkTheme: true,
        seedMode: SeedMode.catalogOnly,
        targetPlatforms: const {'android', 'web'},
        nichePack: NichePack.byId('estetica'),
        firebaseConfig: const FirebaseBlueprintConfig(
          enabled: true,
          projectId: 'washpro-cloud',
          tenantId: 'wash_pro_hq',
          authMode: FirebaseAuthMode.productionMultiTenant,
          includeCloudFunctions: true,
          includeSuperAdmin: true,
          billingGateway: BillingGateway.both,
        ),
      );

      expect(cfg.resolvedPackagesToInstall, contains('firebase_auth'));
      expect(cfg.boutiqueUsesFirebaseAuth, isTrue);

      await ProjectGenerator.synthesizeProjectCode(dir.path, cfg);

      final nicheDart =
          File(p.join(dir.path, 'lib', 'config', 'niche_config.dart'))
              .readAsStringSync();
      expect(nicheDart, contains("navigationStyle = 'drawer'"));
      expect(nicheDart, contains('enableDarkTheme = true'));
      expect(nicheDart, contains("seedMode = 'catalog_only'"));
      expect(nicheDart, contains('isMultiTenantSaas = true'));
      expect(nicheDart, contains('includeSuperAdmin = true'));
      expect(nicheDart, contains("billingGateway = 'both'"));

      final themeDart = File(p.join(dir.path, 'lib', 'theme', 'app_theme.dart'))
          .readAsStringSync();
      expect(themeDart.toUpperCase(), contains('FF0EA5E9'));
      expect(themeDart, contains('buildDarkTheme'));

      final webHtml =
          File(p.join(dir.path, 'web', 'index.html')).readAsStringSync();
      expect(webHtml, isNot(contains('#734A3D')));

      // All 6 SaaS screens + TenantSessionStore + live TenantAuthService
      for (final rel in const [
        'lib/state/tenant_session_store.dart',
        'lib/services/tenant_auth_service.dart',
        'lib/screens/saas/auth_screen.dart',
        'lib/screens/saas/tenant_onboarding_screen.dart',
        'lib/screens/saas/workspace_switcher_sheet.dart',
        'lib/screens/saas/team_members_screen.dart',
        'lib/screens/saas/billing_paywall_screen.dart',
        'lib/screens/saas/super_admin_screen.dart',
      ]) {
        expect(
          File(p.join(dir.path, rel)).existsSync(),
          isTrue,
          reason: 'Missing expected SaaS file $rel',
        );
      }

      final authServiceDart = File(
        p.join(dir.path, 'lib', 'services', 'tenant_auth_service.dart'),
      ).readAsStringSync();
      expect(authServiceDart,
          contains("package:firebase_auth/firebase_auth.dart"));

      // Cloud Functions v2 starter & bootstrap scripts
      final firebaseJson = jsonDecode(
        File(p.join(dir.path, 'firebase.json')).readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(firebaseJson['functions'], isA<List>());
      expect(File(p.join(dir.path, 'functions', 'package.json')).existsSync(),
          isTrue);
      expect(File(p.join(dir.path, 'functions', 'tsconfig.json')).existsSync(),
          isTrue);
      expect(File(p.join(dir.path, 'functions', '.env.example')).existsSync(),
          isTrue);

      final fnIndex = File(p.join(dir.path, 'functions', 'src', 'index.ts'))
          .readAsStringSync();
      for (final symbol in const [
        'export const createTenant',
        'export const inviteMember',
        'export const switchActiveTenant',
        'export const onBookingWritten',
        'export const onBookingRequestCreated',
        'export const aiGateway',
        'export const billingWebhook',
        'parseAsaasEvent',
        'parseStripeEvent',
        'high_importance_bookings',
        "defineSecret('GEMINI_API_KEY')",
      ]) {
        expect(fnIndex, contains(symbol));
      }

      final ps1 = File(p.join(dir.path, 'scripts', 'bootstrap_saas.ps1'))
          .readAsStringSync();
      final sh = File(p.join(dir.path, 'scripts', 'bootstrap_saas.sh'))
          .readAsStringSync();
      expect(ps1, contains('washpro-cloud'));
      expect(ps1, contains('android,web'));
      expect(sh, contains('firestore:rules --dry-run'));

      // Hardened Multi-Tenant Firestore rules checks
      final rules =
          File(p.join(dir.path, 'firestore.rules')).readAsStringSync();
      expect(rules, contains('match /users/{uid}'));
      expect(rules, contains('match /slugs/{tenantSlug}'));
      expect(rules, contains('match /members/{memberUid}'));
      expect(rules, contains('acceptedPrivacyAt'));

      // Manifest records real navigationStyle & SaaS metadata
      final manifest = jsonDecode(
        File(p.join(dir.path, '.flrd', 'manifest.json')).readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(manifest['navigationStyle'], 'drawer');
      expect(manifest['tenancyModel'], 'multi_tenant_saas');
      expect(manifest['seedMode'], 'catalog_only');
      expect(manifest['screenNames'], contains('AuthScreen'));
      expect(manifest['screenNames'], contains('SuperAdminScreen'));
    });

    test(
        'Minimal scaffold honors NavigationStyle, drops unused domain packages, and keeps PermissionService',
        () async {
      final dir = Directory.systemTemp.createTempSync('flrd_min_shell_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      const cfg = ProjectConfig(
        projectName: 'lean_drawer_app',
        orgId: 'com.lean',
        preset: PresetType.boutiqueService,
        navigationStyle: NavigationStyle.drawer,
        seedColor: Color(0xFF10B981),
        enableDarkTheme: true,
        minimalScaffold: true,
        permissions: {DevicePermission.camera},
        extraPackages: ['intl'],
      );

      final genPkgs = cfg.resolvedPackagesForGenerator;
      expect(
          genPkgs, containsAll(['google_fonts', 'permission_handler', 'intl']));
      expect(genPkgs, isNot(contains('cloud_firestore')));
      expect(genPkgs, isNot(contains('firebase_auth')));

      await ProjectGenerator.synthesizeProjectCode(dir.path, cfg);

      final mainDart =
          File(p.join(dir.path, 'lib', 'main.dart')).readAsStringSync();
      final themeDart = File(
        p.join(dir.path, 'lib', 'core', 'theme', 'app_theme.dart'),
      ).readAsStringSync();
      expect(mainDart, contains('Drawer('));
      expect(themeDart.toUpperCase(), contains('FF10B981'));
      expect(mainDart, contains('ThemeMode.dark'));
      expect(
        File(p.join(
                dir.path, 'lib', 'core', 'services', 'permission_service.dart'))
            .existsSync(),
        isTrue,
      );
    });

    test('AndroidManifestInjector inserts uses-permission BEFORE <application>',
        () async {
      final dir = Directory.systemTemp.createTempSync('flrd_manifest_order_');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final manifestFile = File(
        p.join(
            dir.path, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'),
      );
      await manifestFile.parent.create(recursive: true);
      await manifestFile.writeAsString('''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="demo">
        <activity android:name=".MainActivity" />
    </application>
</manifest>
''');

      await AndroidManifestInjector.injectPermissions(
        projectRoot: dir.path,
        permissions: const {
          DevicePermission.camera,
          DevicePermission.notifications
        },
      );

      final updated = manifestFile.readAsStringSync();
      final appIndex = updated.indexOf('<application');
      final cameraIndex = updated.indexOf('android.permission.CAMERA');
      final notifIndex =
          updated.indexOf('android.permission.POST_NOTIFICATIONS');
      expect(cameraIndex, greaterThan(-1));
      expect(notifIndex, greaterThan(-1));
      expect(cameraIndex, lessThan(appIndex));
      expect(notifIndex, lessThan(appIndex));
    });

    test(
        'NativeGradleAndIosInjector patches build.gradle.kts, Groovy build.gradle, Podfile, and pbxproj with plugin compileSdk',
        () async {
      final dir = Directory.systemTemp.createTempSync('flrd_native_inj_');
      final fakePluginDir = Directory(p.join(dir.path, 'fake_plugin'))
        ..createSync(recursive: true);
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      // Fake resolved Android plugin requiring compileSdk = 37
      final pluginGradle =
          File(p.join(fakePluginDir.path, 'android', 'build.gradle'));
      await pluginGradle.parent.create(recursive: true);
      await pluginGradle.writeAsString('android {\n  compileSdk = 37\n}\n');

      await File(p.join(dir.path, '.flutter-plugins-dependencies'))
          .writeAsString(
        jsonEncode({
          'plugins': {
            'android': [
              {
                'name': 'permission_handler_android',
                'path': fakePluginDir.path
              },
            ],
          },
        }),
      );

      final gradleKts =
          File(p.join(dir.path, 'android', 'app', 'build.gradle.kts'));
      await gradleKts.parent.create(recursive: true);
      await gradleKts.writeAsString('''
android {
    namespace = "com.example.demo"
    compileSdk = flutter.compileSdkVersion

    defaultConfig {
        applicationId = "com.example.demo"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
    }
}
''');

      final podfile = File(p.join(dir.path, 'ios', 'Podfile'));
      await podfile.parent.create(recursive: true);
      await podfile.writeAsString("# platform :ios, '12.0'\n");

      final pbxproj = File(
        p.join(dir.path, 'ios', 'Runner.xcodeproj', 'project.pbxproj'),
      );
      await pbxproj.parent.create(recursive: true);
      await pbxproj.writeAsString(
        'buildSettings = {\n  IPHONEOS_DEPLOYMENT_TARGET = 12.0;\n};\n',
      );

      const cfg = ProjectConfig(
        projectName: 'demo_app',
        androidMinSdk: 26,
        enableMultiDex: true,
        iosTarget: '15.0',
      );

      final result = await NativeGradleAndIosInjector.inject(
        projectRoot: dir.path,
        config: cfg,
      );
      expect(result.androidGradleUpdated, isTrue);
      expect(result.appliedCompileSdk, 37);
      expect(result.iosUpdated, isTrue);

      final updatedKts = gradleKts.readAsStringSync();
      expect(updatedKts, contains('compileSdk = 37'));
      expect(updatedKts, contains('minSdk = 26'));
      expect(updatedKts, contains('multiDexEnabled = true'));

      expect(podfile.readAsStringSync(), contains("platform :ios, '15.0'"));
      expect(
        pbxproj.readAsStringSync(),
        contains('IPHONEOS_DEPLOYMENT_TARGET = 15.0;'),
      );

      // Verify legacy Groovy build.gradle support too
      await gradleKts.delete();
      final gradleGroovy =
          File(p.join(dir.path, 'android', 'app', 'build.gradle'));
      await gradleGroovy.writeAsString('''
android {
    compileSdk flutter.compileSdkVersion
    defaultConfig {
        minSdkVersion flutter.minSdkVersion
        targetSdkVersion flutter.targetSdkVersion
    }
}
''');
      final groovyResult = await NativeGradleAndIosInjector.inject(
        projectRoot: dir.path,
        config: cfg,
      );
      expect(groovyResult.androidGradleUpdated, isTrue);
      final updatedGroovy = gradleGroovy.readAsStringSync();
      expect(updatedGroovy, contains('compileSdk 37'));
      expect(updatedGroovy, contains('minSdkVersion 26'));
      expect(updatedGroovy, contains('multiDexEnabled true'));
    });
  });
}
