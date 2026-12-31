// Detector/corretor de crashes nativos conhecidos (Android release).
//
// Motivado pelo crash real do Habits Hero (2026-12-24): o app da Play
// Store fechava antes da splash com
//   FATAL EXCEPTION: main
//   Unable to get provider androidx.startup.InitializationProvider
//   Caused by: Failed to create an instance of
//     androidx.work.impl.WorkDatabase
//   ... at androidx.work.WorkManagerInitializer...
// Causa: google_mobile_ads traz work-runtime/Room; com minify ligado e
// AGP 9 (R8 strictFullModeForKeepRules é o padrão), o R8 remove o
// construtor sem argumentos do WorkDatabase_Impl, que o Room instancia
// por reflexão. Em debug não acontece — por isso o dev não vê no teste.
//
// Este arquivo é puro/testável: catálogo de assinaturas, matcher,
// merge idempotente de keep rules e diagnóstico preventivo do projeto.
// Nada aqui escreve arquivo sem quem chama confirmar com o usuário.
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/localization/app_strings.dart';

/// Keep rules que corrigem o crash WorkManager/Room do Hero.
const workManagerKeepRules = <String>[
  '-keep class androidx.work.impl.WorkDatabase_Impl { <init>(); }',
  '-keep class * extends androidx.work.InputMerger { <init>(); }',
];

/// Uma assinatura de crash nativo conhecido.
class NativeCrashSignature {
  const NativeCrashSignature({
    required this.id,
    required this.requiredPatterns,
    required this.title,
    required this.cause,
    required this.fixSteps,
    this.keepRules = const [],
    this.keepRuleForCapture,
  });

  final String id;

  /// Todos precisam casar no log (evita falso positivo de linha solta).
  final List<RegExp> requiredPatterns;
  final String Function() title;
  final String Function() cause;
  final String Function() fixSteps;

  /// Keep rules fixas da correção (vazio = sem correção automática segura).
  final List<String> keepRules;

  /// Gera keep rule a partir do grupo 1 do primeiro padrão (ex.: classe
  /// `*_Impl` capturada da stack), quando a correção depende do log.
  final String Function(String captured)? keepRuleForCapture;

  bool get hasAutoFix => keepRules.isNotEmpty || keepRuleForCapture != null;
}

/// Diagnóstico de um crash reconhecido no log.
class NativeCrashDiagnosis {
  const NativeCrashDiagnosis({
    required this.signature,
    required this.evidence,
    required this.keepRules,
  });

  final NativeCrashSignature signature;
  final String evidence;

  /// Keep rules concretas a aplicar (já resolvidas do log, se for o caso).
  final List<String> keepRules;

  bool get hasAutoFix => keepRules.isNotEmpty;
}

