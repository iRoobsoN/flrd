// Aba Firebase do Studio: diagnóstico local, detecção de ferramentas e
// plano de provisionamento guiado/confirmado para qualquer projeto Flutter.
//
// Princípios (os mesmos do detector de crash nativo):
// - Nada aqui cria recurso cloud, faz deploy ou escreve arquivo sem quem
//   chama confirmar com o usuário antes (ver [FirebasePlanStep]).
// - Comandos são sempre executable + lista de argumentos via Process.run
//   com runInShell: false. Nenhuma entrada do usuário é interpolada numa
//   string de shell; projectId/domínio/package são validados antes.
// - O que a CLI não faz (provedores de Auth, domínio customizado do
//   Hosting, upgrade Blaze) vira passo "console-guided", nunca automação
//   fingida. Cloud Functions exige Blaze e o plano diz isso explicitamente.
// - Logs são sanitizados: e-mails mascarados, tokens/chaves removidos.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/localization/app_strings.dart';

/// Serviços Firebase que a aba sabe provisionar/guiar.
enum FirebaseService {
  auth('firebase_auth'),
  firestore('cloud_firestore'),
  storage('firebase_storage'),
  hosting(null),
  functions('cloud_functions'),
  messaging('firebase_messaging');

  const FirebaseService(this.pubPackage);

  /// Pacote pub.dev correspondente (Hosting não tem pacote Flutter).
  final String? pubPackage;

  String get label => switch (this) {
        FirebaseService.auth => 'Authentication',
        FirebaseService.firestore => 'Cloud Firestore',
        FirebaseService.storage => 'Cloud Storage',
        FirebaseService.hosting => 'Hosting',
        FirebaseService.functions => 'Cloud Functions',
        FirebaseService.messaging => 'Cloud Messaging (FCM)',
      };
}

/// Plataformas que o `flutterfire configure` registra nesta aba.
enum FirebasePlatform {
  android,
  web;

  String get label => switch (this) {
        FirebasePlatform.android => 'Android',
        FirebasePlatform.web => 'Web',
      };
}

/// Natureza/risco de um passo do plano.
enum FirebaseStepKind {
  /// Só lê estado (versões, listas). Sem confirmação.
  readOnly,

  /// Altera arquivos/dependências do projeto local.
  local,

  /// Cria/altera recurso na conta Google do usuário.
  cloudMutation,

  /// A CLI não faz: o usuário faz no console/DNS, a aba guia.
  consoleGuided,

  /// Publica rules/hosting/functions no projeto Firebase.
  deploy,
}

/// Ações internas executadas pelo próprio FLRD (sem processo externo).
enum FirebaseInternalAction { scaffoldLocalFiles }

/// Opções escolhidas no formulário da aba.
class FirebaseProvisionOptions {
  const FirebaseProvisionOptions({
    required this.projectId,
    required this.displayName,
    this.region = 'southamerica-east1',
    this.platforms = const {FirebasePlatform.android, FirebasePlatform.web},
    this.services = const {
      FirebaseService.auth,
      FirebaseService.firestore,
      FirebaseService.hosting,
    },
    this.customDomain,
    this.dryRunDeploy = true,
  });

  final String projectId;
  final String displayName;
  final String region;
  final Set<FirebasePlatform> platforms;
  final Set<FirebaseService> services;
  final String? customDomain;

  /// Deploy começa em dry-run (valida sem publicar) quando a CLI suporta.
  final bool dryRunDeploy;

  bool get wantsFunctions => services.contains(FirebaseService.functions);

  FirebaseProvisionOptions copyWith({
    String? projectId,
    String? displayName,
    String? region,
    Set<FirebasePlatform>? platforms,
    Set<FirebaseService>? services,
    String? customDomain,
    bool clearCustomDomain = false,
    bool? dryRunDeploy,
  }) {
    return FirebaseProvisionOptions(
      projectId: projectId ?? this.projectId,
      displayName: displayName ?? this.displayName,
      region: region ?? this.region,
      platforms: platforms ?? this.platforms,
      services: services ?? this.services,
      customDomain:
          clearCustomDomain ? null : (customDomain ?? this.customDomain),
      dryRunDeploy: dryRunDeploy ?? this.dryRunDeploy,
    );
  }
}

/// Diagnóstico do estado Firebase local de um projeto Flutter.
class FirebaseProjectDiagnosis {
  const FirebaseProjectDiagnosis({
    required this.projectPath,
    required this.isFlutterProject,
    this.pubspecName,
    this.dependencies = const {},
    this.firebaseOptionsExists = false,
    this.firebaseOptionsIsPlaceholder = false,
    this.projectIdFromOptions,
    this.firebaseJsonExists = false,
    this.firebaseJsonServices = const {},
    this.hostingPublicDir,
    this.firestoreLocation,
    this.firebasercProjectId,
    this.googleServicesJsonExists = false,
    this.firestoreRulesExists = false,
    this.firestoreIndexesExists = false,
    this.storageRulesExists = false,
    this.functionsPackageExists = false,
    this.androidApplicationId,
  });

  final String projectPath;
  final bool isFlutterProject;
  final String? pubspecName;

  /// Dependências diretas do pubspec (nome -> constraint).
  final Map<String, String> dependencies;
  final bool firebaseOptionsExists;

  /// true quando firebase_options.dart ainda tem REPLACE_WITH_*/zeros.
  final bool firebaseOptionsIsPlaceholder;
  final String? projectIdFromOptions;
  final bool firebaseJsonExists;

  /// Chaves de serviço presentes no firebase.json (firestore, hosting...).
  final Set<String> firebaseJsonServices;
  final String? hostingPublicDir;
  final String? firestoreLocation;
  final String? firebasercProjectId;
  final bool googleServicesJsonExists;
  final bool firestoreRulesExists;
  final bool firestoreIndexesExists;
  final bool storageRulesExists;
  final bool functionsPackageExists;
  final String? androidApplicationId;

  bool hasPackage(String name) => dependencies.containsKey(name);

  /// Pacotes Firebase já presentes no pubspec.
  Set<String> get firebasePackages => dependencies.keys
      .where(
        (name) => name.startsWith('firebase_') || name.startsWith('cloud_'),
      )
      .toSet();

  /// ProjectId mais provável: .firebaserc manda, depois firebase_options.
  String? get effectiveProjectId => firebasercProjectId ?? projectIdFromOptions;

