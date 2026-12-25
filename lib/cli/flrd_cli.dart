// CLI de leitura do FLRD, feita para agentes (AI-first).
//
// Comandos: `doctor`, `project inspect <path>` e `firebase plan <path>`.
// Todos são somente leitura: nada aqui cria recurso cloud, faz deploy,
// escreve arquivo ou instala ferramenta.
//
// Contrato de saída:
// - Com `--json`, stdout é JSON puro e versionado
//   ({"schemaVersion":1,"command":...,"ok":bool,...}), sem banner nem ANSI.
//   Erros também saem em JSON.
// - Sem `--json`, saída humana curta.
// - Códigos de saída: 0 = ok; 1 = erro de uso/validação/caminho;
//   2 = doctor rodou mas o ambiente não está pronto (sem flutter/dart).
//
// Segurança: processos são sempre executable + lista de argumentos via
// Process.run com runInShell: false. Nenhuma entrada do usuário vira string
// de shell. Saídas de probes são sanitizadas (sem e-mail inteiro, token ou
// chave) antes de entrar no JSON.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../features/studio/services/firebase_project_service.dart';

/// Runner injetável para testes. Sempre executable + args, sem shell.
typedef CliCommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
});

/// Resultado de um comando do CLI de leitura.
class CliOutcome {
  const CliOutcome({
    required this.exitCode,
    required this.stdoutText,
    this.stderrText = '',
  });

  final int exitCode;
  final String stdoutText;
  final String stderrText;
}

class FlrdCli {
  FlrdCli({
    CliCommandRunner? runner,
    bool? isWindows,
    this.probeTimeout = const Duration(seconds: 5),
    FirebaseProjectService? firebaseService,
  })  : _runner = runner ?? _defaultRunner,
        _isWindows = isWindows ?? Platform.isWindows,
        _firebaseService = firebaseService ??
            FirebaseProjectService(runner: runner, isWindows: isWindows);

  final CliCommandRunner _runner;
  final bool _isWindows;
  final Duration probeTimeout;
  final FirebaseProjectService _firebaseService;

  static const schemaVersion = 1;

  /// Comandos de leitura tratados aqui (o resto fica com o bin/flrd.dart).
  static const readCommands = {'doctor', 'project', 'firebase'};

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

  /// Nome do executável por plataforma. No Windows, flutter/dart/flutterfire
  /// são shims .bat e firebase é .cmd (npm); Process.run sem shell resolve
  /// esses shims pelo PATH no Windows. Se um shim não resolver na máquina do
  /// usuário, o probe reporta installed:false em vez de travar ou fingir.
  String executableFor(String tool) {
    if (!_isWindows) return tool;
    return switch (tool) {
      'firebase' => 'firebase.cmd',
      'flutterfire' => 'flutterfire.bat',
      'flutter' => 'flutter.bat',
      'dart' => 'dart.bat',
      'node' => 'node.exe',
      'java' => 'java.exe',
      'adb' => 'adb.exe',
      _ => tool,
    };
  }

  Future<CliOutcome> run(List<String> arguments) async {
    if (arguments.isEmpty) {
      return _error('flrd', false, 'usage', _usage);
    }
    final command = arguments.first;
    final rest = arguments.sublist(1);
    final json = rest.contains('--json');
    final args = rest.where((a) => a != '--json').toList();

    if (args.contains('--help') || args.contains('-h')) {
      return const CliOutcome(exitCode: 0, stdoutText: '$_usage\n');
    }

    return switch (command) {
      'doctor' => await _doctor(args, json),
      'project' => await _project(args, json),
      'firebase' => await _firebase(args, json),
      _ => _error(command, json, 'unknown_command', _usage),
    };
  }

  static const _usage = '''
Usage:
  flrd doctor [--json]
  flrd project inspect <path> [--json]
  flrd firebase plan <path> [--project-id=<id>] [--region=<region>]
                           [--services=auth,firestore,hosting] [--json]

Read-only commands for agents. Exit codes: 0 ok, 1 usage/validation error,
2 doctor ran but the environment is not ready (flutter/dart missing).''';

  // ---------------------------------------------------------------------------
  // doctor
  // ---------------------------------------------------------------------------

  static const _probes = <String, List<String>>{
    'flutter': ['--version'],
    'dart': ['--version'],
    'java': ['-version'],
    'adb': ['--version'],
    'firebase': ['--version'],
    'node': ['--version'],
    'flutterfire': ['--version'],
  };