/// Catálogo extensível. Ordem importa: mais específico primeiro.
final List<NativeCrashSignature> nativeCrashCatalog = [
  // 1) WorkManager/Room via google_mobile_ads + R8 (caso Hero).
  NativeCrashSignature(
    id: 'workmanager_workdatabase_r8',
    requiredPatterns: [
      RegExp(
        r'Failed to create an instance of androidx\.work\.impl\.WorkDatabase',
      ),
    ],
    title: () => tr(
      'Crash ao abrir: WorkManager/Room removido pelo R8',
      'Crash on launch: WorkManager/Room stripped by R8',
      'Fallo al abrir: WorkManager/Room eliminado por R8',
    ),
    cause: () => tr(
      'O app morre antes da primeira tela. O google_mobile_ads traz o '
          'WorkManager (com o banco Room dele), e no build de release com '
          'minify o R8 remove o construtor do WorkDatabase_Impl, que o Room '
          'cria por reflexão. Em debug funciona; na Play Store fecha ao abrir.',
      'The app dies before the first screen. google_mobile_ads brings '
          'WorkManager (with its Room database), and in a minified release '
          'build R8 removes the WorkDatabase_Impl constructor, which Room '
          'creates by reflection. Debug works; the Play Store build closes '
          'on launch.',
      'La app se cierra antes de la primera pantalla. google_mobile_ads trae '
          'WorkManager (con su base de datos Room) y en la compilación release '
          'con minify, R8 elimina el constructor de WorkDatabase_Impl, que Room '
          'crea por reflexión. En debug funciona; en Play Store se cierra al abrir.',
    ),
    fixSteps: () => tr(
      'Adicione as keep rules do WorkManager em '
          'android/app/proguard-rules.pro (botão "Aplicar correção"), '
          'gere um novo build de release e teste abrindo o app instalado '
          'antes de publicar.',
      'Add the WorkManager keep rules to '
          'android/app/proguard-rules.pro ("Apply fix" button), build a new '
          'release and test by opening the installed app before publishing.',
      'Agrega las keep rules de WorkManager en '
          'android/app/proguard-rules.pro (botón "Aplicar solución"), genera '
          'una nueva compilación release y prueba abriendo la app instalada '
          'antes de publicar.',
    ),
    keepRules: workManagerKeepRules,
  ),

  // 2) Room genérico: qualquer *_Impl que o R8 quebrou do mesmo jeito.
  NativeCrashSignature(
    id: 'room_impl_r8',
    requiredPatterns: [
      RegExp(r'Failed to create an instance of ([\w.$]+_Impl)\b'),
    ],
    title: () => tr(
      'Crash ao abrir: banco Room removido pelo R8',
      'Crash on launch: Room database stripped by R8',
      'Fallo al abrir: base Room eliminada por R8',
    ),
    cause: () => tr(
      'O Room cria a implementação do banco (classe *_Impl) por '
          'reflexão, mas o R8 do build de release removeu o construtor '
          'dela. Em debug funciona; em release fecha ao abrir.',
      'Room creates the database implementation (*_Impl class) by '
          'reflection, but R8 in the release build removed its constructor. '
          'Debug works; release closes on launch.',
      'Room crea la implementación de la base de datos (clase *_Impl) por '
          'reflexión, pero R8 en la compilación release eliminó su constructor. '
          'En debug funciona; en release se cierra al abrir.',
    ),
    fixSteps: () => tr(
      'Adicione a keep rule da classe *_Impl citada em '
          'android/app/proguard-rules.pro (botão "Aplicar correção"), '
          'gere um novo build de release e teste abrindo o app instalado.',
      'Add the keep rule for the cited *_Impl class to '
          'android/app/proguard-rules.pro ("Apply fix" button), build a new '
          'release and test by opening the installed app.',
      'Agrega la keep rule de la clase *_Impl citada en '
          'android/app/proguard-rules.pro (botón "Aplicar solución"), genera '
          'una nueva compilación release y prueba abriendo la app instalada.',
    ),
    keepRuleForCapture: (implClass) => '-keep class $implClass { <init>(); }',
  ),

  // 3) InitializationProvider sem causa conhecida: explica, não corrige.
  NativeCrashSignature(
    id: 'initialization_provider_unknown',
    requiredPatterns: [
      RegExp(
        r'Unable to get provider '
        r'androidx\.startup\.InitializationProvider',
      ),
    ],
    title: () => tr(
      'Crash ao abrir: inicialização Android (App Startup)',
      'Crash on launch: Android initialization (App Startup)',
      'Fallo al abrir: inicialización Android (App Startup)',
    ),
    cause: () => tr(
      'Um componente Android que inicializa sozinho ao abrir o app '
          '(via App Startup) falhou antes da primeira tela. A linha '
          '"Caused by:" logo abaixo no Logcat nomeia o componente — sem '
          'ela não dá para corrigir com segurança.',
      'An Android component that initializes itself when the app opens '
          '(via App Startup) failed before the first screen. The '
          '"Caused by:" line right below in Logcat names the component — '
          'without it there is no safe automatic fix.',
      'Un componente Android que se inicializa solo al abrir la app '
          '(vía App Startup) falló antes de la primera pantalla. La línea '
          '"Caused by:" debajo en Logcat nombra el componente — sin '
          'ella no es posible corregir de forma segura.',
    ),
    fixSteps: () => tr(
      'Capture o Logcat completo do crash (botão Logcat do FLRD) e '
          'procure a primeira linha "Caused by:". Se for WorkDatabase ou '
          'outra classe *_Impl, o FLRD reconhece e oferece a correção.',
      'Capture the full crash Logcat (FLRD Logcat button) and look for '
          'the first "Caused by:" line. If it is WorkDatabase or another '
          '*_Impl class, FLRD recognizes it and offers the fix.',
      'Captura el Logcat completo del fallo (botón Logcat de FLRD) y '
          'busca la primera línea "Caused by:". Si es WorkDatabase u otra '
          'clase *_Impl, FLRD la reconoce y ofrece la solución.',
    ),
  ),
];