  /// Configuração real (não placeholder) já gerada pelo FlutterFire.
  bool get isConfigured =>
      firebaseOptionsExists && !firebaseOptionsIsPlaceholder;

  /// Dependências que faltam para os serviços escolhidos.
  List<String> missingPackagesFor(Set<FirebaseService> services) {
    final missing = <String>[];
    void need(String? package) {
      if (package != null &&
          !hasPackage(package) &&
          !missing.contains(package)) {
        missing.add(package);
      }
    }

    if (services.isNotEmpty) need('firebase_core');
    for (final service in services) {
      need(service.pubPackage);
    }
    return missing;
  }

  /// Arquivos locais de scaffold que ainda não existem.
  List<String> get missingScaffoldFiles => [
        if (!firebaseJsonExists) 'firebase.json',
        if (firebasercProjectId == null) '.firebaserc',
        if (!storageRulesExists) 'storage.rules',
      ];
}

/// Estado de uma ferramenta de linha de comando detectada.
class FirebaseToolStatus {
  const FirebaseToolStatus({
    required this.id,
    required this.executable,
    required this.installed,
    this.version,
    this.loggedInAccountMasked,
    this.installHint,
  });

  final String id;
  final String executable;
  final bool installed;
  final String? version;

  /// Conta Firebase logada, mascarada (nunca token, nunca e-mail inteiro).
  final String? loggedInAccountMasked;
  final String? installHint;

  bool get isLoggedIn => loggedInAccountMasked != null;
}

/// Um passo do plano de provisionamento.
class FirebasePlanStep {
  const FirebasePlanStep({
    required this.id,
    required this.kind,
    required this.title,
    required this.description,
    this.executable,
    this.arguments = const [],
    this.consoleUrl,
    this.internalAction,
    this.requiresConfirmation = false,
    this.requiresBlaze = false,
    this.skipCondition,
  });

  final String id;
  final FirebaseStepKind kind;
  final String Function() title;
  final String Function() description;

  /// Executável + argumentos (nunca string de shell).
  final String? executable;
  final List<String> arguments;

  /// Página do console Firebase para passos guiados/abrir manualmente.
  final String? consoleUrl;
  final FirebaseInternalAction? internalAction;
  final bool requiresConfirmation;

  /// true quando o passo exige plano Blaze (billing) na conta Google.
  final bool requiresBlaze;

  /// Condição de pulo (idempotência), em linguagem simples.
  final String Function()? skipCondition;

  bool get isExecutable => executable != null || internalAction != null;
  bool get isConsoleGuided => kind == FirebaseStepKind.consoleGuided;

  /// Comando exibível/copiável, com aspas só onde o argumento pede.
  String get displayCommand {
    if (executable == null) return '';
    final parts = [executable!, ...arguments.map(_quoteArg)];
    return parts.join(' ');
  }

  static String _quoteArg(String arg) {
    if (arg.isEmpty) return '""';
    if (RegExp(r'^[A-Za-z0-9_@%+=:,./-]+$').hasMatch(arg)) return arg;
    return '"${arg.replaceAll('"', r'\"')}"';
  }
}

/// Resultado da execução de um passo.
class FirebaseStepResult {
  const FirebaseStepResult({
    required this.stepId,
    required this.success,
    required this.exitCode,
    required this.output,
  });

  final String stepId;
  final bool success;
  final int exitCode;

  /// Saída já sanitizada (sem e-mail inteiro, token ou chave).
  final String output;
}

/// Runner injetável para testes. Sempre executable + args, sem shell.
typedef FirebaseCommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
});

class FirebaseProjectService {
  FirebaseProjectService({FirebaseCommandRunner? runner, bool? isWindows})
      : _runner = runner ?? _defaultRunner,
        _isWindows = isWindows ?? Platform.isWindows;

  final FirebaseCommandRunner _runner;
  final bool _isWindows;

  static Future<ProcessResult> _defaultRunner(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) {
    return Process.run(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      runInShell: false,
      stdoutEncoding: const Utf8Codec(allowMalformed: true),
      stderrEncoding: const Utf8Codec(allowMalformed: true),
    );
  }

  /// Nome do executável por plataforma (shims do npm/pub no Windows).
  String executableFor(String tool) {
    if (!_isWindows) return tool;
    return switch (tool) {
      'firebase' => 'firebase.cmd',
      'flutterfire' => 'flutterfire.bat',
      'flutter' => 'flutter.bat',
      'node' => 'node.exe',
      'java' => 'java.exe',
      _ => tool,
    };
  }

  // ---------------------------------------------------------------------------
  // Validações (retornam mensagem localizada ou null quando válido)
  // ---------------------------------------------------------------------------

  static String? validateProjectId(String value) {
    final id = value.trim();
    // Regra GCP/Firebase: 6-30 chars, minúsculas/dígitos/hífen,
    // começa com letra e não termina com hífen.
    if (!RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(id)) {
      return tr(
        'Project ID inválido: 6-30 caracteres, só letras minúsculas, '
            'números e hífen, começando com letra.',
        'Invalid project ID: 6-30 characters, lowercase letters, '
            'digits and hyphens only, starting with a letter.',
        'Project ID inválido: 6-30 caracteres, solo letras minúsculas, '
            'números y guion, empezando por una letra.',
      );
    }
    return null;
  }

  static String? validateDisplayName(String value) {
    final name = value.trim();
    if (name.isEmpty || name.length > 30) {
      return tr(
        'Nome de exibição deve ter de 1 a 30 caracteres.',
        'Display name must be 1 to 30 characters.',
        'El nombre visible debe tener entre 1 y 30 caracteres.',
      );
    }
    if (RegExp(r'[\x00-\x1F\x7F"\\]').hasMatch(name)) {
      return tr(
        'Nome de exibição não pode conter aspas nem caracteres de controle.',
        'Display name cannot contain quotes or control characters.',
        'El nombre visible no puede contener comillas ni caracteres de control.',
      );
    }
    return null;
  }

  /// Regiões comuns do Firestore/Functions (a lista completa fica no console).
  static const knownRegions = <String>[
    'southamerica-east1',
    'us-central1',
    'us-east1',
    'us-west1',
    'northamerica-northeast1',
    'europe-west1',
    'europe-west3',
    'asia-east1',
    'asia-northeast1',
    'australia-southeast1',
    'nam5',
    'eur3',
  ];

