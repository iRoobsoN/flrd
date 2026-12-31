import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flrd/core/localization/app_strings.dart';
import 'package:flrd/core/localization/doctor_strings.dart';
import 'package:flrd/core/localization/language_provider.dart';
import 'package:flrd/core/services/flutter_doctor_service.dart';
import 'package:flrd/core/services/flutter_sdk_service.dart';
import 'package:flrd/core/widgets/flutter_doctor_dialog.dart';
import 'package:flrd/features/ai/services/gemini_ai_service.dart';
import 'package:flrd/features/auth/domain/user_account.dart';
import 'package:flrd/features/community/domain/community_profile.dart';
import 'package:flrd/features/marketplace/models/template_submission.dart';
import 'package:flrd/features/studio/domain/screen_material.dart';
import 'package:flrd/features/studio/models/connected_device.dart';
import 'package:flrd/features/studio/models/flutter_run_mode.dart';
import 'package:flrd/features/studio/models/route_node.dart';
import 'package:flrd/features/studio/services/android_device_runner_service.dart';
import 'package:flrd/features/studio/services/diagnostic_code_fix_service.dart';
import 'package:flrd/features/studio/services/error_explainer_service.dart';
import 'package:flrd/features/studio/services/live_log_capture_service.dart';
import 'package:flrd/features/studio/services/native_crash_service.dart';
import 'package:flrd/features/studio/services/pub_dev_and_dependencies_service.dart';
import 'package:flrd/features/wizard/models/niche_pack_catalog.dart';
import 'package:flrd/features/wizard/models/project_config.dart';
import 'package:flrd/features/wizard/presentation/controllers/wizard_controller.dart';

bool _isStringStart(String src, int i) {
  final c = src[i];
  if (c == "'" || c == '"') return true;
  if (c == 'r' &&
      i + 1 < src.length &&
      (src[i + 1] == "'" || src[i + 1] == '"')) {
    return true;
  }
  return false;
}

int _skipStringLiteral(String src, int start) {
  var i = start;
  var raw = false;
  if (src[i] == 'r' &&
      i + 1 < src.length &&
      (src[i + 1] == "'" || src[i + 1] == '"')) {
    raw = true;
    i += 1;
  }
  final String delim;
  if (src.startsWith("'''", i) || src.startsWith('"""', i)) {
    delim = src.substring(i, i + 3);
  } else {
    delim = src[i];
  }
  i += delim.length;

  while (i < src.length) {
    final c = src[i];
    if (!raw && c == r'\' && i + 1 < src.length) {
      i += 2;
      continue;
    }
    if (!raw && c == r'$' && i + 1 < src.length && src[i + 1] == '{') {
      i += 2;
      var braceDepth = 1;
      while (i < src.length && braceDepth > 0) {
        if (_isStringStart(src, i)) {
          i = _skipStringLiteral(src, i);
          continue;
        }
        if (src[i] == '{') {
          braceDepth += 1;
        } else if (src[i] == '}') {
          braceDepth -= 1;
        }
        i += 1;
      }
      continue;
    }
    if (src.startsWith(delim, i)) {
      return i + delim.length;
    }
    i += 1;
  }
  return i;
}

/// Strips `//` line comments and `/* ... */` block comments from Dart source
/// while preserving string literals and newline counts for accurate line numbers.
String _stripDartComments(String src) {
  final out = StringBuffer();
  var i = 0;
  final n = src.length;

  while (i < n) {
    final c = src[i];
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i += 1;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(src[i] == '*' && src[i + 1] == '/')) {
        if (src[i] == '\n') out.write('\n');
        i += 1;
      }
      i += 2;
      continue;
    }
    if (_isStringStart(src, i)) {
      final end = _skipStringLiteral(src, i);
      out.write(src.substring(i, end));
      i = end;
      continue;
    }
    out.write(c);
    i += 1;
  }
  return out.toString();
}

class _TrCall {
  final String file;
  final int line;
  final List<String> args;

  const _TrCall({required this.file, required this.line, required this.args});
}