  Future<CliOutcome> _doctor(List<String> args, bool json) async {
    if (args.isNotEmpty) {
      return _error(
          'doctor', json, 'usage', 'doctor takes no arguments.\n$_usage');
    }

    final tools = await Future.wait(
      _probes.entries.map((e) => _probe(e.key, e.value)),
    );
    final byId = {for (final t in tools) t['id'] as String: t};
    final ready = byId['flutter']!['installed'] == true &&
        byId['dart']!['installed'] == true;

    final devices = byId['adb']!['installed'] == true
        ? await _adbDevices()
        : <Map<String, Object?>>[];

    final payload = <String, Object?>{
      'schemaVersion': schemaVersion,
      'command': 'doctor',
      'ok': ready,
      'ready': ready,
      'platform': Platform.operatingSystem,
      'tools': tools,
      'devices': devices,
      'nextSteps': [
        if (byId['flutter']!['installed'] != true)
          'Install Flutter or add its bin directory to PATH.',
        if (byId['dart']!['installed'] != true)
          'Dart comes with Flutter; check the Flutter SDK installation.',
        if (byId['adb']!['installed'] != true)
          'ADB not found: install Android platform-tools for device work.',
        if (devices.any((d) => d['state'] == 'unauthorized'))
          'Unlock the phone and accept the USB debugging (RSA) prompt.',
        if (byId['firebase']!['installed'] != true)
          'Firebase CLI missing (only needed for Firebase deploys): '
              'npm install -g firebase-tools',
      ],
    };

    if (json) {
      return CliOutcome(
        exitCode: ready ? 0 : 2,
        stdoutText: '${jsonEncode(payload)}\n',
      );
    }
    final lines = <String>[
      ready ? 'FLRD doctor: ready' : 'FLRD doctor: NOT ready',
      for (final t in tools)
        '  ${t['installed'] == true ? 'ok  ' : 'miss'} ${t['id']}'
            '${t['version'] != null ? ' — ${t['version']}' : ''}',
      for (final d in devices) '  device ${d['serial']} (${d['state']})',
      for (final s in payload['nextSteps'] as List) '  next: $s',
    ];
    return CliOutcome(
        exitCode: ready ? 0 : 2, stdoutText: '${lines.join('\n')}\n');
  }

  Future<Map<String, Object?>> _probe(String id, List<String> args) async {
    final executable = executableFor(id);
    try {
      final result = await _runner(executable, args).timeout(probeTimeout);
      final output = FirebaseProjectService.sanitizeOutput(
        '${result.stdout}\n${result.stderr}',
      );
      final firstLine = output.isEmpty ? null : output.split('\n').first.trim();
      return {
        'id': id,
        'executable': executable,
        'installed': result.exitCode == 0,
        'version': result.exitCode == 0 ? firstLine : null,
      };
    } catch (_) {
      // Não encontrado, sem permissão ou timeout: não instalado, sem travar.
      return {
        'id': id,
        'executable': executable,
        'installed': false,
        'version': null,
      };
    }
  }