  static String? validateRegion(String value) {
    final region = value.trim();
    if (knownRegions.contains(region)) return null;
    if (RegExp(r'^[a-z]+-[a-z]+\d$').hasMatch(region)) return null;
    return tr(
      'Região inválida. Exemplo válido: southamerica-east1.',
      'Invalid region. Valid example: southamerica-east1.',
      'Región inválida. Ejemplo válido: southamerica-east1.',
    );
  }

  static String? validateAndroidPackage(String value) {
    final pkg = value.trim();
    if (!RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$').hasMatch(pkg)) {
      return tr(
        'Package Android inválido. Exemplo válido: com.empresa.app.',
        'Invalid Android package. Valid example: com.company.app.',
        'Paquete Android inválido. Ejemplo válido: com.empresa.app.',
      );
    }
    return null;
  }

  static String? validateCustomDomain(String value) {
    final domain = value.trim().toLowerCase();
    if (domain.isEmpty) return null; // opcional
    const label = r'[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?';
    if (!RegExp('^$label(\\.$label)+\$').hasMatch(domain) ||
        !RegExp(r'\.[a-z]{2,}$').hasMatch(domain)) {
      return tr(
        'Domínio inválido. Use só o host, sem https:// nem caminho. '
            'Exemplo: app.empresa.com.br.',
        'Invalid domain. Use the host only, no https:// or path. '
            'Example: app.company.com.',
        'Dominio inválido. Usa solo el host, sin https:// ni ruta. '
            'Ejemplo: app.empresa.com.',
      );
    }
    return null;
  }

  /// Valida o formulário inteiro; mapa campo -> erro (vazio = válido).
  Map<String, String> validateOptions(FirebaseProvisionOptions options) {
    final errors = <String, String>{};
    void add(String field, String? error) {
      if (error != null) errors[field] = error;
    }

    add('projectId', validateProjectId(options.projectId));
    add('displayName', validateDisplayName(options.displayName));
    add('region', validateRegion(options.region));
    add('customDomain', validateCustomDomain(options.customDomain ?? ''));
    if (options.platforms.isEmpty) {
      errors['platforms'] = tr(
        'Escolha pelo menos uma plataforma (Android ou Web).',
        'Pick at least one platform (Android or Web).',
        'Elige al menos una plataforma (Android o Web).',
      );
    }
    if (options.services.isEmpty) {
      errors['services'] = tr(
        'Escolha pelo menos um serviço Firebase.',
        'Pick at least one Firebase service.',
        'Elige al menos un servicio de Firebase.',
      );
    }
    return errors;
  }

  // ---------------------------------------------------------------------------
  // Diagnóstico local
  // ---------------------------------------------------------------------------

  Future<FirebaseProjectDiagnosis> diagnose(String projectPath) async {
    String? readText(String relative) {
      try {
        final file = File(p.join(projectPath, relative));
        if (!file.existsSync()) return null;
        return file.readAsStringSync();
      } catch (_) {
        return null;
      }
    }

    bool exists(String relative) =>
        File(p.join(projectPath, relative)).existsSync();

    final pubspec = readText('pubspec.yaml');
    final dependencies = pubspec == null
        ? const <String, String>{}
        : parsePubspecDependencies(pubspec);

    final optionsDart = readText(p.join('lib', 'firebase_options.dart'));
    final firebaseJsonText = readText('firebase.json');
    Map<String, dynamic>? firebaseJson;
    if (firebaseJsonText != null) {
      try {
        final decoded = jsonDecode(firebaseJsonText);
        if (decoded is Map<String, dynamic>) firebaseJson = decoded;
      } catch (_) {
        firebaseJson = null;
      }
    }

    String? firebasercProjectId;
    final firebasercText = readText('.firebaserc');
    if (firebasercText != null) {
      try {
        final decoded = jsonDecode(firebasercText);
        if (decoded is Map<String, dynamic>) {
          final projects = decoded['projects'];
          if (projects is Map && projects['default'] is String) {
            firebasercProjectId = projects['default'] as String;
          }
        }
      } catch (_) {
        firebasercProjectId = null;
      }
    }

    final hosting = firebaseJson?['hosting'];
    final firestore = firebaseJson?['firestore'];

    return FirebaseProjectDiagnosis(
      projectPath: projectPath,
      isFlutterProject: pubspec != null &&
          (pubspec.contains('sdk: flutter') ||
              Directory(p.join(projectPath, 'lib')).existsSync()),
      pubspecName: pubspec == null ? null : parsePubspecName(pubspec),
      dependencies: dependencies,
      firebaseOptionsExists: optionsDart != null,
      firebaseOptionsIsPlaceholder:
          optionsDart != null && _optionsArePlaceholder(optionsDart),
      projectIdFromOptions:
          optionsDart == null ? null : parseProjectIdFromOptions(optionsDart),
      firebaseJsonExists: firebaseJsonText != null,
      firebaseJsonServices: firebaseJson?.keys.toSet() ?? const {},
      hostingPublicDir: hosting is Map ? hosting['public']?.toString() : null,
      firestoreLocation:
          firestore is Map ? firestore['location']?.toString() : null,
      firebasercProjectId: firebasercProjectId,
      googleServicesJsonExists: exists(
        p.join('android', 'app', 'google-services.json'),
      ),
      firestoreRulesExists: exists('firestore.rules'),
      firestoreIndexesExists: exists('firestore.indexes.json'),
      storageRulesExists: exists('storage.rules'),
      functionsPackageExists: exists(p.join('functions', 'package.json')),
      androidApplicationId: _readAndroidApplicationId(projectPath),
    );
  }

  /// Placeholder only when no platform carries a real API key. A single
  /// unregistered platform (e.g. iOS) keeping REPLACE_WITH_* must not flag
  /// a project whose Android/Web config is already real.
  static bool _optionsArePlaceholder(String optionsDart) {
    final apiKeys = RegExp(r"""apiKey:\s*'([^']*)'""")
        .allMatches(optionsDart)
        .map((match) => match.group(1) ?? '')
        .toList();
    if (apiKeys.isEmpty) {
      return optionsDart.contains('REPLACE_WITH_') ||
          optionsDart.contains('000000000000');
    }
    return apiKeys.every(
      (key) => key.startsWith('REPLACE_WITH_') || key.contains('000000000000'),
    );
  }