class NativeCrashMatcher {
  const NativeCrashMatcher([this.catalog = const []]);

  /// Catálogo customizado (testes/extensão); vazio usa o padrão.
  final List<NativeCrashSignature> catalog;

  List<NativeCrashSignature> get _effective =>
      catalog.isEmpty ? nativeCrashCatalog : catalog;

  /// Retorna o diagnóstico da primeira assinatura que casa, ou `null`.
  NativeCrashDiagnosis? match(List<String> logLines) {
    if (logLines.isEmpty) return null;
    final joined = logLines.join('\n');
    for (final signature in _effective) {
      RegExpMatch? firstMatch;
      var allMatch = true;
      for (final pattern in signature.requiredPatterns) {
        final m = pattern.firstMatch(joined);
        if (m == null) {
          allMatch = false;
          break;
        }
        firstMatch ??= m;
      }
      if (!allMatch) continue;
      final rules = <String>[...signature.keepRules];
      final captured = (firstMatch != null && firstMatch.groupCount >= 1)
          ? firstMatch.group(1)
          : null;
      if (signature.keepRuleForCapture != null && captured != null) {
        rules.add(signature.keepRuleForCapture!(captured));
      }
      return NativeCrashDiagnosis(
        signature: signature,
        evidence: _evidence(logLines, signature.requiredPatterns.first),
        keepRules: List.unmodifiable(rules),
      );
    }
    return null;
  }

  String _evidence(List<String> lines, RegExp pattern) {
    for (var i = 0; i < lines.length; i++) {
      if (!pattern.hasMatch(lines[i])) continue;
      final buffer = StringBuffer(lines[i].trim());
      var added = 0;
      for (var j = i + 1; j < lines.length && added < 6; j++) {
        final next = lines[j].trim();
        final isStack = next.startsWith('at ') ||
            next.contains('Caused by:') ||
            next.contains('AndroidRuntime: \tat ') ||
            next.contains('AndroidRuntime: at ');
        if (!isStack) break;
        buffer.writeln();
        buffer.write(next);
        added++;
      }
      return buffer.toString();
    }
    return '';
  }
}

/// Normaliza uma keep rule para comparação (espaços não importam).
String normalizeKeepRule(String rule) =>
    rule.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Regras de [rules] que ainda não existem em [proguardContent].
List<String> missingKeepRules(String proguardContent, List<String> rules) {
  final existing = proguardContent
      .split('\n')
      .map(normalizeKeepRule)
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toSet();
  return rules
      .where((r) => !existing.contains(normalizeKeepRule(r)))
      .toList(growable: false);
}