List<_TrCall> _extractTrCalls(String relativePath, String code) {
  final pattern = RegExp(r'(?<![A-Za-z0-9_.\$])tr\s*\(');
  final calls = <_TrCall>[];

  for (final m in pattern.allMatches(code)) {
    final prefixStart = (m.start - 15).clamp(0, m.start);
    final prefix = code.substring(prefixStart, m.start);
    if (RegExp(r'\bString\s+$').hasMatch(prefix)) {
      continue; // Skip `String tr(` declaration.
    }

    final line = '\n'.allMatches(code.substring(0, m.start)).length + 1;
    var i = m.end;
    var depth = 1;
    var argStart = i;
    final args = <String>[];

    while (i < code.length && depth > 0) {
      if (_isStringStart(code, i)) {
        i = _skipStringLiteral(code, i);
        continue;
      }
      final c = code[i];
      if (c == '(' || c == '[' || c == '{') {
        depth += 1;
      } else if (c == ')' || c == ']' || c == '}') {
        depth -= 1;
        if (depth == 0) {
          final part = code.substring(argStart, i).trim();
          if (part.isNotEmpty) args.add(part);
          break;
        }
      } else if (c == ',' && depth == 1) {
        args.add(code.substring(argStart, i).trim());
        argStart = i + 1;
      }
      i += 1;
    }

    calls.add(_TrCall(file: relativePath, line: line, args: args));
  }

  return calls;
}

class _PreloadedDoctorService extends FlutterDoctorService {
  _PreloadedDoctorService(DoctorReport initialReport) : super(autoScan: false) {
    state = initialReport;
  }

  int runCount = 0;

  @override
  Future<DoctorReport> runDoctor() async {
    runCount += 1;
    return state;
  }
}