  String? _readAndroidApplicationId(String projectPath) {
    for (final relative in [
      p.join('android', 'app', 'build.gradle.kts'),
      p.join('android', 'app', 'build.gradle'),
    ]) {
      try {
        final file = File(p.join(projectPath, relative));
        if (!file.existsSync()) continue;
        final match = RegExp(r'''applicationId\s*=?\s*["']([^"']+)["']''')
            .firstMatch(file.readAsStringSync());
        if (match != null) return match.group(1);
      } catch (_) {
        // segue tentando o próximo arquivo
      }
    }
    return null;
  }

  /// Parser mínimo do bloco `dependencies:` do pubspec (sem depender de YAML
  /// completo): suficiente para saber quais pacotes Firebase já existem.
  static Map<String, String> parsePubspecDependencies(String pubspec) {
    final deps = <String, String>{};
    var inDependencies = false;
    for (final rawLine in pubspec.split('\n')) {
      final line = rawLine.replaceAll('\r', '');
      if (RegExp(r'^dependencies:\s*$').hasMatch(line)) {
        inDependencies = true;
        continue;
      }
      if (inDependencies && RegExp(r'^\S').hasMatch(line)) {
        break; // nova seção de topo (dev_dependencies, flutter...)
      }
      if (!inDependencies) continue;
      final match = RegExp(r'^  ([a-zA-Z0-9_]+):\s*(.*)$').firstMatch(line);
      if (match != null) {
        deps[match.group(1)!] = match.group(2)!.trim();
      }
    }
    return deps;
  }