  Future<List<Map<String, Object?>>> _adbDevices() async {
    try {
      final result = await _runner(
        executableFor('adb'),
        ['devices'],
      ).timeout(probeTimeout);
      if (result.exitCode != 0) return const [];
      final devices = <Map<String, Object?>>[];
      for (final raw in '${result.stdout}'.split('\n')) {
        final line = raw.trim();
        if (line.isEmpty || line.startsWith('List of devices')) continue;
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length < 2) continue;
        devices.add({'serial': parts[0], 'state': parts[1]});
      }
      return devices;
    } catch (_) {
      return const [];
    }
  }

  // ---------------------------------------------------------------------------
  // project inspect
  // ---------------------------------------------------------------------------

  Future<CliOutcome> _project(List<String> args, bool json) async {
    if (args.isEmpty || args.first != 'inspect') {
      return _error(
        'project',
        json,
        'usage',
        'Usage: flrd project inspect <path> [--json]',
      );
    }
    final paths = args.sublist(1).where((a) => !a.startsWith('--')).toList();
    if (paths.length != 1) {
      return _error(
        'project inspect',
        json,
        'usage',
        'Usage: flrd project inspect <path> [--json]',
      );
    }
    final inspection = await inspectProject(paths.single);
    if (inspection.error != null) {
      return _error('project inspect', json, 'invalid_path', inspection.error!);
    }
    final payload = inspection.payload!;
    if (json) {
      return CliOutcome(exitCode: 0, stdoutText: '${jsonEncode(payload)}\n');
    }
    final project = payload['project'] as Map<String, Object?>;
    final routes = payload['routes'] as Map<String, Object?>;
    final firebase = payload['firebase'] as Map<String, Object?>;
    return CliOutcome(
      exitCode: 0,
      stdoutText: 'Project: ${project['name']} (${project['path']})\n'
          '  applicationId: ${project['androidApplicationId'] ?? 'unknown'}\n'
          '  dependencies: ${(project['dependencies'] as Map).length}\n'
          '  permissions: ${(project['androidPermissions'] as List).join(', ')}\n'
          '  routes detected: ${routes['count']} (${routes['method']})\n'
          '  firebase: configured=${firebase['configured']} '
          'projectId=${firebase['projectId'] ?? 'none'}\n',
    );
  }

  /// Inspeção reutilizável (também pelo firebase plan).
  Future<({Map<String, Object?>? payload, String? error})> inspectProject(
    String path,
  ) async {
    final dir = Directory(path);
    if (!dir.existsSync()) {
      return (payload: null, error: 'Path does not exist: $path');
    }
    final pubspec = File(p.join(path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) {
      return (
        payload: null,
        error: 'No pubspec.yaml in $path — not a Flutter/Dart project root.',
      );
    }

    final diagnosis = await _firebaseService.diagnose(path);
    final permissions = _androidPermissions(path);
    final routes = _detectRoutes(path);

    return (
      payload: <String, Object?>{
        'schemaVersion': schemaVersion,
        'command': 'project inspect',
        'ok': true,
        'project': {
          'path': p.absolute(path),
          'name': diagnosis.pubspecName,
          'isFlutterProject': diagnosis.isFlutterProject,
          'androidApplicationId': diagnosis.androidApplicationId,
          'dependencies': {
            for (final e
                in (diagnosis.dependencies.entries.toList()
                  ..sort((a, b) => a.key.compareTo(b.key))))
              e.key: e.value,
          },
          'androidPermissions': permissions,
        },
        'routes': {
          'count': routes.length,
          'paths': routes,
          'method':
              'static regex over lib/**/*.dart for GoRoute path literals; '
                  'dynamic/generated routes are not counted',
        },
        'firebase': _firebaseJson(diagnosis),
      },
      error: null,
    );
  }

  Map<String, Object?> _firebaseJson(FirebaseProjectDiagnosis d) => {
        'configured': d.isConfigured,
        'projectId': d.effectiveProjectId,
        'packages': d.firebasePackages.toList()..sort(),
        'optionsExists': d.firebaseOptionsExists,
        'optionsIsPlaceholder': d.firebaseOptionsIsPlaceholder,
        'googleServicesJsonExists': d.googleServicesJsonExists,
        'firebaseJsonServices': d.firebaseJsonServices.toList()..sort(),
        'hostingPublicDir': d.hostingPublicDir,
        'firestoreLocation': d.firestoreLocation,
        'firestoreRulesExists': d.firestoreRulesExists,
        'missingScaffoldFiles': d.missingScaffoldFiles,
      };

  List<String> _androidPermissions(String projectPath) {
    final manifest = File(
      p.join(
          projectPath, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'),
    );
    if (!manifest.existsSync()) return const [];
    try {
      final text = manifest.readAsStringSync();
      return RegExp(
        r'<uses-permission[^>]*android:name="([^"]+)"',
      ).allMatches(text).map((m) => m.group(1)!).toSet().toList()
        ..sort();
    } catch (_) {
      return const [];
    }
  }

  List<String> _detectRoutes(String projectPath) {
    final lib = Directory(p.join(projectPath, 'lib'));
    if (!lib.existsSync()) return const [];
    final routes = <String>{};
    try {
      for (final entity in lib.listSync(recursive: true, followLinks: false)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final String text;
        try {
          text = entity.readAsStringSync();
        } catch (_) {
          continue;
        }
        for (final match in RegExp(
          r"""GoRoute\s*\([^)]*?path:\s*'([^']+)'""",
          dotAll: true,
        ).allMatches(text)) {
          routes.add(match.group(1)!);
        }
      }
    } catch (_) {
      return const [];
    }
    return routes.toList()..sort();
  }

  // ---------------------------------------------------------------------------
  // firebase plan (somente plano, sem executar nada)
  // ---------------------------------------------------------------------------

  Future<CliOutcome> _firebase(List<String> args, bool json) async {
    if (args.isEmpty || args.first != 'plan') {
      return _error(
        'firebase',
        json,
        'usage',
        'Usage: flrd firebase plan <path> [--project-id=<id>] '
            '[--region=<region>] [--services=auth,firestore,hosting] [--json]',
      );
    }
    final rest = args.sublist(1);
    final paths = rest.where((a) => !a.startsWith('--')).toList();
    if (paths.length != 1) {
      return _error(
        'firebase plan',
        json,
        'usage',
        'Usage: flrd firebase plan <path> [--json]',
      );
    }
    String? flag(String name) {
      for (final arg in rest) {
        if (arg.startsWith('--$name=')) return arg.substring(name.length + 3);
      }
      return null;
    }

    final path = paths.single;
    if (!Directory(path).existsSync() ||
        !File(p.join(path, 'pubspec.yaml')).existsSync()) {
      return _error(
        'firebase plan',
        json,
        'invalid_path',
        'No pubspec.yaml in $path — not a Flutter/Dart project root.',
      );
    }

    final diagnosis = await _firebaseService.diagnose(path);
    final projectId = flag('project-id') ?? diagnosis.effectiveProjectId;
    if (projectId == null || projectId.isEmpty) {
      return _error(
        'firebase plan',
        json,
        'missing_project_id',
        'No Firebase project id found in the project. '
            'Pass --project-id=<id>.',
      );
    }

    final serviceNames = (flag('services') ?? 'auth,firestore,hosting')
        .split(',')
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    final services = <FirebaseService>{};
    for (final name in serviceNames) {
      final service =
          FirebaseService.values.where((s) => s.name == name).firstOrNull;
      if (service == null) {
        return _error(
          'firebase plan',
          json,
          'invalid_service',
          'Unknown service "$name". Valid: '
              '${FirebaseService.values.map((s) => s.name).join(', ')}.',
        );
      }
      services.add(service);
    }

    final options = FirebaseProvisionOptions(
      projectId: projectId,
      displayName: diagnosis.pubspecName ?? projectId,
      region:
          flag('region') ?? diagnosis.firestoreLocation ?? 'southamerica-east1',
      services: services,
    );
    final errors = _firebaseService.validateOptions(options);
    if (errors.isNotEmpty) {
      return _error(
        'firebase plan',
        json,
        'validation',
        errors.entries.map((e) => '${e.key}: ${e.value}').join('; '),
      );
    }

    // Somente plano: buildPlan não executa nada. Ferramentas não são
    // detectadas aqui (toolsDetected:false), então nenhum passo ganha
    // condição de pulo por ferramenta já instalada.
    final steps = _firebaseService.buildPlan(
      options: options,
      diagnosis: diagnosis,
    );

    final payload = <String, Object?>{
      'schemaVersion': schemaVersion,
      'command': 'firebase plan',
      'ok': true,
      'executed': false,
      'toolsDetected': false,
      'project': {'path': p.absolute(path), 'name': diagnosis.pubspecName},
      'options': {
        'projectId': options.projectId,
        'displayName': options.displayName,
        'region': options.region,
        'platforms': options.platforms.map((e) => e.name).toList()..sort(),
        'services': services.map((e) => e.name).toList()..sort(),
        'dryRunDeploy': options.dryRunDeploy,
      },
      'firebase': _firebaseJson(diagnosis),
      'steps': [
        for (final step in steps)
          {
            'id': step.id,
            'kind': step.kind.name,
            'title': step.title(),
            'description': step.description(),
            'executable': step.executable,
            'arguments': step.arguments,
            'displayCommand': step.displayCommand,
            'consoleUrl': step.consoleUrl,
            'requiresConfirmation': step.requiresConfirmation,
            'requiresBlaze': step.requiresBlaze,
            'skipCondition': step.skipCondition?.call(),
          },
      ],
    };

    if (json) {
      return CliOutcome(exitCode: 0, stdoutText: '${jsonEncode(payload)}\n');
    }
    final lines = <String>[
      'Firebase plan for ${options.projectId} (nothing was executed):',
      for (final step in steps)
        '  [${step.kind.name}] ${step.title()}'
            '${step.requiresBlaze ? ' (requires Blaze)' : ''}'
            '${step.requiresConfirmation ? ' (needs confirmation)' : ''}',
    ];
    return CliOutcome(exitCode: 0, stdoutText: '${lines.join('\n')}\n');
  }

  // ---------------------------------------------------------------------------

  CliOutcome _error(String command, bool json, String code, String message) {
    if (json) {
      return CliOutcome(
        exitCode: 1,
        stdoutText: '${jsonEncode({
              'schemaVersion': schemaVersion,
              'command': command,
              'ok': false,
              'error': {'code': code, 'message': message},
            })}\n',
      );
    }
    return CliOutcome(exitCode: 1, stdoutText: '', stderrText: '$message\n');
  }
}