void main() {
  final ptOrEsAccentRegex = RegExp(r'[áàâãéêíóôõúçÁÀÂÃÉÊÍÓÔÕÚÇñÑ¡¿]');
  final ptWordsInEnRegex = RegExp(
    r'(?:ção|ções|não|você|está|será|disponível|nenhum|nenhuma|'
    r'relatório|diagnóstico|correção|correções|aparelho|usuário|'
    r'saída|execução|botão|botões|padrão|permissão|permissões|'
    r'solução|conexão|sessão|opção|opções|atualização|configuração)',
    caseSensitive: false,
  );
  final ptOnlyInEsRegex = RegExp(
    r'(?:ção|ções|não|você|disponível|nenhum|nenhuma|relatório|'
    r'correção|correções|aparelho|usuário|saída|execução|botão|botões|'
    r'padrão|permissão|permissões|solução|conexão|sessão|opção|opções|'
    r'atenção|informação|configuração|atualização|compilação|criação|'
    r'geração|explicação|verificação|instalação|alteração)',
    caseSensitive: false,
  );

  tearDown(() {
    AppStrings.current = AppLanguage.en;
  });

  group('1. Static Source Localization Guard (lib/ and bin/)', () {
    test(
        'every tr() call in lib/ and bin/ provides PT, EN, and ES with zero cross-language leaks',
        () {
      final rootDir = Directory.current;
      final dartFiles = <File>[
        for (final sub in const ['lib', 'bin'])
          if (Directory(p.join(rootDir.path, sub)).existsSync())
            ...Directory(p.join(rootDir.path, sub))
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => f.path.endsWith('.dart')),
      ];

      expect(dartFiles, isNotEmpty);

      final missingSpanish = <String>[];
      final enLeaks = <String>[];
      final esLeaks = <String>[];
      var totalCalls = 0;

      for (final file in dartFiles) {
        final rel =
            p.relative(file.path, from: rootDir.path).replaceAll(r'\', '/');
        final code = _stripDartComments(file.readAsStringSync());
        final calls = _extractTrCalls(rel, code);
        for (final call in calls) {
          totalCalls += 1;
          if (call.args.length < 3) {
            missingSpanish
                .add('${call.file}:${call.line} (${call.args.length} args)');
            continue;
          }
          final enArg = call.args[1];
          final esArg = call.args[2];
          if (ptOrEsAccentRegex.hasMatch(enArg) ||
              ptWordsInEnRegex.hasMatch(enArg)) {
            enLeaks.add(
                '${call.file}:${call.line}: ${enArg.replaceAll('\n', ' ')}');
          }
          if (ptOnlyInEsRegex.hasMatch(esArg)) {
            esLeaks.add(
                '${call.file}:${call.line}: ${esArg.replaceAll('\n', ' ')}');
          }
        }
      }

      expect(totalCalls, greaterThan(1500));
      expect(
        missingSpanish,
        isEmpty,
        reason:
            'Found tr() calls omitting explicit Spanish (es): ${missingSpanish.take(10).join(', ')}',
      );
      expect(
        enLeaks,
        isEmpty,
        reason:
            'Found Portuguese/accented leaks in EN tr() argument: ${enLeaks.take(10).join('\n')}',
      );
      expect(
        esLeaks,
        isEmpty,
        reason:
            'Found Portuguese-only words in ES tr() argument: ${esLeaks.take(10).join('\n')}',
      );
    });
  });

  group('2. FLRD Doctor Multi-Language Purity & Live Re-Localization', () {
    test(
        'DoctorReport missingSdk, webSandbox, extended PC probes (including sdkPath == null), and markdown checklist never mix languages or leak null',
        () async {
      final probeItems = await DoctorAnalyzer.runExtendedPcProbes(
        runner: (exe, args, {bool runInShell = true}) async =>
            ProcessResult(1, 1, '', 'not found'),
        env: const <String, String>{},
      );
      expect(probeItems.length, 4);

      final enrichedAndroid = DoctorAnalyzer.enrichDoctorItem(
        const DoctorItem(
          id: 'android_toolchain',
          title: 'Android toolchain - develop for Android devices',
          status: DoctorItemStatus.warning,
          details: 'Some Android licenses not accepted.',
        ),
      );

      final combinedReport = DoctorReport(
        isScanning: false,
        healthyCount: 0,
        totalCount: probeItems.length + 1,
        items: [enrichedAndroid, ...probeItems],
        rawOutput: '[!] Android toolchain',
      );

      // Verify English has zero Portuguese leaks and zero "null" leaks.
      AppStrings.current = AppLanguage.en;
      final enMarkdown =
          combinedReport.toChecklistMarkdown(language: AppLanguage.en);
      expect(enMarkdown, contains('PC Environment Checklist'));
      expect(enMarkdown, isNot(contains('em null')));
      expect(enMarkdown, isNot(contains('null')));
      expect(ptOrEsAccentRegex.hasMatch(enMarkdown), isFalse,
          reason: enMarkdown);
      for (final item in combinedReport.items) {
        final title = item.titleFor(AppLanguage.en);
        final details = item.detailsFor(AppLanguage.en);
        final guidance = item.solutionGuidanceFor(AppLanguage.en) ?? '';
        expect(ptOrEsAccentRegex.hasMatch(title), isFalse, reason: title);
        expect(ptOrEsAccentRegex.hasMatch(details), isFalse, reason: details);
        expect(ptOrEsAccentRegex.hasMatch(guidance), isFalse, reason: guidance);
        expect(details, isNot(contains('em null')));
      }

      // Verify Spanish is pure Spanish (zero Portuguese-only words, zero "en null").
      final esMarkdown =
          combinedReport.toChecklistMarkdown(language: AppLanguage.es);
      expect(esMarkdown, contains('Diagnóstico del PC'));
      expect(esMarkdown, isNot(contains('en null')));
      expect(ptOnlyInEsRegex.hasMatch(esMarkdown), isFalse, reason: esMarkdown);
      for (final item in combinedReport.items) {
        final guidance = item.solutionGuidanceFor(AppLanguage.es) ?? '';
        expect(ptOnlyInEsRegex.hasMatch(guidance), isFalse, reason: guidance);
      }

      // Verify Portuguese is clean Portuguese and fixes the old "em null" bug.
      final ptMarkdown =
          combinedReport.toChecklistMarkdown(language: AppLanguage.pt);
      expect(ptMarkdown, contains('Diagnóstico do PC'));
      expect(ptMarkdown, isNot(contains('em null')));

      // Verify missingSdk & webSandbox factories dynamically resolve all 3 languages.
      final missing = DoctorReport.missingSdk();
      final sandbox = DoctorReport.webSandbox();
      expect(missing.errorFor(AppLanguage.en), isNot(contains('não')));
      expect(missing.errorFor(AppLanguage.es), contains('Flutter'));
      expect(missing.errorFor(AppLanguage.pt), contains('não'));
      expect(sandbox.items.first.detailsFor(AppLanguage.en),
          isNot(contains('não')));
      expect(sandbox.items.first.detailsFor(AppLanguage.es),
          isNot(contains('não')));

      // Explicit guard on nativeToolchainPendingDetails with sdkPath: null.
      final nullSdk = DoctorStrings.nativeToolchainPendingDetails(
        ninjaVersion: null,
        ndkVersions: const [],
        sdkPath: null,
      );
      expect(nullSdk.resolve(AppLanguage.en), isNot(contains('null')));
      expect(nullSdk.resolve(AppLanguage.pt), isNot(contains('null')));
      expect(nullSdk.resolve(AppLanguage.es), isNot(contains('null')));
    });

    testWidgets(
        'FlutterDoctorDialog re-localizes cached report live across EN -> PT -> ES without rescanning',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AppStrings.current = AppLanguage.en;
      final cachedReport = DoctorReport.missingSdk();
      final fakeDoctor = _PreloadedDoctorService(cachedReport);

      final container = ProviderContainer(
        overrides: [
          flutterDoctorProvider.overrideWith((_) => fakeDoctor),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: FlutterDoctorDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeDoctor.runCount, 0);
      expect(find.text('FLRD Doctor - System Diagnostics'), findsOneWidget);
      expect(find.textContaining('Recommended Solution'), findsWidgets);
      expect(find.text('FLRD Doctor - Diagnóstico do Sistema'), findsNothing);

      // Switch to Portuguese without rescanning.
      container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.pt);
      await tester.pumpAndSettle();

      expect(fakeDoctor.runCount, 0);
      expect(find.text('FLRD Doctor - Diagnóstico do Sistema'), findsOneWidget);
      expect(find.textContaining('Solução Recomendada'), findsWidgets);
      expect(find.text('FLRD Doctor - System Diagnostics'), findsNothing);

      // Switch to Spanish without rescanning.
      container.read(appLanguageProvider.notifier).setLanguage(AppLanguage.es);
      await tester.pumpAndSettle();

      expect(fakeDoctor.runCount, 0);
      expect(
          find.text('FLRD Doctor - Diagnóstico del Sistema'), findsOneWidget);
      expect(find.textContaining('Solución Recomendada'), findsWidgets);
      expect(find.text('FLRD Doctor - Diagnóstico do Sistema'), findsNothing);
    });
  });

  group('3. Cross-Feature Services & Models Language Purity (PT / EN / ES)',
      () {
    test(
        'core, wizard, marketplace, studio, and AI services emit distinct non-mixed strings per language',
        () async {
      const sampleNode = RouteNode(
        id: 'home',
        path: '/home',
        title: 'HomeScreen',
        subtitle: 'Dashboard',
        icon: Icons.home_rounded,
        position: Offset.zero,
        filePath: 'lib/home_screen.dart',
        isProtected: true,
      );
      const sampleMaterial = ScreenMaterialItem(
        id: 'btn_1',
        type: ScreenMaterialType.primaryButton,
        label: 'Continue',
        note: 'Validate form before submit',
      );
      const emulator = ConnectedAndroidDevice(
        id: 'emulator-5554',
        name: 'Pixel 8',
        targetPlatform: 'android-arm64',
        sdk: 'Android 14',
        isEmulator: true,
      );
      final runner = AndroidDeviceRunnerService();

      final outputsByLang = <AppLanguage, List<String>>{};

      for (final lang in AppLanguage.values) {
        AppStrings.current = lang;
        final sdkStatus = FlutterSdkStatus.webSandbox();
        final nameError = ProjectNameValidator.validate('123-bad');
        final orgError = OrgIdValidator.validate('invalid');
        final niche = kBuiltInNichePacks.first;
        final explanation = const ErrorExplainerService().explain(const [
          "Plugin [id: 'com.android.application', version: '8.7.0'] was not found in any of the following sources",
        ]);
        final capture = LiveLogCaptureService()
          ..ingest('RenderFlex overflowed by 12 pixels on the bottom');
        final buildDiag = runner.classifyBuildFailureLogs(const [
          'Warning: The plugin permission_handler_android requires Android SDK version 37 or higher.',
          'Your project is configured to compile against Android SDK 35, but the following plugin(s) require to be compiled against a higher Android SDK version:',
          '- permission_handler_android compiles against Android SDK 37',
          'FAILURE: Build failed with an exception.',
        ]);
        final connDiag = AndroidDeviceRunnerService.buildConnectionDiagnostic(
          devices: const [],
          adbPath: null,
          discoveredSdkPath: null,
          hasJava: false,
          isWindows: false,
        );
        final resLines =
            DiagnosticCodeFixService.formatTerminalResolutionLines(buildDiag!);
        final variations = GeminiAiService.synthesizeWidgetVariations(
          prompt: 'bouncing ball',
          preset: PresetType.saas,
        );
        final offlineFix = await GeminiAiService.diagnoseAndSuggestAppFix(
          projectPath: '',
          issueTitle: 'Vulkan shader link error',
          crashLogs: const ['AdrenoVK-0: Failed to link shaders.', 'SIGSEGV'],
          apiKey: null,
        );

        final samples = <String>[
          AppStrings(lang).hubTagline,
          sdkStatus.localizedVersion(lang),
          SubscriptionTier.studioPro.badgeLabel,
          nameError ?? '',
          orgError ?? '',
          PresetType.saas.localizedFriendlySubtitle,
          NavigationStyle.drawer.localizedLabel,
          WizardStep.permissions.localizedTitle,
          TenancyModel.singleTenant.label,
          SeedMode.richDemo.label,
          BillingGateway.asaas.label,
          niche.localizedNicheLabel,
          TemplateTier.fullApp.label,
          DevicePermission.camera.localizedDescription,
          PubDevSort.like.label,
          ScreenMaterialType.passwordInput.displayName,
          ScreenMaterialCodeUpdater.generateAiEnhancePrompt(
              sampleNode, [sampleMaterial]),
          ScreenMaterialCodeUpdater.generateWidgetSpecificPrompt(sampleMaterial,
              routeNode: sampleNode),
          explanation?.titulo ?? '',
          explanation?.comoCorrigir ?? '',
          capture.summary.first.titulo,
          emulator.displayLabel,
          buildDiag.title,
          connDiag.title,
          resLines.join('\n'),
          variations.first.description,
          offlineFix,
          SeniorityBadge.honoraryFounder.label,
          ContributionTier.platinum.label,
          FlutterRunMode.release.description,
          nativeCrashCatalog.first.title(),
          nativeCrashCatalog.first.cause(),
        ];

        expect(samples.every((s) => s.trim().isNotEmpty), isTrue);
        outputsByLang[lang] = samples;

        if (lang == AppLanguage.en) {
          for (final sample in samples) {
            expect(
              ptOrEsAccentRegex.hasMatch(sample),
              isFalse,
              reason: 'Accented/Portuguese text leaked into EN sample: $sample',
            );
            expect(
              ptWordsInEnRegex.hasMatch(sample),
              isFalse,
              reason: 'Portuguese word leaked into EN sample: $sample',
            );
          }
        } else if (lang == AppLanguage.es) {
          for (final sample in samples) {
            expect(
              ptOnlyInEsRegex.hasMatch(sample),
              isFalse,
              reason: 'Portuguese-only word leaked into ES sample: $sample',
            );
          }
        }
      }

      // Ensure PT, EN, and ES actually produce distinct translations for prose items.
      expect(outputsByLang[AppLanguage.pt]![0],
          isNot(equals(outputsByLang[AppLanguage.en]![0])));
      expect(outputsByLang[AppLanguage.es]![0],
          isNot(equals(outputsByLang[AppLanguage.en]![0])));
      expect(outputsByLang[AppLanguage.es]![0],
          isNot(equals(outputsByLang[AppLanguage.pt]![0])));
      expect(outputsByLang[AppLanguage.en]![22],
          isNot(equals(outputsByLang[AppLanguage.pt]![22])));
      expect(outputsByLang[AppLanguage.es]![22],
          isNot(equals(outputsByLang[AppLanguage.en]![22])));
    });
  });
}