/// Acrescenta as regras que faltam, com comentário. Idempotente:
/// aplicar de novo não duplica nem muda o conteúdo.
String mergeKeepRules(
  String proguardContent,
  List<String> rules, {
  String? comment,
}) {
  final missing = missingKeepRules(proguardContent, rules);
  if (missing.isEmpty) return proguardContent;
  final buffer = StringBuffer(proguardContent);
  if (proguardContent.isNotEmpty && !proguardContent.endsWith('\n')) {
    buffer.writeln();
  }
  if (proguardContent.trim().isNotEmpty) buffer.writeln();
  buffer.writeln(
    comment ??
        '# Added by FLRD: keep reflective constructors R8 would strip '
            '(native crash fix).',
  );
  for (final rule in missing) {
    buffer.writeln(rule);
  }
  return buffer.toString();
}

class ProguardFixResult {
  const ProguardFixResult({
    required this.filePath,
    required this.addedRules,
    required this.createdFile,
  });

  final String filePath;
  final List<String> addedRules;
  final bool createdFile;

  bool get changed => addedRules.isNotEmpty;
}

/// Aplica [rules] em `android/app/proguard-rules.pro` do projeto.
/// Quem chama DEVE confirmar com o usuário antes — nunca silencioso.
Future<ProguardFixResult> applyKeepRulesToProject({
  required String projectPath,
  required List<String> rules,
  String? comment,
}) async {
  final file = File(
    p.join(projectPath, 'android', 'app', 'proguard-rules.pro'),
  );
  final existed = await file.exists();
  final current = existed ? await file.readAsString() : '';
  final added = missingKeepRules(current, rules);
  if (added.isNotEmpty) {
    await file.parent.create(recursive: true);
    await file.writeAsString(mergeKeepRules(current, rules, comment: comment));
  }
  return ProguardFixResult(
    filePath: file.path,
    addedRules: added,
    createdFile: !existed && added.isNotEmpty,
  );
}

/// Risco preventivo: projeto que vai crashar em release do mesmo jeito.
class NativeCrashRisk {
  const NativeCrashRisk({required this.missingRules});
  final List<String> missingRules;
}

/// Avalia o risco a partir dos conteúdos (puro, testável).
/// Risco = google_mobile_ads no pubspec + minify/shrink no Gradle +
/// keep rule do WorkManager ausente.
NativeCrashRisk? evaluateNativeCrashRisk({
  required String pubspecContent,
  required String gradleContent,
  required String proguardContent,
}) {
  final hasAds = RegExp(
    r'^\s*google_mobile_ads\s*:',
    multiLine: true,
  ).hasMatch(pubspecContent);
  if (!hasAds) return null;
  final minifyOn = RegExp(
    r'(isMinifyEnabled|minifyEnabled)\s*=?\s*true|'
    r'(isShrinkResources|shrinkResources)\s*=?\s*true',
  ).hasMatch(gradleContent);
  if (!minifyOn) return null;
  final missing = missingKeepRules(proguardContent, workManagerKeepRules);
  if (missing.isEmpty) return null;
  return NativeCrashRisk(missingRules: missing);
}

/// Lê o projeto aberto e avalia o risco preventivo. Arquivo ausente
/// conta como conteúdo vazio; erro de leitura retorna `null`.
Future<NativeCrashRisk?> checkProjectNativeCrashRisk(String projectPath) async {
  if (projectPath.trim().isEmpty) return null;
  Future<String> readOrEmpty(String path) async {
    try {
      final f = File(path);
      return await f.exists() ? await f.readAsString() : '';
    } catch (_) {
      return '';
    }
  }

  final pubspec = await readOrEmpty(p.join(projectPath, 'pubspec.yaml'));
  if (pubspec.isEmpty) return null;
  var gradle = await readOrEmpty(
    p.join(projectPath, 'android', 'app', 'build.gradle.kts'),
  );
  if (gradle.isEmpty) {
    gradle = await readOrEmpty(
      p.join(projectPath, 'android', 'app', 'build.gradle'),
    );
  }
  final proguard = await readOrEmpty(
    p.join(projectPath, 'android', 'app', 'proguard-rules.pro'),
  );
  return evaluateNativeCrashRisk(
    pubspecContent: pubspec,
    gradleContent: gradle,
    proguardContent: proguard,
  );
}