  static String? parsePubspecName(String pubspec) {
    final match = RegExp(
      r'^name:\s*([A-Za-z0-9_]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec);
    return match?.group(1);
  }

  static String? parseProjectIdFromOptions(String optionsDart) {
    final match =
        RegExp(r"""projectId:\s*['"]([^'"]+)['"]""").firstMatch(optionsDart);
    return match?.group(1);
  }

  // ---------------------------------------------------------------------------
  // Detecção de ferramentas
  // ---------------------------------------------------------------------------

  Future<List<FirebaseToolStatus>> detectTools() async {
    final tools = <FirebaseToolStatus>[];
    tools.add(
      await _detectTool(
          'firebase',
          [
            '--version',
          ],
          installHint: 'npm install -g firebase-tools'),
    );
    tools.add(
      await _detectTool(
          'flutterfire',
          [
            '--version',
          ],
          installHint: 'dart pub global activate flutterfire_cli'),
    );
    tools.add(await _detectTool('node', ['--version']));
    tools.add(await _detectTool('java', ['-version']));
    tools.add(await _detectTool('flutter', ['--version']));

    // Conta logada na Firebase CLI (mascarada; nunca token).
    final firebaseIndex = tools.indexWhere((t) => t.id == 'firebase');
    if (firebaseIndex >= 0 && tools[firebaseIndex].installed) {
      final masked = await _detectFirebaseAccount();
      if (masked != null) {
        final old = tools[firebaseIndex];
        tools[firebaseIndex] = FirebaseToolStatus(
          id: old.id,
          executable: old.executable,
          installed: old.installed,
          version: old.version,
          loggedInAccountMasked: masked,
          installHint: old.installHint,
        );
      }
    }
    return tools;
  }

  Future<FirebaseToolStatus> _detectTool(
    String id,
    List<String> versionArgs, {
    String? installHint,
  }) async {
    final executable = executableFor(id);
    try {
      final result = await _runner(
        executable,
        versionArgs,
      ).timeout(const Duration(seconds: 20));
      final output = '${result.stdout}\n${result.stderr}'.trim();
      final firstLine = output.isEmpty ? null : output.split('\n').first.trim();
      return FirebaseToolStatus(
        id: id,
        executable: executable,
        installed: result.exitCode == 0,
        version: result.exitCode == 0 ? firstLine : null,
        installHint: installHint,
      );
    } catch (_) {
      return FirebaseToolStatus(
        id: id,
        executable: executable,
        installed: false,
        installHint: installHint,
      );
    }
  }

  Future<String?> _detectFirebaseAccount() async {
    try {
      final result = await _runner(executableFor('firebase'), [
        'login:list',
      ]).timeout(const Duration(seconds: 20));
      if (result.exitCode != 0) return null;
      final email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+')
          .firstMatch('${result.stdout}\n${result.stderr}')
          ?.group(0);
      return email == null ? null : maskEmail(email);
    } catch (_) {
      return null;
    }
  }

  /// Mascara e-mail para exibição: `ro***@gmail.com`.
  static String maskEmail(String email) {
    final parts = email.split('@');
    if (parts.length != 2) return '***';
    final local = parts.first;
    final visible = local.length <= 2 ? local : local.substring(0, 2);
    return '$visible***@${parts.last}';
  }

  /// Remove segredos de qualquer saída antes de mostrar/guardar em log.
  static String sanitizeOutput(String output) {
    var text = output;
    // E-mails inteiros viram mascarados.
    text = text.replaceAllMapped(
      RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+'),
      (m) => maskEmail(m.group(0)!),
    );
    // Tokens/chaves óbvios.
    text = text.replaceAll(
      RegExp(r'(AIza[0-9A-Za-z_-]{10,})'),
      '[api-key removida]',
    );
    text = text.replaceAll(
      RegExp(
        r'((?:token|secret|password|api[_-]?key)\s*[:=]\s*)\S+',
        caseSensitive: false,
      ),
      r'$1[removido]',
    );
    text = text.replaceAll(
      RegExp(r'1//[0-9A-Za-z_-]{10,}'),
      '[token removido]',
    );
    return text.trim();
  }

  // ---------------------------------------------------------------------------
  // Plano de provisionamento
  // ---------------------------------------------------------------------------

  String consoleUrl(String projectId, [String section = 'overview']) {
    return 'https://console.firebase.google.com/project/$projectId/$section';
  }

  /// Monta o plano ordenado e idempotente. Não executa nada.
  List<FirebasePlanStep> buildPlan({
    required FirebaseProvisionOptions options,
    required FirebaseProjectDiagnosis diagnosis,
    List<FirebaseToolStatus> tools = const [],
  }) {
    final projectId = options.projectId.trim();
    final displayName = options.displayName.trim();
    final region = options.region.trim();
    final services = options.services;
    final firebaseExe = executableFor('firebase');
    final flutterfireExe = executableFor('flutterfire');
    final flutterExe = executableFor('flutter');

    bool toolInstalled(String id) =>
        tools.any((t) => t.id == id && t.installed);
    final firebaseLoggedIn = tools.any(
      (t) => t.id == 'firebase' && t.isLoggedIn,
    );

    final steps = <FirebasePlanStep>[];

    steps.add(
      FirebasePlanStep(
        id: 'check_firebase_cli',
        kind: FirebaseStepKind.readOnly,
        title: () => tr(
          'Verificar a Firebase CLI',
          'Check the Firebase CLI',
          'Verificar la Firebase CLI',
        ),
        description: () => tr(
          'Confirma se a Firebase CLI está instalada. Se faltar, instale com '
              'npm install -g firebase-tools.',
          'Checks whether the Firebase CLI is installed. If missing, install '
              'it with npm install -g firebase-tools.',
          'Confirma si la Firebase CLI está instalada. Si falta, instálala con '
              'npm install -g firebase-tools.',
        ),
        executable: firebaseExe,
        arguments: const ['--version'],
        skipCondition: toolInstalled('firebase')
            ? () => tr(
                  'CLI já detectada nesta máquina.',
                  'CLI already detected on this machine.',
                  'CLI ya detectada en este equipo.',
                )
            : null,
      ),
    );

    steps.add(
      FirebasePlanStep(
        id: 'firebase_login',
        kind: FirebaseStepKind.local,
        title: () => tr(
          'Entrar na conta Google (Firebase CLI)',
          'Sign in to Google (Firebase CLI)',
          'Iniciar sesión en Google (Firebase CLI)',
        ),
        description: () => tr(
          'Abre o navegador para você autorizar a CLI na sua conta. '
              'Nenhuma senha passa pelo FLRD.',
          'Opens the browser so you can authorize the CLI on your account. '
              'No password goes through FLRD.',
          'Abre el navegador para que autorices la CLI en tu cuenta. '
              'Ninguna contraseña pasa por FLRD.',
        ),
        executable: firebaseExe,
        arguments: const ['login'],
        skipCondition: firebaseLoggedIn
            ? () => tr(
                  'Já existe conta logada na CLI.',
                  'An account is already signed in to the CLI.',
                  'Ya hay una cuenta conectada en la CLI.',
                )
            : null,
      ),
    );

    steps.add(
      FirebasePlanStep(
        id: 'list_projects',
        kind: FirebaseStepKind.readOnly,
        title: () => tr(
          'Listar projetos Firebase da conta',
          'List Firebase projects',
          'Listar proyectos de Firebase de la cuenta',
        ),
        description: () => tr(
          'Mostra os projetos existentes para confirmar se '
              '"$projectId" já existe antes de tentar criar.',
          'Lists existing projects to confirm whether "$projectId" already '
              'exists before trying to create it.',
          'Muestra los proyectos existentes para confirmar si '
              '"$projectId" ya existe antes de intentar crearlo.',
        ),
        executable: firebaseExe,
        arguments: const ['projects:list'],
      ),
    );

    steps.add(
      FirebasePlanStep(
        id: 'create_project',
        kind: FirebaseStepKind.cloudMutation,
        title: () => tr(
          'Criar o projeto Firebase "$projectId"',
          'Create the Firebase project "$projectId"',
          'Crear el proyecto de Firebase "$projectId"',
        ),
        description: () => tr(
          'Cria o projeto no plano gratuito (Spark). Não ativa billing nem '
              'pede cartão. Pule este passo se ele já aparecer na lista acima.',
          'Creates the project on the free (Spark) plan. It does not enable '
              'billing or ask for a card. Skip this step if it already shows '
              'up in the list above.',
          'Crea el proyecto en el plan gratuito (Spark). No activa facturación ni '
              'pide tarjeta. Omite este paso si ya aparece en la lista anterior.',
        ),
        executable: firebaseExe,
        arguments: [
          'projects:create',
          projectId,
          '--display-name',
          displayName,
        ],
        requiresConfirmation: true,
        skipCondition:
            diagnosis.isConfigured && diagnosis.effectiveProjectId == projectId
                ? () => tr(
                      'Projeto já configurado localmente com este ID.',
                      'Project already configured locally with this ID.',
                      'Proyecto ya configurado localmente con este ID.',
                    )
                : () => tr(
                      'Pule se "$projectId" já existir na sua conta.',
                      'Skip if "$projectId" already exists on your account.',
                      'Omite este paso si "$projectId" ya existe en tu cuenta.',
                    ),
      ),
    );

    final missingPackages = diagnosis.missingPackagesFor(services);
    if (missingPackages.isNotEmpty) {
      steps.add(
        FirebasePlanStep(
          id: 'add_dependencies',
          kind: FirebaseStepKind.local,
          title: () => tr(
            'Adicionar dependências Firebase ao pubspec',
            'Add Firebase dependencies to pubspec',
            'Agregar dependencias de Firebase al pubspec',
          ),
          description: () => tr(
            'Instala só o que falta: ${missingPackages.join(', ')}. '
                'Altera pubspec.yaml/pubspec.lock do projeto.',
            'Installs only what is missing: ${missingPackages.join(', ')}. '
                'Changes the project pubspec.yaml/pubspec.lock.',
            'Instala solo lo que falta: ${missingPackages.join(', ')}. '
                'Modifica pubspec.yaml/pubspec.lock del proyecto.',
          ),
          executable: flutterExe,
          arguments: ['pub', 'add', ...missingPackages],
          requiresConfirmation: true,
        ),
      );
    }

    final missingScaffold = diagnosis.missingScaffoldFiles
        .where(
          (file) =>
              file != 'storage.rules' ||
              services.contains(FirebaseService.storage),
        )
        .toList();
    if (missingScaffold.isNotEmpty) {
      steps.add(
        FirebasePlanStep(
          id: 'scaffold_local_files',
          kind: FirebaseStepKind.local,
          title: () => tr(
            'Criar arquivos locais que faltam',
            'Create missing local files',
            'Crear archivos locales faltantes',
          ),
          description: () => tr(
            'Cria apenas o que não existe: ${missingScaffold.join(', ')}. '
                'Nunca sobrescreve arquivo existente nem suas rules.',
            'Creates only what does not exist: ${missingScaffold.join(', ')}. '
                'Never overwrites an existing file or your rules.',
            'Crea solo lo que no existe: ${missingScaffold.join(', ')}. '
                'Nunca sobrescribe un archivo existente ni tus reglas.',
          ),
          internalAction: FirebaseInternalAction.scaffoldLocalFiles,
          requiresConfirmation: true,
        ),
      );
    }

    final platformsArg =
        options.platforms.map((platform) => platform.name).join(',');
    steps.add(
      FirebasePlanStep(
        id: 'flutterfire_configure',
        kind: FirebaseStepKind.cloudMutation,
        title: () => tr(
          'Registrar apps e gerar a configuração real',
          'Register apps and generate the real configuration',
          'Registrar apps y generar la configuración real',
        ),
        description: () => tr(
          'O FlutterFire registra os apps (${options.platforms.map((e) => e.label).join(', ')}) '
              'no projeto e gera lib/firebase_options.dart real, substituindo '
              'o placeholder, além do google-services.json no Android.',
          'FlutterFire registers the apps (${options.platforms.map((e) => e.label).join(', ')}) '
              'in the project and generates the real lib/firebase_options.dart, '
              'replacing the placeholder, plus google-services.json on Android.',
          'FlutterFire registra las apps (${options.platforms.map((e) => e.label).join(', ')}) '
              'en el proyecto y genera el lib/firebase_options.dart real, '
              'reemplazando el marcador, además de google-services.json en Android.',
        ),
        executable: flutterfireExe,
        arguments: [
          'configure',
          '--project=$projectId',
          '--platforms=$platformsArg',
          '--yes',
        ],
        requiresConfirmation: true,
        skipCondition:
            diagnosis.isConfigured && diagnosis.effectiveProjectId == projectId
                ? () => tr(
                      'Configuração real já presente; rode de novo só para '
                          'adicionar plataforma.',
                      'Real configuration already present; '
                          'run again only to add a platform.',
                      'Configuración real ya presente; ejecuta de nuevo solo '
                          'para agregar otra plataforma.',
                    )
                : null,
      ),
    );

    if (services.contains(FirebaseService.firestore)) {
      steps.add(
        FirebasePlanStep(
          id: 'firestore_check',
          kind: FirebaseStepKind.readOnly,
          title: () => tr(
            'Verificar bancos Firestore existentes',
            'Check existing Firestore databases',
            'Verificar bases de datos Firestore existentes',
          ),
          description: () => tr(
            'Lista os bancos do projeto para não tentar criar o (default) '
                'duas vezes.',
            'Lists the project databases so the (default) one is not created '
                'twice.',
            'Lista las bases de datos del proyecto para no intentar crear '
                '(default) dos veces.',
          ),
          executable: firebaseExe,
          arguments: ['firestore:databases:list', '--project=$projectId'],
        ),
      );
      steps.add(
        FirebasePlanStep(
          id: 'firestore_create',
          kind: FirebaseStepKind.cloudMutation,
          title: () => tr(
            'Criar o banco Firestore em $region',
            'Create the Firestore database in $region',
            'Crear la base de datos Firestore en $region',
          ),
          description: () => tr(
            'Cria o banco (default) na região $region. Atenção: a região do '
                'Firestore é permanente e não pode ser trocada depois. Pule '
                'se o banco já existir na lista acima.',
            'Creates the (default) database in $region. Warning: the '
                'Firestore region is permanent and cannot be changed later. '
                'Skip if the database already exists in the list above.',
            'Crea la base (default) en la región $region. Aviso: la región de '
                'Firestore es permanente y no puede cambiarse después. Omite '
                'este paso si la base ya existe en la lista anterior.',
          ),
          executable: firebaseExe,
          arguments: [
            'firestore:databases:create',
            '(default)',
            '--location=$region',
            '--project=$projectId',
          ],
          requiresConfirmation: true,
          skipCondition: () => tr(
            'Pule se o banco (default) já existir.',
            'Skip if the (default) database already exists.',
            'Omite este paso si la base (default) ya existe.',
          ),
        ),
      );
    }

    if (services.contains(FirebaseService.auth)) {
      steps.add(
        FirebasePlanStep(
          id: 'auth_providers_console',
          kind: FirebaseStepKind.consoleGuided,
          title: () => tr(
            'Ativar provedores de login no console',
            'Enable sign-in providers in the console',
            'Activar proveedores de acceso en la consola',
          ),
          description: () => tr(
            'A CLI não ativa provedores de Auth. No console, abra '
                'Authentication > Sign-in method e ative Email/Senha (e Google, '
                'se for usar). Sem isso o login retorna CONFIGURATION_NOT_FOUND.',
            'The CLI cannot enable Auth providers. In the console, open '
                'Authentication > Sign-in method and enable Email/Password '
                '(and Google, if you will use it). Without this, sign-in '
                'returns CONFIGURATION_NOT_FOUND.',
            'La CLI no activa proveedores de Auth. En la consola, abre '
                'Authentication > Sign-in method y activa Correo/Contraseña '
                '(y Google, si lo usarás). Sin esto el acceso devuelve CONFIGURATION_NOT_FOUND.',
          ),
          consoleUrl: consoleUrl(projectId, 'authentication/providers'),
        ),
      );
    }

    if (services.contains(FirebaseService.storage)) {
      steps.add(
        FirebasePlanStep(
          id: 'storage_console',
          kind: FirebaseStepKind.consoleGuided,
          title: () => tr(
            'Ativar o Cloud Storage no console',
            'Enable Cloud Storage in the console',
            'Activar Cloud Storage en la consola',
          ),
          description: () => tr(
            'O bucket padrão é criado ao ativar o Storage no console '
                '(Storage > Começar). Depois as rules podem ser publicadas '
                'pela CLI.',
            'The default bucket is created when you enable Storage in the '
                'console (Storage > Get started). Rules can then be deployed '
                'via the CLI.',
            'El bucket por defecto se crea al activar Storage en la consola '
                '(Storage > Comenzar). Después las reglas pueden publicarse '
                'desde la CLI.',
          ),
          consoleUrl: consoleUrl(projectId, 'storage'),
        ),
      );
    }

    if (services.contains(FirebaseService.messaging)) {
      steps.add(
        FirebasePlanStep(
          id: 'messaging_console',
          kind: FirebaseStepKind.consoleGuided,
          title: () => tr(
            'Conferir o Cloud Messaging no console',
            'Review Cloud Messaging in the console',
            'Revisar Cloud Messaging en la consola',
          ),
          description: () => tr(
            'O FCM já vem ativo no projeto; use o console para enviar uma '
                'notificação de teste e conferir as credenciais da plataforma.',
            'FCM is already enabled on the project; use the console to send '
                'a test notification and review platform credentials.',
            'FCM ya viene activo en el proyecto; usa la consola para enviar una '
                'notificación de prueba y revisar las credenciales de la plataforma.',
          ),
          consoleUrl: consoleUrl(projectId, 'messaging'),
        ),
      );
    }

    if (options.wantsFunctions) {
      steps.add(
        FirebasePlanStep(
          id: 'functions_blaze_console',
          kind: FirebaseStepKind.consoleGuided,
          title: () => tr(
            'Cloud Functions exige o plano Blaze',
            'Cloud Functions requires the Blaze plan',
            'Cloud Functions requiere el plan Blaze',
          ),
          description: () => tr(
            'Functions só publica com billing ativo (Blaze, pague pelo uso). '
                'O FLRD nunca ativa billing por você: abra Uso e faturamento, '
                'revise os custos e decida. Sem Blaze, pule o deploy de '
                'Functions e use Auth/Firestore/Hosting no plano gratuito.',
            'Functions only deploys with billing enabled (Blaze, pay as you '
                'go). FLRD never enables billing for you: open Usage and '
                'billing, review the costs and decide. Without Blaze, skip '
                'the Functions deploy and use Auth/Firestore/Hosting on the '
                'free plan.',
            'Functions solo se publica con facturación activa (Blaze, pago por '
                'uso). FLRD nunca activa facturación por ti: abre Uso y facturación, '
                'revisa los costos y decide. Sin Blaze, omite el despliegue de '
                'Functions y usa Auth/Firestore/Hosting en el plan gratuito.',
          ),
          consoleUrl: consoleUrl(projectId, 'usage'),
          requiresBlaze: true,
        ),
      );
    }

    final dryRun = options.dryRunDeploy;
    List<String> deployArgs(String only) => [
          'deploy',
          '--only',
          only,
          '--project=$projectId',
          if (dryRun) '--dry-run',
        ];
    String deployNote() => dryRun
        ? tr(
            'Dry-run ligado: valida sem publicar nada.',
            'Dry-run on: validates without publishing anything.',
            'Dry-run activado: valida sin publicar nada.',
          )
        : tr(
            'Dry-run desligado: publica de verdade no projeto.',
            'Dry-run off: really publishes to the project.',
            'Dry-run desactivado: publica de verdad en el proyecto.',
          );

    if (services.contains(FirebaseService.firestore) &&
        diagnosis.firestoreRulesExists) {
      final only = diagnosis.firestoreIndexesExists
          ? 'firestore:rules,firestore:indexes'
          : 'firestore:rules';
      steps.add(
        FirebasePlanStep(
          id: 'deploy_firestore_rules',
          kind: FirebaseStepKind.deploy,
          title: () => tr(
            'Publicar rules e indexes do Firestore',
            'Deploy Firestore rules and indexes',
            'Publicar reglas e índices de Firestore',
          ),
          description: () => tr(
            'Envia firestore.rules${diagnosis.firestoreIndexesExists ? ' e firestore.indexes.json' : ''} '
                'do projeto. ${deployNote()}',
            'Sends the project firestore.rules'
                '${diagnosis.firestoreIndexesExists ? ' and firestore.indexes.json' : ''}. '
                '${deployNote()}',
            'Envía firestore.rules${diagnosis.firestoreIndexesExists ? ' y firestore.indexes.json' : ''} '
                'del proyecto. ${deployNote()}',
          ),
          executable: firebaseExe,
          arguments: deployArgs(only),
          requiresConfirmation: true,
        ),
      );
    }

    if (services.contains(FirebaseService.storage) &&
        diagnosis.storageRulesExists) {
      steps.add(
        FirebasePlanStep(
          id: 'deploy_storage_rules',
          kind: FirebaseStepKind.deploy,
          title: () => tr(
            'Publicar rules do Storage',
            'Deploy Storage rules',
            'Publicar reglas de Storage',
          ),
          description: () => tr(
            'Envia storage.rules do projeto. ${deployNote()}',
            'Sends the project storage.rules. ${deployNote()}',
            'Envía storage.rules del proyecto. ${deployNote()}',
          ),
          executable: firebaseExe,
          arguments: deployArgs('storage'),
          requiresConfirmation: true,
        ),
      );
    }

    if (services.contains(FirebaseService.hosting)) {
      steps.add(
        FirebasePlanStep(
          id: 'deploy_hosting',
          kind: FirebaseStepKind.deploy,
          title: () => tr(
            'Publicar o Hosting (build/web)',
            'Deploy Hosting (build/web)',
            'Publicar Hosting (build/web)',
          ),
          description: () => tr(
            'Publica a pasta ${diagnosis.hostingPublicDir ?? 'build/web'} em '
                'https://$projectId.web.app. Rode flutter build web antes. '
                '${deployNote()}',
            'Publishes the ${diagnosis.hostingPublicDir ?? 'build/web'} folder '
                'to https://$projectId.web.app. Run flutter build web first. '
                '${deployNote()}',
            'Publica la carpeta ${diagnosis.hostingPublicDir ?? 'build/web'} en '
                'https://$projectId.web.app. Ejecuta flutter build web antes. '
                '${deployNote()}',
          ),
          executable: firebaseExe,
          arguments: deployArgs('hosting'),
          requiresConfirmation: true,
        ),
      );

      final domain = options.customDomain?.trim().toLowerCase();
      if (domain != null && domain.isNotEmpty) {
        steps.add(
          FirebasePlanStep(
            id: 'hosting_custom_domain_console',
            kind: FirebaseStepKind.consoleGuided,
            title: () => tr(
              'Conectar o domínio $domain',
              'Connect the domain $domain',
              'Conectar el dominio $domain',
            ),
            description: () => tr(
              'Domínio customizado é pelo console: Hosting > Adicionar '
                  'domínio personalizado, depois crie no seu DNS os registros '
                  'TXT/A que o Firebase mostrar e aguarde o certificado SSL. '
                  'O FLRD não altera seu DNS.',
              'Custom domains are console-only: Hosting > Add custom domain, '
                  'then create the TXT/A records Firebase shows in your DNS '
                  'and wait for the SSL certificate. FLRD does not change '
                  'your DNS.',
              'El dominio personalizado se configura en la consola: Hosting > '
                  'Agregar dominio personalizado, luego crea en tu DNS los '
                  'registros TXT/A que muestre Firebase y espera el certificado '
                  'SSL. FLRD no modifica tu DNS.',
            ),
            consoleUrl: consoleUrl(projectId, 'hosting'),
          ),
        );
      }
    }

    if (options.wantsFunctions && diagnosis.functionsPackageExists) {
      steps.add(
        FirebasePlanStep(
          id: 'deploy_functions',
          kind: FirebaseStepKind.deploy,
          title: () => tr(
            'Publicar Cloud Functions',
            'Deploy Cloud Functions',
            'Publicar Cloud Functions',
          ),
          description: () => tr(
            'Publica a pasta functions/. Exige Blaze ativo e pode gerar '
                'custo pelo uso. ${deployNote()}',
            'Deploys the functions/ folder. Requires Blaze enabled and may '
                'generate usage costs. ${deployNote()}',
            'Publica la carpeta functions/. Requiere Blaze activo y puede '
                'generar costos por uso. ${deployNote()}',
          ),
          executable: firebaseExe,
          arguments: deployArgs('functions'),
          requiresConfirmation: true,
          requiresBlaze: true,
        ),
      );
    }

    return steps;
  }

  // ---------------------------------------------------------------------------
  // Execução (só depois da confirmação de quem chama)
  // ---------------------------------------------------------------------------

  Future<FirebaseStepResult> runStep({
    required FirebasePlanStep step,
    required FirebaseProvisionOptions options,
    required FirebaseProjectDiagnosis diagnosis,
  }) async {
    if (step.internalAction == FirebaseInternalAction.scaffoldLocalFiles) {
      return _scaffoldLocalFiles(step, options, diagnosis);
    }
    if (step.executable == null) {
      return FirebaseStepResult(
        stepId: step.id,
        success: false,
        exitCode: -1,
        output: tr(
          'Passo guiado pelo console: nada para executar aqui.',
          'Console-guided step: nothing to run here.',
          'Paso guiado en la consola: nada que ejecutar aquí.',
        ),
      );
    }
    try {
      final result = await _runner(
        step.executable!,
        step.arguments,
        workingDirectory: diagnosis.projectPath,
      ).timeout(const Duration(minutes: 10));
      final output = sanitizeOutput('${result.stdout}\n${result.stderr}');
      return FirebaseStepResult(
        stepId: step.id,
        success: result.exitCode == 0,
        exitCode: result.exitCode,
        output: output,
      );
    } on ProcessException catch (e) {
      return FirebaseStepResult(
        stepId: step.id,
        success: false,
        exitCode: -1,
        output: tr(
          'Não consegui executar "${step.executable}": ${e.message}. '
              'Confira se a ferramenta está instalada e no PATH.',
          'Could not run "${step.executable}": ${e.message}. '
              'Check that the tool is installed and on PATH.',
          'No se pudo ejecutar "${step.executable}": ${e.message}. '
              'Verifica que la herramienta esté instalada y en el PATH.',
        ),
      );
    } catch (e) {
      return FirebaseStepResult(
        stepId: step.id,
        success: false,
        exitCode: -1,
        output: sanitizeOutput('$e'),
      );
    }
  }

  /// Cria firebase.json/.firebaserc/storage.rules apenas se ausentes.
  /// Nunca sobrescreve arquivo existente (em especial rules do usuário).
  Future<FirebaseStepResult> _scaffoldLocalFiles(
    FirebasePlanStep step,
    FirebaseProvisionOptions options,
    FirebaseProjectDiagnosis diagnosis,
  ) async {
    final created = <String>[];
    final skipped = <String>[];

    Future<void> createIfAbsent(String relative, String content) async {
      final file = File(p.join(diagnosis.projectPath, relative));
      if (file.existsSync()) {
        skipped.add(relative);
        return;
      }
      await file.parent.create(recursive: true);
      await file.writeAsString(content);
      created.add(relative);
    }

    try {
      final services = options.services;
      final firebaseJson = <String, dynamic>{
        if (services.contains(FirebaseService.firestore))
          'firestore': {
            'rules': 'firestore.rules',
            'indexes': 'firestore.indexes.json',
            'database': '(default)',
            'location': options.region.trim(),
          },
        if (services.contains(FirebaseService.storage))
          'storage': {'rules': 'storage.rules'},
        if (services.contains(FirebaseService.hosting))
          'hosting': {
            'public': diagnosis.hostingPublicDir ?? 'build/web',
            'ignore': ['firebase.json', '**/.*', '**/node_modules/**'],
            'rewrites': [
              {'source': '**', 'destination': '/index.html'},
            ],
          },
        if (services.contains(FirebaseService.functions))
          'functions': [
            {
              'source': 'functions',
              'codebase': 'default',
              'runtime': 'nodejs20',
              'ignore': [
                'node_modules',
                '.git',
                'firebase-debug.log',
                'firebase-debug.*.log',
                '*.local',
              ],
            },
          ],
      };
      await createIfAbsent(
        'firebase.json',
        '${const JsonEncoder.withIndent('  ').convert(firebaseJson)}\n',
      );
      await createIfAbsent(
        '.firebaserc',
        '${const JsonEncoder.withIndent('  ').convert({
              'projects': {'default': options.projectId.trim()},
            })}\n',
      );
      if (services.contains(FirebaseService.storage)) {
        await createIfAbsent('storage.rules', _defaultStorageRules);
      }
    } catch (e) {
      return FirebaseStepResult(
        stepId: step.id,
        success: false,
        exitCode: -1,
        output: sanitizeOutput('$e'),
      );
    }

    return FirebaseStepResult(
      stepId: step.id,
      success: true,
      exitCode: 0,
      output: [
        if (created.isNotEmpty)
          tr(
            'Criados: ${created.join(', ')}.',
            'Created: ${created.join(', ')}.',
            'Creados: ${created.join(', ')}.',
          ),
        if (skipped.isNotEmpty)
          tr(
            'Já existiam e foram preservados: ${skipped.join(', ')}.',
            'Already existed and were preserved: ${skipped.join(', ')}.',
            'Ya existían y se conservaron: ${skipped.join(', ')}.',
          ),
      ].join('\n'),
    );
  }

  static const _defaultStorageRules = '''
rules_version = '2';
// Gerado pelo FLRD. Revise antes de publicar: por padrão, só usuários
// autenticados leem/escrevem. Ajuste por pasta conforme o seu app.
service firebase.storage {
  match /b/{bucket}/o {
    match /{allPaths=**} {
      allow read, write: if request.auth != null;
    }
  }
}
''';
}
