import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../../core/localization/app_strings.dart';
import '../models/connected_device.dart';
import '../models/flutter_run_mode.dart';

typedef ProcessRunnerFn = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
});

typedef ProcessStarterFn = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
});

typedef ProcessEnvStarterFn = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
  Map<String, String>? environment,
});

/// Handles detection of connected Android devices, live USB/SDK troubleshooting
/// diagnostics, and `flutter run --machine` sessions with JSON-RPC Hot Reload / Hot Restart.
class AndroidDeviceRunnerService {
  final ProcessRunnerFn _processRunner;
  final ProcessStarterFn? _customProcessStarter;
  final ProcessEnvStarterFn? _customProcessEnvStarter;
  final Map<String, String> Function() _environmentProvider;
  final bool Function(String path) _fileExists;
  final bool Function(String path) _dirExists;
  final String? Function(String path) _readFileSync;
  final bool Function(String path, String content) _writeFileSync;
  final bool Function(String path) _deleteDirectorySync;
  final List<String> Function(String path) _listSubdirectories;
  final bool? _isWindowsOverride;

  Map<String, String>? _cachedMsvcEnv;
  bool _didStopStaleGradleDaemon = false;

  AndroidDeviceRunnerService({
    ProcessRunnerFn? processRunner,
    ProcessStarterFn? processStarter,
    ProcessEnvStarterFn? processEnvStarter,
    Map<String, String> Function()? environmentProvider,
    bool Function(String path)? fileExists,
    bool Function(String path)? dirExists,
    String? Function(String path)? readFileSync,
    bool Function(String path, String content)? writeFileSync,
    bool Function(String path)? deleteDirectorySync,
    List<String> Function(String path)? listSubdirectories,
    bool? isWindowsOverride,
  })  : _processRunner = processRunner ?? _defaultProcessRunner,
        _customProcessStarter = processStarter,
        _customProcessEnvStarter = processEnvStarter,
        _environmentProvider =
            environmentProvider ?? (() => Platform.environment),
        _fileExists = fileExists ?? ((path) => File(path).existsSync()),
        _dirExists = dirExists ?? ((path) => Directory(path).existsSync()),
        _readFileSync = readFileSync ?? _defaultReadFileSync,
        _writeFileSync = writeFileSync ?? _defaultWriteFileSync,
        _deleteDirectorySync =
            deleteDirectorySync ?? _defaultDeleteDirectorySync,
        _listSubdirectories = listSubdirectories ?? _defaultListSubdirectories,
        _isWindowsOverride = isWindowsOverride;

  static bool _defaultWriteFileSync(String path, String content) {
    if (kIsWeb) return false;
    try {
      File(path).writeAsStringSync(content);
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _defaultDeleteDirectorySync(String path) {
    if (kIsWeb) return false;
    try {
      final dir = Directory(path);
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static String? _defaultReadFileSync(String path) {
    if (kIsWeb) return null;
    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      return file.readAsStringSync();
    } catch (_) {
      return null;
    }
  }

  static List<String> _defaultListSubdirectories(String path) {
    if (kIsWeb) return const [];
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) return const [];
      return dir
          .listSync(followLinks: false)
          .whereType<Directory>()
          .map((d) => d.path)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  bool get _isWindows => _isWindowsOverride ?? (!kIsWeb && Platform.isWindows);

  static Future<ProcessResult> _defaultProcessRunner(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = true,
  }) {
    return Process.run(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      runInShell: runInShell,
    );
  }

  static Future<Process> _defaultProcessEnvStarter(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = true,
    Map<String, String>? environment,
  }) {
    return Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      runInShell: runInShell,
      environment: environment,
    );
  }

  /// Queries `flutter devices --machine` and returns supported Android devices,
  /// prioritizing physical hardware phones ahead of emulators.
  Future<List<ConnectedAndroidDevice>> scanAndroidDevices() async {
    if (kIsWeb) return const [];

    final result = await _processRunner(
        'flutter',
        const [
          'devices',
          '--machine',
        ],
        runInShell: _isWindows);

    if (result.exitCode != 0) {
      final err = result.stderr.toString().trim();
      throw ProcessException(
        'flutter',
        const ['devices', '--machine'],
        err.isNotEmpty
            ? err
            : tr(
                'Encerrado com código ${result.exitCode}',
                'Exited with code ${result.exitCode}',
                'Finalizó con código ${result.exitCode}',
              ),
        result.exitCode,
      );
    }

    return parseDevicesOutput(result.stdout.toString());
  }

  /// Scans Android devices and, when none are ready, inspects Windows USB/ADB
  /// interfaces, `adb devices -l`, Android SDK paths, and Java JDK to pinpoint why.
  Future<AndroidConnectionDiagnostic> scanAndroidEnvironment() async {
    if (kIsWeb) {
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.scanError,
        title: tr(
          'Disponível apenas no FLRD Desktop',
          'Available only on FLRD Desktop',
          'Disponible solo en FLRD Desktop',
        ),
        summary: tr(
          'A detecção e depuração USB em aparelhos Android físicos requer o aplicativo Desktop.',
          'USB detection and debugging on physical Android devices require the Desktop app.',
          'La detección y depuración USB en dispositivos Android físicos requieren la aplicación de escritorio.',
        ),
      );
    }

    final List<ConnectedAndroidDevice> devices;
    try {
      devices = await scanAndroidDevices();
    } catch (e) {
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.scanError,
        title: tr(
          'Falha ao consultar dispositivos Flutter',
          'Failed to query Flutter devices',
          'Error al consultar los dispositivos de Flutter',
        ),
        summary: tr(
          'Não foi possível executar `flutter devices --machine`: $e',
          'Could not execute `flutter devices --machine`: $e',
          'No se pudo ejecutar `flutter devices --machine`: $e',
        ),
        steps: [
          tr(
            'Verifique se o Flutter SDK está corretamente instalado e no PATH do sistema.',
            'Verify that the Flutter SDK is properly installed and on the system PATH.',
            'Verifica que el SDK de Flutter esté correctamente instalado y en el PATH del sistema.',
          ),
          tr(
            'Abra o Flutter Doctor para diagnosticar componentes ausentes.',
            'Open Flutter Doctor to diagnose missing components.',
            'Abre Flutter Doctor para diagnosticar los componentes faltantes.',
          ),
        ],
      );
    }

    if (devices.isNotEmpty) {
      return AndroidConnectionDiagnostic(
        devices: devices,
        issueType: AndroidConnectionIssueType.none,
        title: tr(
          '${devices.length} aparelho(s) Android pronto(s)',
          '${devices.length} Android device(s) ready',
          '${devices.length} dispositivo(s) Android listo(s)',
        ),
        summary: tr(
          'Conexão validada pelo Flutter CLI.',
          'Connection validated by Flutter CLI.',
          'Conexión validada por Flutter CLI.',
        ),
        hasJava: true,
      );
    }

    final adbAndSdkFuture = _locateAdbAndSdk();
    final javaFuture = _checkJavaAvailable();
    final usbFuture = _isWindows
        ? _probeWindowsUsbDevices()
        : Future<List<WindowsUsbDeviceInfo>>.value(const []);

    final results = await Future.wait<Object?>([
      adbAndSdkFuture,
      javaFuture,
      usbFuture,
    ]);

    final sdkProbe = results[0]! as ({String? adbPath, String? sdkPath});
    final hasJava = results[1]! as bool;
    final usbDevices = results[2]! as List<WindowsUsbDeviceInfo>;

    final adbDevices = sdkProbe.adbPath != null
        ? await _runAdbDevices(sdkProbe.adbPath!)
        : const <AdbDeviceEntry>[];

    return buildConnectionDiagnostic(
      devices: devices,
      adbPath: sdkProbe.adbPath,
      discoveredSdkPath: sdkProbe.sdkPath,
      hasJava: hasJava,
      adbDevices: adbDevices,
      usbDevices: usbDevices,
      isWindows: _isWindows,
    );
  }

  /// Runs `flutter config --android-sdk <sdkPath>` to bind a discovered SDK path.
  Future<bool> configureFlutterAndroidSdk(String sdkPath) async {
    if (kIsWeb || sdkPath.trim().isEmpty) return false;
    final res = await _processRunner(
        'flutter',
        [
          'config',
          '--android-sdk',
          sdkPath,
        ],
        runInShell: _isWindows);
    return res.exitCode == 0;
  }

  /// Configures Flutter's explicit `--jdk-dir` override so Gradle uses a
  /// compatible JDK (e.g., JDK 17/21) instead of Android Studio's newer JBR.
  Future<bool> configureFlutterJdkDir(String jdkPath) async {
    if (kIsWeb || jdkPath.trim().isEmpty) return false;
    final res = await _processRunner(
        'flutter',
        [
          'config',
          '--jdk-dir',
          jdkPath.trim(),
        ],
        runInShell: _isWindows);
    return res.exitCode == 0;
  }

  String _joinOsPath(String base, String child) {
    final bool usePosix = base.startsWith('/') ||
        (!_isWindows && !RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(base));
    final sep = usePosix ? '/' : '\\';
    final normalizedBase =
        usePosix ? base.replaceAll('\\', '/') : base.replaceAll('/', '\\');
    final normalizedChild =
        usePosix ? child.replaceAll('\\', '/') : child.replaceAll('/', '\\');
    final cleanBase = normalizedBase.endsWith(sep)
        ? normalizedBase.substring(0, normalizedBase.length - 1)
        : normalizedBase;
    final cleanChild = normalizedChild.startsWith(sep)
        ? normalizedChild.substring(1)
        : normalizedChild;
    return '$cleanBase$sep$cleanChild';
  }

  /// Extracts `JAVA_VERSION` from the contents of a JDK `release` file.
  static String? parseJavaReleaseVersion(String? releaseContent) {
    if (releaseContent == null || releaseContent.trim().isEmpty) return null;
    final quoted = RegExp(
      r'JAVA_VERSION\s*=\s*"([^"]+)"',
      caseSensitive: false,
    ).firstMatch(releaseContent);
    if (quoted != null) {
      return quoted.group(1)?.trim();
    }
    final unquoted = RegExp(
      r'JAVA_VERSION\s*=\s*([^\s#]+)',
      caseSensitive: false,
    ).firstMatch(releaseContent);
    return unquoted?.group(1)?.trim();
  }

  /// Parses the Java feature/major version (e.g. `"25.0.4"` -> `25`, `"1.8.0"` -> `8`).
  static int? parseJavaMajorVersion(String? version) {
    if (version == null) return null;
    final trimmed = version.trim();
    if (trimmed.isEmpty) return null;
    final legacy = RegExp(r'^1\.(\d+)').firstMatch(trimmed);
    if (legacy != null) {
      return int.tryParse(legacy.group(1)!);
    }
    final modern = RegExp(r'^(\d+)').firstMatch(trimmed);
    if (modern != null) {
      return int.tryParse(modern.group(1)!);
    }
    return null;
  }

  /// Extracts Gradle version (e.g. `8.14`) from `gradle-wrapper.properties`.
  static String? extractGradleWrapperVersion(String? content) {
    if (content == null || content.isEmpty) return null;
    final match = RegExp(r'gradle-(\d+\.\d+(?:\.\d+)?)(?:-[a-zA-Z0-9]+)?\.zip')
        .firstMatch(content);
    return match?.group(1);
  }

  static List<int> _parseNumericSegments(String version) {
    return version
        .split(RegExp(r'[^0-9]+'))
        .where((s) => s.isNotEmpty)
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
  }

  static int _compareVersions(String a, String b) {
    final segA = _parseNumericSegments(a);
    final segB = _parseNumericSegments(b);
    final maxLen = segA.length > segB.length ? segA.length : segB.length;
    for (var i = 0; i < maxLen; i++) {
      final va = i < segA.length ? segA[i] : 0;
      final vb = i < segB.length ? segB[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  /// Checks whether [javaMajor] is supported by [gradleVersion] for Flutter builds.
  static bool isJavaCompatibleWithGradle({
    required int javaMajor,
    required String gradleVersion,
  }) {
    if (javaMajor < 17) return false;
    final minGradleByJava = <int, String>{
      17: '7.3',
      18: '7.5',
      19: '7.6',
      20: '8.3',
      21: '8.5',
      22: '8.8',
      23: '8.10',
      24: '8.14',
      25: '9.1',
    };
    final minGradle =
        minGradleByJava[javaMajor] ?? (javaMajor > 25 ? '9.1' : '7.3');
    return _compareVersions(gradleVersion, minGradle) >= 0;
  }

  JavaJdkInfo? _inspectJdkDirectory(String rawPath, {required String source}) {
    var clean = rawPath.trim();
    if (clean.isEmpty) return null;
    while (clean.length > 3 && (clean.endsWith('\\') || clean.endsWith('/'))) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (!_dirExists(clean)) return null;

    var homePath = clean;
    var releaseContent = _readFileSync(_joinOsPath(homePath, 'release'));
    if (releaseContent == null && !_isWindows) {
      final macHome = _joinOsPath(_joinOsPath(clean, 'Contents'), 'Home');
      if (_dirExists(macHome)) {
        homePath = macHome;
        releaseContent = _readFileSync(_joinOsPath(homePath, 'release'));
      }
    }

    final version = parseJavaReleaseVersion(releaseContent);
    final major = parseJavaMajorVersion(version);
    if (version == null || major == null) return null;

    final javaExe = _joinOsPath(
      _joinOsPath(homePath, 'bin'),
      _isWindows ? 'java.exe' : 'java',
    );
    if (!_fileExists(javaExe)) return null;

    return JavaJdkInfo(
      path: homePath,
      version: version,
      majorVersion: major,
      source: source,
    );
  }

  /// Discovers locally installed compatible LTS JDKs (17..21) ordered by preference.
  Future<List<JavaJdkInfo>> discoverCompatibleJdks() async {
    if (kIsWeb) return const [];
    final env = _environmentProvider();
    final found = <JavaJdkInfo>[];
    final seenPaths = <String>{};

    void tryAdd(String? candidatePath, String source) {
      if (candidatePath == null || candidatePath.trim().isEmpty) return;
      final info = _inspectJdkDirectory(candidatePath, source: source);
      if (info == null || !info.isLtsCompatible) return;
      final key = _isWindows ? info.path.toLowerCase() : info.path;
      if (seenPaths.add(key)) {
        found.add(info);
      }
    }

    tryAdd(env['JAVA_HOME'], 'JAVA_HOME');
    tryAdd(env['JDK_HOME'], 'JDK_HOME');

    if (_isWindows) {
      final roots = <String>[
        env['ProgramFiles'] ?? r'C:\Program Files',
        env['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)',
        if ((env['LOCALAPPDATA'] ?? '').isNotEmpty)
          _joinOsPath(env['LOCALAPPDATA']!, 'Programs'),
      ];
      const windowsVendors = <({String folder, String label})>[
        (folder: 'Eclipse Adoptium', label: 'Eclipse Adoptium'),
        (folder: 'Java', label: 'Oracle / OpenJDK'),
        (folder: 'Microsoft', label: 'Microsoft OpenJDK'),
        (folder: 'Zulu', label: 'Azul Zulu'),
        (folder: 'BellSoft', label: 'BellSoft Liberica'),
        (folder: 'Amazon Corretto', label: 'Amazon Corretto'),
        (folder: 'Semeru', label: 'IBM Semeru'),
      ];
      for (final root in roots) {
        for (final vendor in windowsVendors) {
          final vendorDir = _joinOsPath(root, vendor.folder);
          if (!_dirExists(vendorDir)) continue;
          tryAdd(vendorDir, vendor.label);
          for (final subDir in _listSubdirectories(vendorDir)) {
            tryAdd(subDir, vendor.label);
          }
        }
      }
    } else {
      final home = env['HOME'] ?? '';
      final systemJvmLabel = tr(
        'JVM do Sistema',
        'System JVM',
        'JVM del Sistema',
      );
      final unixContainers = <({String path, String label})>[
        (path: '/Library/Java/JavaVirtualMachines', label: systemJvmLabel),
        (path: '/usr/lib/jvm', label: systemJvmLabel),
        if (home.isNotEmpty)
          (path: _joinOsPath(home, '.sdkman/candidates/java'), label: 'SDKMAN'),
      ];
      for (final container in unixContainers) {
        if (!_dirExists(container.path)) continue;
        for (final subDir in _listSubdirectories(container.path)) {
          tryAdd(subDir, container.label);
        }
      }
    }

    found.sort((a, b) {
      final aHome = a.source == 'JAVA_HOME' ? 0 : 1;
      final bHome = b.source == 'JAVA_HOME' ? 0 : 1;
      if (aHome != bHome) return aHome.compareTo(bHome);

      final aIs17 = a.majorVersion == 17 ? 0 : 1;
      final bIs17 = b.majorVersion == 17 ? 0 : 1;
      if (aIs17 != bIs17) return aIs17.compareTo(bIs17);

      final majorCmp = b.majorVersion.compareTo(a.majorVersion);
      if (majorCmp != 0) return majorCmp;

      return _compareVersions(b.version, a.version);
    });

    return found;
  }

  /// Classifies captured Flutter/Gradle/CMake/ADB/Android runtime logs into an
  /// actionable [AndroidBuildDiagnostic], or returns `null` if no known pattern matches.
  AndroidBuildDiagnostic? classifyBuildFailureLogs(
    List<String> logLines, {
    List<JavaJdkInfo> availableCompatibleJdks = const [],
    String? projectGradleVersion,
    String? projectPackageName,
    String? detectedNinjaPath,
    String? detectedMsvcCompilerPath,
    bool hasMsvcLibs = false,
    bool hasAppCMakeLists = false,
  }) {
    if (logLines.isEmpty) return null;
    final joined = logLines.join('\n');
    final lower = joined.toLowerCase();

    final isJavaGradleMismatch = lower.contains(
          'gradle build failed due to java/gradle incompatibility',
        ) ||
        (lower.contains('the java version used for the build is') &&
            lower.contains('incompatible with gradle')) ||
        lower.contains('unsupported class file major version') ||
        (lower.contains('could not open cp_init generic class cache') &&
            lower.contains('semantic analysis'));

    if (isJavaGradleMismatch) {
      final javaMatch = RegExp(
        r'The Java version used for the build is\s+([0-9][0-9._+-]*)',
        caseSensitive: false,
      ).firstMatch(joined);
      final detectedJava = javaMatch?.group(1);

      final gradleMatch = RegExp(
        r'incompatible with Gradle\s+([0-9]+(?:\.[0-9]+)*)',
        caseSensitive: false,
      ).firstMatch(joined);
      final detectedGradle = gradleMatch?.group(1) ?? projectGradleVersion;

      final preferredJdk = availableCompatibleJdks.isNotEmpty
          ? availableCompatibleJdks.first
          : null;

      final javaLabel =
          detectedJava ?? tr('incompatível', 'incompatible', 'incompatible');
      final gradleLabel = detectedGradle ?? tr('atual', 'current', 'actual');

      if (preferredJdk != null) {
        return AndroidBuildDiagnostic(
          issueType: AndroidBuildIssueType.javaGradleIncompatibility,
          title: tr(
            'Java $javaLabel conflita com o Gradle $gradleLabel',
            'Java $javaLabel conflicts with Gradle $gradleLabel',
            'Java $javaLabel entra en conflicto con Gradle $gradleLabel',
          ),
          explanation: tr(
            'O Flutter usou o Java $javaLabel (geralmente o JBR atualizado do Android Studio), '
                'mas o Gradle $gradleLabel deste projeto não suporta essa versão. '
                'Apenas subir o Gradle para 9.1+ costuma quebrar projetos com AGP 8.x. '
                'Encontramos o JDK ${preferredJdk.version} (${preferredJdk.source}) no seu PC — '
                'aplique-o no Flutter em 1 clique e tente rodar novamente.',
            'Flutter used Java $javaLabel (usually the updated Android Studio JBR), '
                'but this project\'s Gradle $gradleLabel does not support that version. '
                'Simply bumping Gradle to 9.1+ often breaks AGP 8.x projects. '
                'We found JDK ${preferredJdk.version} (${preferredJdk.source}) on your machine — '
                'apply it to Flutter in 1 click and try running again.',
            'Flutter usó Java $javaLabel (normalmente el JBR actualizado de Android Studio), '
                'pero Gradle $gradleLabel de este proyecto no soporta esa versión. '
                'Solo actualizar Gradle a 9.1+ suele romper proyectos con AGP 8.x. '
                'Encontramos JDK ${preferredJdk.version} (${preferredJdk.source}) en tu equipo — '
                'aplícalo en Flutter en 1 clic e intenta ejecutar de nuevo.',
          ),
          detectedJavaVersion: detectedJava,
          gradleVersion: detectedGradle,
          compatibleJdk: preferredJdk,
          suggestedTerminalCommand:
              'flutter config --jdk-dir="${preferredJdk.path}"',
          relevantLogLines: _extractRelevantLogWindow(
            logLines,
            RegExp(r'java|gradle|unsupported class file', caseSensitive: false),
          ),
          steps: [
            tr(
              'Encontrado JDK ${preferredJdk.version} (${preferredJdk.source}) em ${preferredJdk.path}.',
              'Found JDK ${preferredJdk.version} (${preferredJdk.source}) at ${preferredJdk.path}.',
              'Se encontró JDK ${preferredJdk.version} (${preferredJdk.source}) en ${preferredJdk.path}.',
            ),
            tr(
              'Clique em "Aplicar JDK ${preferredJdk.majorVersion} no Flutter e Rodar" para configurar `flutter config --jdk-dir` automaticamente.',
              'Click "Apply JDK ${preferredJdk.majorVersion} to Flutter & Run" to configure `flutter config --jdk-dir` automatically.',
              'Haz clic en "Aplicar JDK ${preferredJdk.majorVersion} en Flutter y Ejecutar" para configurar `flutter config --jdk-dir` automáticamente.',
            ),
            tr(
              'Não é preciso alterar `gradle-wrapper.properties` nem quebrar o AGP 8.x do projeto.',
              'There is no need to edit `gradle-wrapper.properties` or break the project\'s AGP 8.x setup.',
              'No hace falta modificar `gradle-wrapper.properties` ni romper la configuración AGP 8.x del proyecto.',
            ),
          ],
        );
      }

      final installCmd = _isWindows
          ? 'winget install -e --id EclipseAdoptium.Temurin.17.JDK'
          : 'brew install --cask temurin@17';

      return AndroidBuildDiagnostic(
        issueType: AndroidBuildIssueType.javaGradleIncompatibility,
        title: tr(
          'Java $javaLabel conflita com o Gradle $gradleLabel',
          'Java $javaLabel conflicts with Gradle $gradleLabel',
          'Java $javaLabel entra en conflicto con Gradle $gradleLabel',
        ),
        explanation: tr(
          'O Flutter usou o Java $javaLabel (geralmente o JBR embutido no Android Studio atualizado), '
              'mas o Gradle $gradleLabel do projeto não suporta essa versão e nenhum JDK 17/21 compatível '
              'foi encontrado automaticamente. Apenas subir o Gradle para 9.1+ quebra projetos com AGP 8.x.',
          'Flutter used Java $javaLabel (usually the JBR bundled with updated Android Studio), '
              'but this project\'s Gradle $gradleLabel does not support that version and no compatible JDK 17/21 '
              'was found automatically. Simply bumping Gradle to 9.1+ breaks AGP 8.x projects.',
          'Flutter usó Java $javaLabel (normalmente el JBR integrado en Android Studio actualizado), '
              'pero Gradle $gradleLabel del proyecto no soporta esa versión y no se encontró automáticamente ningún JDK 17/21 '
              'compatible. Solo subir Gradle a 9.1+ rompe proyectos con AGP 8.x.',
        ),
        detectedJavaVersion: detectedJava,
        gradleVersion: detectedGradle,
        suggestedTerminalCommand: installCmd,
        externalHelpUrl: 'https://adoptium.net/temurin/releases/?version=17',
        relevantLogLines: _extractRelevantLogWindow(
          logLines,
          RegExp(r'java|gradle|unsupported class file', caseSensitive: false),
        ),
        steps: [
          tr(
            'Instale o Eclipse Temurin JDK 17 LTS pelo terminal (`$installCmd`) ou pelo botão de download.',
            'Install Eclipse Temurin JDK 17 LTS via terminal (`$installCmd`) or using the download button.',
            'Instala Eclipse Temurin JDK 17 LTS desde la terminal (`$installCmd`) o con el botón de descarga.',
          ),
          tr(
            'Depois de instalar, clique em "Detectar Celular" / "Rodar" ou configure `flutter config --jdk-dir="<caminho-jdk-17>"`.',
            'After installing, click "Detect Device" / "Run" or configure `flutter config --jdk-dir="<jdk-17-path>"`.',
            'Después de instalar, haz clic en "Detectar Dispositivo" / "Ejecutar" o configura `flutter config --jdk-dir="<ruta-jdk-17>"`.',
          ),
        ],
      );
    }

    final isMsvcEnvMissing = lower.contains('cmake_mt-notfound') ||
        lower.contains('lnk1181') ||
        lower.contains('lnk1104') ||
        lower.contains("'kernel32.lib'") ||
        lower.contains("'libcmt.lib'") ||
        (lower.contains('cl.exe') &&
            (lower.contains('is not able to compile a simple test program') ||
                lower.contains('detecting c compiler abi info - failed')));

    if (isMsvcEnvMissing) {
      final relevant = _extractRelevantLogWindow(
        logLines,
        RegExp(
          r'cmake_mt-notfound|lnk1181|lnk1104|kernel32\.lib|libcmt\.lib|cl\.exe',
          caseSensitive: false,
        ),
      );
      if (detectedMsvcCompilerPath != null && hasMsvcLibs) {
        return AndroidBuildDiagnostic(
          issueType: AndroidBuildIssueType.cmakeMsvcEnvironmentMissing,
          title: tr(
            'Ambiente MSVC / Windows SDK (LIB / mt.exe) não carregado no Gradle',
            'MSVC / Windows SDK environment (LIB / mt.exe) not loaded in Gradle',
            'Entorno MSVC / Windows SDK (LIB / mt.exe) no cargado en Gradle',
          ),
          explanation: tr(
            'O CMake já encontrou o compilador MSVC (cl.exe), mas o Gradle Daemon em segundo plano '
                'ou o cache `.cxx` estava sem `LIB` (`kernel32.lib`, `LIBCMT.lib`) e sem as ferramentas do Windows SDK (`mt.exe`, `rc.exe`). '
                'Clique abaixo para encerrar o Gradle Daemon antigo, limpar o cache `.cxx` e relançar com o `vcvars64.bat` carregado.',
            'CMake already found the MSVC compiler (cl.exe), but the background Gradle Daemon '
                'or `.cxx` cache was missing `LIB` (`kernel32.lib`, `LIBCMT.lib`) and Windows SDK tools (`mt.exe`, `rc.exe`). '
                'Click below to stop the stale Gradle Daemon, clear `.cxx` cache, and relaunch with `vcvars64.bat` loaded.',
            'CMake ya encontró el compilador MSVC (cl.exe), pero el Gradle Daemon en segundo plano '
                'o la caché `.cxx` no tenía `LIB` (`kernel32.lib`, `LIBCMT.lib`) ni las herramientas del Windows SDK (`mt.exe`, `rc.exe`). '
                'Haz clic abajo para detener el Gradle Daemon antiguo, limpiar la caché `.cxx` y relanzar con `vcvars64.bat` cargado.',
          ),
          detectedToolPath: detectedMsvcCompilerPath,
          canClearCxxCache: true,
          relevantLogLines: relevant,
          steps: [
            tr(
              'Script MSVC detectado: $detectedMsvcCompilerPath',
              'Detected MSVC script: $detectedMsvcCompilerPath',
              'Script MSVC detectado: $detectedMsvcCompilerPath',
            ),
            tr(
              'Clique em "Reiniciar Gradle Daemon, Limpar .cxx e Rodar" para aplicar INCLUDE, LIB e Windows SDK.',
              'Click "Restart Gradle Daemon, Clear .cxx & Run" to apply INCLUDE, LIB, and Windows SDK.',
              'Haz clic en "Reiniciar Gradle Daemon, Limpiar .cxx y Ejecutar" para aplicar INCLUDE, LIB y Windows SDK.',
            ),
          ],
        );
      }

      final vsBuildToolsCmd = _isWindows
          ? 'winget install -e --id Microsoft.VisualStudio.2022.BuildTools --override "--quiet --wait --norestart --nocache --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"'
          : 'xcode-select --install';
      return AndroidBuildDiagnostic(
        issueType: AndroidBuildIssueType.cmakeMsvcEnvironmentMissing,
        title: tr(
          'Windows SDK (kernel32.lib / mt.exe) ausente no Visual Studio C++',
          'Windows SDK (kernel32.lib / mt.exe) missing in Visual Studio C++',
          'Windows SDK (kernel32.lib / mt.exe) ausente en Visual Studio C++',
        ),
        explanation: tr(
          'O CMake encontrou o compilador MSVC (cl.exe), mas não encontrou as bibliotecas/ferramentas do Windows 10/11 SDK '
              '(`kernel32.lib`, `LIBCMT.lib`, `mt.exe`). Certifique-se de que o componente "Windows 10/11 SDK" esteja marcado no Visual Studio Build Tools.',
          'CMake found the MSVC compiler (cl.exe), but could not find the Windows 10/11 SDK libraries/tools '
              '(`kernel32.lib`, `LIBCMT.lib`, `mt.exe`). Make sure the "Windows 10/11 SDK" component is selected in Visual Studio Build Tools.',
          'CMake encontró el compilador MSVC (cl.exe), pero no halló las bibliotecas/herramientas de Windows 10/11 SDK '
              '(`kernel32.lib`, `LIBCMT.lib`, `mt.exe`). Asegúrate de que el componente "Windows 10/11 SDK" esté marcado en Visual Studio Build Tools.',
        ),
        detectedToolPath: detectedMsvcCompilerPath,
        suggestedTerminalCommand: vsBuildToolsCmd,
        externalHelpUrl:
            'https://visualstudio.microsoft.com/visual-cpp-build-tools/',
        relevantLogLines: relevant,
        steps: [
          tr(
            'Instale ou repare o Visual Studio Build Tools com `--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended`.',
            'Install or repair Visual Studio Build Tools with `--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended`.',
            'Instala o repara Visual Studio Build Tools con `--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended`.',
          ),
          tr(
            'Depois de instalar, limpe `android/app/.cxx` e rode `gradlew --stop` antes de relançar.',
            'After installing, clear `android/app/.cxx` and run `gradlew --stop` before relaunching.',
            'Después de instalar, limpia `android/app/.cxx` y ejecuta `gradlew --stop` antes de relanzar.',
          ),
        ],
      );
    }

    final isCmakeHostCompilerMismatch = ((lower
                    .contains('unable to find library -lkernel32') ||
                lower.contains('unable to find library -lmingw32')) &&
            (lower.contains('clang') ||
                lower.contains('lld') ||
                lower.contains('cmaketestccompiler'))) ||
        (lower.contains('host-toolchain.cmake') &&
            !lower.contains('cl.exe') &&
            lower.contains('is not able to compile a simple test program')) ||
        lower.contains('host compiler not found') ||
        lower.contains('vulkan_glslc_executable-notfound');

    if (isCmakeHostCompilerMismatch) {
      final relevant = _extractRelevantLogWindow(
        logLines,
        RegExp(
          r'lkernel32|lmingw32|host-toolchain|host compiler|vulkan_glslc|vulkan-shaders-gen',
          caseSensitive: false,
        ),
      );
      if (detectedMsvcCompilerPath != null && hasAppCMakeLists) {
        return AndroidBuildDiagnostic(
          issueType: AndroidBuildIssueType.cmakeHostCompilerMismatch,
          title: tr(
            'CMake usou clang.exe do Android NDK para ferramenta do Windows',
            'CMake used Android NDK clang.exe for a Windows host tool',
            'CMake usó clang.exe de Android NDK para una herramienta de Windows',
          ),
          explanation: tr(
            'Ao compilar módulo nativo C++/Vulkan (ex.: ggml-vulkan / vulkan-shaders-gen), o CMake do Android '
                'escolheu o clang.exe do NDK no lugar do MSVC (cl.exe) porque o NDK injeta o prefixo dele antes do PATH. '
                'Encontramos o MSVC (cl.exe) instalado no seu PC — clique abaixo para configurar o host MSVC + glslc '
                'no CMakeLists.txt, limpar o cache .cxx e relançar.',
            'When building a native C++/Vulkan module (e.g. ggml-vulkan / vulkan-shaders-gen), Android CMake '
                'picked NDK clang.exe instead of MSVC (cl.exe) because the NDK prepends its prefix ahead of PATH. '
                'We found MSVC (cl.exe) installed on your PC — click below to configure MSVC host + glslc '
                'in CMakeLists.txt, clear the .cxx cache, and relaunch.',
            'Al compilar un módulo nativo C++/Vulkan (ej.: ggml-vulkan / vulkan-shaders-gen), CMake de Android '
                'eligió clang.exe del NDK en lugar de MSVC (cl.exe) porque el NDK inyecta su prefijo antes del PATH. '
                'Encontramos MSVC (cl.exe) instalado en tu PC — haz clic abajo para configurar el host MSVC + glslc '
                'en CMakeLists.txt, limpiar la caché .cxx y relanzar.',
          ),
          detectedToolPath: detectedMsvcCompilerPath,
          canClearCxxCache: true,
          canFixCmakeHostToolchain: true,
          relevantLogLines: relevant,
          steps: [
            tr(
              'Compilador MSVC detectado em: $detectedMsvcCompilerPath',
              'MSVC compiler detected at: $detectedMsvcCompilerPath',
              'Compilador MSVC detectado en: $detectedMsvcCompilerPath',
            ),
            tr(
              'Clique em "Aplicar Fix Host MSVC/Vulkan no CMake e Rodar" para configurar HOST_C_COMPILER / glslc e limpar android/app/.cxx.',
              'Click "Apply MSVC/Vulkan CMake Host Fix & Run" to configure HOST_C_COMPILER / glslc and clear android/app/.cxx.',
              'Haz clic en "Aplicar Corrección de Host MSVC/Vulkan en CMake y Ejecutar" para configurar HOST_C_COMPILER / glslc y limpiar android/app/.cxx.',
            ),
          ],
        );
      }

      if (detectedMsvcCompilerPath != null) {
        return AndroidBuildDiagnostic(
          issueType: AndroidBuildIssueType.cmakeHostCompilerMismatch,
          title: tr(
            'Submódulo C++/Vulkan falhou ao compilar executável no host',
            'C++/Vulkan submodule failed to compile host executable',
            'El submódulo C++/Vulkan falló al compilar el ejecutable en el host',
          ),
          explanation: tr(
            'O sub-build do plugin nativo (vulkan-shaders-gen) usou o clang do Android NDK para gerar um .exe Windows '
                'e falhou no link de kernel32, ou o cache .cxx ficou desatualizado. O MSVC foi encontrado no PC.',
            'The native plugin sub-build (vulkan-shaders-gen) used Android NDK clang to build a Windows .exe '
                'and failed linking kernel32, or the .cxx cache became stale. MSVC was found on this PC.',
            'La subcompilación del plugin nativo (vulkan-shaders-gen) usó clang de Android NDK para generar un .exe de Windows '
                'y falló al enlazar kernel32, o la caché .cxx quedó desactualizada. Se encontró MSVC en el PC.',
          ),
          detectedToolPath: detectedMsvcCompilerPath,
          canClearCxxCache: true,
          relevantLogLines: relevant,
          steps: [
            tr(
              'Clique em "Limpar Cache .cxx e Rodar" para reconstruir com o ambiente Visual Studio C++ ativo.',
              'Click "Clear .cxx Cache & Run" to rebuild with the Visual Studio C++ environment active.',
              'Haz clic en "Limpiar Caché .cxx y Ejecutar" para recompilar con el entorno de Visual Studio C++ activo.',
            ),
            tr(
              'Se o erro persistir dentro de um plugin CMake próprio, defina HOST_C_COMPILER e HOST_CXX_COMPILER com o cl.exe antes de add_subdirectory().',
              'If the error persists inside a custom CMake plugin, set HOST_C_COMPILER and HOST_CXX_COMPILER to cl.exe before add_subdirectory().',
              'Si el error persiste dentro de un plugin CMake propio, define HOST_C_COMPILER y HOST_CXX_COMPILER con cl.exe antes de add_subdirectory().',
            ),
          ],
        );
      }

      final vsBuildToolsCmd = _isWindows
          ? 'winget install -e --id Microsoft.VisualStudio.2022.BuildTools --override "--quiet --wait --norestart --nocache --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"'
          : 'xcode-select --install';
      return AndroidBuildDiagnostic(
        issueType: AndroidBuildIssueType.cmakeHostCompilerMismatch,
        title: tr(
          'Compilador C++ do Windows (MSVC Build Tools) ausente',
          'Windows C++ compiler (MSVC Build Tools) missing',
          'Compilador C++ de Windows (MSVC Build Tools) ausente',
        ),
        explanation: tr(
          'Este projeto compila um gerador nativo para Windows durante o build Android (ex.: ggml-vulkan / vulkan-shaders-gen), '
              'mas não encontrou o compilador MSVC (cl.exe) e acabou tentando usar o clang.exe do Android NDK.',
          'This project builds a native Windows generator during the Android build (e.g. ggml-vulkan / vulkan-shaders-gen), '
              'but could not find the MSVC compiler (cl.exe) and fell back to Android NDK clang.exe.',
          'Este proyecto compila un generador nativo de Windows durante el build de Android (ej.: ggml-vulkan / vulkan-shaders-gen), '
              'pero no encontró el compilador MSVC (cl.exe) y terminó intentando usar clang.exe de Android NDK.',
        ),
        suggestedTerminalCommand: vsBuildToolsCmd,
        externalHelpUrl:
            'https://visualstudio.microsoft.com/visual-cpp-build-tools/',
        relevantLogLines: relevant,
        steps: [
          tr(
            'Instale o "Desktop development with C++" (Visual Studio Build Tools) pelo botão ou terminal.',
            'Install "Desktop development with C++" (Visual Studio Build Tools) using the button or terminal.',
            'Instala "Desarrollo para el escritorio con C++" (Visual Studio Build Tools) con el botón o la terminal.',
          ),
          tr(
            'Depois de instalar, limpe `android/app/.cxx` e execute novamente no FLRD.',
            'After installing, clear `android/app/.cxx` and run again in FLRD.',
            'Después de instalar, limpia `android/app/.cxx` y ejecuta de nuevo en FLRD.',
          ),
        ],
      );
    }

    final isNinjaMissing = (lower.contains(
              'cmake was unable to find a build program corresponding to',
            ) &&
            lower.contains('ninja')) ||
        lower.contains('cmake_make_program is not set');

    if (isNinjaMissing) {
      final relevant = _extractRelevantLogWindow(
        logLines,
        RegExp(r'ninja|cmake_make_program', caseSensitive: false),
      );
      if (detectedNinjaPath != null) {
        return AndroidBuildDiagnostic(
          issueType: AndroidBuildIssueType.cmakeBuildToolMissing,
          title: tr(
            'Ninja já existe no PC, mas o cache CMake / PATH estava antigo',
            'Ninja is already installed, but CMake cache / PATH was stale',
            'Ninja ya existe en el PC, pero la caché de CMake / PATH estaba desactualizada',
          ),
          explanation: tr(
            'Encontramos o executável Ninja em "$detectedNinjaPath". '
                'O build anterior falhou porque a janela foi aberta antes da instalação do Ninja ou o cache `android/app/.cxx` guardou a falha antiga. '
                'Clique abaixo para limpar o cache .cxx e relançar já com o Ninja e o MSVC no ambiente.',
            'We found the Ninja executable at "$detectedNinjaPath". '
                'The previous build failed because the window was opened before Ninja was installed or `android/app/.cxx` cached the old failure. '
                'Click below to clear the .cxx cache and relaunch with Ninja and MSVC in the environment.',
            'Encontramos el ejecutable Ninja en "$detectedNinjaPath". '
                'La compilación anterior falló porque la ventana se abrió antes de instalar Ninja o la caché `android/app/.cxx` guardó el fallo anterior. '
                'Haz clic abajo para limpiar la caché .cxx y relanzar con Ninja y MSVC en el entorno.',
          ),
          detectedToolPath: detectedNinjaPath,
          canClearCxxCache: true,
          relevantLogLines: relevant,
          steps: [
            tr(
              'Ninja detectado em: $detectedNinjaPath',
              'Ninja detected at: $detectedNinjaPath',
              'Ninja detectado en: $detectedNinjaPath',
            ),
            tr(
              'Clique em "Limpar Cache .cxx e Rodar com Ninja" para atualizar automaticamente sem reiniciar o FLRD.',
              'Click "Clear .cxx Cache & Run with Ninja" to refresh automatically without restarting FLRD.',
              'Haz clic en "Limpiar Caché .cxx y Ejecutar con Ninja" para actualizar automáticamente sin reiniciar FLRD.',
            ),
          ],
        );
      }

      final ninjaCmd = _isWindows
          ? 'winget install -e --id Ninja-build.Ninja'
          : 'brew install ninja';
      return AndroidBuildDiagnostic(
        issueType: AndroidBuildIssueType.cmakeBuildToolMissing,
        title: tr(
          'CMake não encontrou o executável "Ninja"',
          'CMake could not find the "Ninja" executable',
          'CMake no encontró el ejecutable "Ninja"',
        ),
        explanation: tr(
          'O Gradle e o Java compilaram normalmente, mas este projeto possui módulos nativos C/C++ (CMake ExternalProject) '
              'que exigem a ferramenta "Ninja" disponível no PATH do sistema (CMAKE_MAKE_PROGRAM não definido).',
          'Gradle and Java compiled normally, but this project has native C/C++ modules (CMake ExternalProject) '
              'that require the "Ninja" build tool on the system PATH (CMAKE_MAKE_PROGRAM is not set).',
          'Gradle y Java compilaron normalmente, pero este proyecto tiene módulos nativos C/C++ (CMake ExternalProject) '
              'que requieren la herramienta "Ninja" disponible en el PATH del sistema (CMAKE_MAKE_PROGRAM no definido).',
        ),
        suggestedTerminalCommand: ninjaCmd,
        externalHelpUrl: 'https://ninja-build.org/',
        relevantLogLines: relevant,
        steps: [
          tr(
            'Instale o Ninja pelo terminal (`$ninjaCmd`) usando o botão abaixo.',
            'Install Ninja via terminal (`$ninjaCmd`) using the button below.',
            'Instala Ninja desde la terminal (`$ninjaCmd`) usando el botón de abajo.',
          ),
          tr(
            'Assim que terminar, clique em "Rodar" novamente — o FLRD recarrega o PATH do registro automaticamente.',
            'Once finished, click "Run" again — FLRD automatically reloads the registry PATH.',
            'Cuando termine, haz clic en "Ejecutar" de nuevo — FLRD recarga automáticamente el PATH del registro.',
          ),
        ],
      );
    }

    final isSdkLicenseOrComponent = lower.contains('licenses not accepted') ||
        lower.contains('you have not accepted the license agreements') ||
        lower.contains('cmdline-tools component is missing') ||
        lower.contains('failed to install the following android sdk packages');

    if (isSdkLicenseOrComponent) {
      return AndroidBuildDiagnostic(
        issueType: AndroidBuildIssueType.androidSdkLicenseOrComponentMissing,
        title: tr(
          'Licenças ou componentes do Android SDK pendentes',
          'Pending Android SDK licenses or components',
          'Licencias o componentes pendientes del Android SDK',
        ),
        explanation: tr(
          'O build falhou porque há licenças do Android SDK não aceitas ou o pacote `cmdline-tools` está ausente.',
          'The build failed because Android SDK licenses have not been accepted or the `cmdline-tools` package is missing.',
          'La compilación falló porque hay licencias del Android SDK sin aceptar o falta el paquete `cmdline-tools`.',
        ),
        suggestedTerminalCommand: 'flutter doctor --android-licenses',
        relevantLogLines: _extractRelevantLogWindow(
          logLines,
          RegExp(
            r'licenses|cmdline-tools|android sdk packages',
            caseSensitive: false,
          ),
        ),
        steps: [
          tr(
            'Execute `flutter doctor --android-licenses` no terminal interativo e confirme com `y`.',
            'Run `flutter doctor --android-licenses` in the interactive terminal and confirm with `y`.',
            'Ejecuta `flutter doctor --android-licenses` en la terminal interactiva y confirma con `y`.',
          ),
          tr(
            'Se faltar `cmdline-tools`, abra o Android Studio > SDK Manager > SDK Tools e marque "Android SDK Command-line Tools".',
            'If `cmdline-tools` is missing, open Android Studio > SDK Manager > SDK Tools and check "Android SDK Command-line Tools".',
            'Si falta `cmdline-tools`, abre Android Studio > SDK Manager > SDK Tools y marca "Android SDK Command-line Tools".',
          ),
        ],
      );
    }

    // --- Runtime & Install/ADB diagnostics ---

    final adrenoDiag = _classifyVulkanAdrenoPipelineCrash(
      logLines,
      joined,
      lower,
    );
    if (adrenoDiag != null) return adrenoDiag;

    final oomDiag = _classifyAndroidOutOfMemory(logLines, joined, lower);
    if (oomDiag != null) return oomDiag;

    final nativeDiag = _classifyNativeCrashSigsegvOrSigabrt(
      logLines,
      joined,
      lower,
    );
    if (nativeDiag != null) return nativeDiag;

    final installDiag = _classifyAndroidInstallFailed(logLines, joined);
    if (installDiag != null) return installDiag;

    final adbDisconnectDiag = _classifyAdbDeviceDisconnected(
      logLines,
      joined,
      lower,
    );
    if (adbDisconnectDiag != null) return adbDisconnectDiag;

    final dartDiag = _classifyDartRuntimeException(
      logLines,
      joined,
      lower,
      projectPackageName: projectPackageName,
    );
    if (dartDiag != null) return dartDiag;

    final compileDiag = _classifyDartCompileError(
      logLines,
      joined,
      lower,
      projectPackageName: projectPackageName,
    );
    if (compileDiag != null) return compileDiag;

    final compileSdkDiag = _classifyAndroidCompileSdkTooLow(
      logLines,
      joined,
      lower,
    );
    if (compileSdkDiag != null) return compileSdkDiag;

    return null;
  }

  static List<String> _extractRelevantLogWindow(
    List<String> logLines,
    RegExp anchorPattern, {
    int contextBefore = 3,
    int contextAfter = 14,
    int maxLines = 45,
  }) {
    if (logLines.isEmpty) return const [];
    final matchedIndices = <int>[];
    for (var i = 0; i < logLines.length; i++) {
      if (anchorPattern.hasMatch(logLines[i])) {
        matchedIndices.add(i);
      }
    }
    if (matchedIndices.isEmpty) {
      final start = logLines.length > maxLines ? logLines.length - maxLines : 0;
      return logLines.sublist(start);
    }
    final first = matchedIndices.first;
    final last = matchedIndices.last;
    final start = (first - contextBefore).clamp(0, logLines.length - 1);
    final end = (last + contextAfter + 1).clamp(start + 1, logLines.length);
    final slice = logLines.sublist(start, end);
    if (slice.length <= maxLines) return slice;
    return slice.sublist(slice.length - maxLines);
  }

  static ({
    String? signalLabel,
    String? faultCause,
    String? faultAddr,
    String? primaryLib,
    String? appLib,
    String? primarySymbol,
    String? appSymbol,
    String? javaCaller,
    String? stackChain,
  }) _extractNativeCrashDetails(List<String> logLines) {
    final joined = logLines.join('\n');

    final signalMatch = RegExp(
      r'Fatal signal\s+\d+\s*\((SIG[A-Z0-9]+)\)(?:,\s*code\s+\d+\s*\(([^)]+)\))?',
      caseSensitive: false,
    ).firstMatch(joined);
    String? signalLabel = signalMatch?.group(1)?.toUpperCase();
    final signalCode = signalMatch?.group(2)?.trim();
    if (signalLabel == null) {
      if (RegExp(
        r'\bSIGSEGV\b|SEGV_MAPERR|SEGV_ACCERR',
        caseSensitive: false,
      ).hasMatch(joined)) {
        signalLabel = 'SIGSEGV';
      } else if (RegExp(
        r'\bSIGABRT\b',
        caseSensitive: false,
      ).hasMatch(joined)) {
        signalLabel = 'SIGABRT';
      }
    }

    final addrMatch = RegExp(
      r'fault addr\s+(0x[0-9a-f]+|---)',
      caseSensitive: false,
    ).firstMatch(joined);
    final faultAddr = addrMatch?.group(1);

    final causeMatch = RegExp(
      r'Cause:\s*([^\r\n]+)',
      caseSensitive: false,
    ).firstMatch(joined);
    final faultCause = causeMatch?.group(1)?.trim() ??
        (signalCode != null && signalCode.isNotEmpty ? signalCode : null);

    // Match Android tombstone backtrace frames or symbolic chains like `vkCmdBindPipeline <- libgguf_engine.so`
    final frameRegex = RegExp(
      r'#(\d{2})\s+pc\s+[0-9a-f]+\s+([^\s(]+)(?:\s+\(([^)\r\n]+)\))?',
      caseSensitive: false,
    );
    String? primaryLib;
    String? primarySymbol;
    String? appLib;
    String? appSymbol;
    final extractedSymbols = <String>[];

    for (final m in frameRegex.allMatches(joined)) {
      final rawPath = m.group(2) ?? '';
      final libName = rawPath.split(RegExp(r'[/\\]')).last;
      var sym = m.group(3)?.trim();
      if (sym != null && sym.isNotEmpty) {
        final plusIdx = sym.lastIndexOf('+');
        if (plusIdx > 0 && int.tryParse(sym.substring(plusIdx + 1)) != null) {
          sym = sym.substring(0, plusIdx).trim();
        }
      }

      if (primaryLib == null && libName.isNotEmpty) {
        primaryLib = libName;
        primarySymbol = sym;
      }

      final lowerPath = rawPath.toLowerCase();
      final isSystemLib = lowerPath.startsWith('/system/') ||
          lowerPath.startsWith('/apex/') ||
          lowerPath.startsWith('/vendor/') ||
          libName.toLowerCase() == 'libc.so';
      if (!isSystemLib && libName.isNotEmpty) {
        appLib ??= libName;
        appSymbol ??= sym;
      }

      if (sym != null && sym.isNotEmpty && extractedSymbols.length < 5) {
        extractedSymbols.add(sym);
      } else if (libName.isNotEmpty && extractedSymbols.length < 5) {
        extractedSymbols.add(libName);
      }
    }

    // Also parse inline chain symbols if logs summarize `vkCmdBindPipeline <- libgguf_engine.so <- ...`
    if (primaryLib == null) {
      final soMatch = RegExp(r'\b([a-zA-Z0-9_.-]+\.so)\b').firstMatch(joined);
      primaryLib = soMatch?.group(1);
    }
    if (primarySymbol == null &&
        RegExp(r'\bvkCmdBindPipeline\b').hasMatch(joined)) {
      primarySymbol = 'vkCmdBindPipeline';
    }
    if (appSymbol == null) {
      final genMatch = RegExp(
        r'\b(GGMLRunner::compute(?:<[^>]+>)?|UNetModel::compute|StableDiffusionGGML::sample|generate_image|Java_[a-zA-Z0-9_]+)\b',
      ).firstMatch(joined);
      appSymbol = genMatch?.group(1);
    }

    String? javaCaller;
    final javaFrameMatch = RegExp(
      r'(?:\bat\s+|<-+\s*)([a-zA-Z0-9_.$]+\.[a-zA-Z0-9_$]+(?:\([^)]*\))?)',
    ).firstMatch(joined);
    if (javaFrameMatch != null) {
      javaCaller = javaFrameMatch.group(1)?.trim();
    } else {
      final methodMatch = RegExp(
        r'\b([A-Z][a-zA-Z0-9_]+\.(?:processar[A-Za-z0-9_]*|native[A-Za-z0-9_]*|[a-z][a-zA-Z0-9_]*))\b',
      ).firstMatch(joined);
      if (methodMatch != null) {
        final candidate = methodMatch.group(1)!;
        if (!candidate.startsWith('AdrenoVK') && !candidate.endsWith('.so')) {
          javaCaller = candidate;
        }
      }
    }

    final chainParts = <String>[
      if (primarySymbol != null && primarySymbol.isNotEmpty) primarySymbol,
      if (appLib != null && appLib.isNotEmpty)
        appSymbol != null && appSymbol.isNotEmpty && appSymbol != primarySymbol
            ? '$appLib ($appSymbol)'
            : appLib
      else if (primaryLib != null && primaryLib.isNotEmpty)
        primaryLib,
      if (javaCaller != null && javaCaller.isNotEmpty) javaCaller,
    ];

    return (
      signalLabel: signalLabel,
      faultCause: faultCause,
      faultAddr: faultAddr,
      primaryLib: primaryLib,
      appLib: appLib,
      primarySymbol: primarySymbol,
      appSymbol: appSymbol,
      javaCaller: javaCaller,
      stackChain: chainParts.isNotEmpty ? chainParts.join(' <- ') : null,
    );
  }

  AndroidBuildDiagnostic? _classifyVulkanAdrenoPipelineCrash(
    List<String> logLines,
    String joined,
    String lower,
  ) {
    final hasAdrenoVk = lower.contains('adrenovk');
    final hasShaderOrPipelineFail = lower.contains('failed to link shaders') ||
        lower.contains('pipeline create failed');
    final hasVulkanCallOrGgml = lower.contains('vkcmdbindpipeline') ||
        lower.contains('ggml-vulkan') ||
        lower.contains('ggml_vulkan') ||
        lower.contains('ggml_vk_') ||
        lower.contains('vulkan.adreno.so');
    final hasCrashSignal = lower.contains('fatal signal') ||
        lower.contains('sigsegv') ||
        lower.contains('sigabrt') ||
        lower.contains('segv_maperr');

    final isMatch = (hasAdrenoVk && hasShaderOrPipelineFail) ||
        (hasShaderOrPipelineFail && (hasVulkanCallOrGgml || hasCrashSignal)) ||
        (lower.contains('vkcmdbindpipeline') &&
            (hasCrashSignal || hasAdrenoVk || hasVulkanCallOrGgml));

    if (!isMatch) return null;

    final native = _extractNativeCrashDetails(logLines);
    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(
        r'adrenovk|failed to link shaders|pipeline create failed|vkcmdbindpipeline|fatal signal|sigsegv|backtrace:|ggml',
        caseSensitive: false,
      ),
    );

    final signalDesc = [
      if (native.signalLabel != null) native.signalLabel!,
      if (native.faultCause != null) native.faultCause!,
      if (native.faultAddr != null) 'fault addr ${native.faultAddr}',
    ].join(' · ');

    final summaryParts = <String>[
      tr(
        'AdrenoVK falhou ao vincular shader/pipeline (Pipeline create failed)',
        'AdrenoVK failed to link shader/pipeline (Pipeline create failed)',
        'AdrenoVK falló al enlazar el shader/pipeline (Pipeline create failed)',
      ),
      if (signalDesc.isNotEmpty) signalDesc,
      if (native.stackChain != null) native.stackChain!,
    ];

    final sigOrPipeline = native.signalLabel ?? 'Pipeline create failed';
    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.vulkanAdrenoPipelineCrash,
      isRuntimeCrash: true,
      title: tr(
        'Crash Adreno Vulkan: falha ao compilar/vincular shader ($sigOrPipeline)',
        'Adreno Vulkan Crash: failed to compile/link shader ($sigOrPipeline)',
        'Fallo Adreno Vulkan: error al compilar/enlazar shader ($sigOrPipeline)',
      ),
      explanation: tr(
        'O driver Vulkan Adreno (Snapdragon) falhou ao compilar/vincular um compute shader '
            '("Failed to link shaders" / "Pipeline create failed") e retornou um handle de VkPipeline nulo/inválido, '
            'causando queda nativa em `vkCmdBindPipeline` (comum em `ggml-vulkan` com `coopmat`/FP16, '
            'resoluções altas ou incompatibilidade de pipeline em img2img).',
        'The Adreno Vulkan driver (Snapdragon) failed to compile/link a compute shader '
            '("Failed to link shaders" / "Pipeline create failed") and returned a null/invalid VkPipeline handle, '
            'causing a native crash in `vkCmdBindPipeline` (common in `ggml-vulkan` with `coopmat`/FP16, '
            'high resolutions, or img2img pipeline mismatch).',
        'El controlador Vulkan Adreno (Snapdragon) falló al compilar/enlazar un compute shader '
            '("Failed to link shaders" / "Pipeline create failed") y devolvió un handle VkPipeline nulo/inválido, '
            'causando un cierre nativo en `vkCmdBindPipeline` (común en `ggml-vulkan` con `coopmat`/FP16, '
            'resoluciones altas o incompatibilidad de pipeline en img2img).',
      ),
      crashSummary: summaryParts.join(' — '),
      affectedLocation: native.stackChain ??
          native.appLib ??
          native.primaryLib ??
          'vkCmdBindPipeline / AdrenoVK',
      relevantLogLines: relevant,
      steps: [
        if (native.stackChain != null)
          tr(
            'Stack nativo detectado: ${native.stackChain}.',
            'Detected native stack: ${native.stackChain}.',
            'Stack nativo detectado: ${native.stackChain}.',
          ),
        tr(
          'Desative o Vulkan temporariamente (forçar execução em CPU / desabilitar backend Vulkan no img2img ou inferência) para estabilizar imediatamente.',
          'Temporarily disable Vulkan (force CPU execution / disable Vulkan backend in img2img or inference) to stabilize immediately.',
          'Desactiva Vulkan temporalmente (forzar ejecución en CPU / deshabilitar backend Vulkan en img2img o inferencia) para estabilizar de inmediato.',
        ),
        tr(
          'Desabilite `GGML_VULKAN_COOPMAT` e `GGML_VULKAN_COOPMAT2` no CMakeLists.txt (`-DGGML_VULKAN_COOPMAT=OFF`) ou defina `GGML_VK_DISABLE_COOPMAT=1` e valide FP32 vs FP16.',
          'Disable `GGML_VULKAN_COOPMAT` and `GGML_VULKAN_COOPMAT2` in CMakeLists.txt (`-DGGML_VULKAN_COOPMAT=OFF`) or set `GGML_VK_DISABLE_COOPMAT=1` and test FP32 vs FP16.',
          'Desactiva `GGML_VULKAN_COOPMAT` y `GGML_VULKAN_COOPMAT2` en CMakeLists.txt (`-DGGML_VULKAN_COOPMAT=OFF`) o define `GGML_VK_DISABLE_COOPMAT=1` y valida FP32 vs FP16.',
        ),
        tr(
          'Atualize o submódulo `ggml-vulkan` / `stable-diffusion.cpp` e valide se `VkPipeline` é diferente de `VK_NULL_HANDLE` antes de `vkCmdBindPipeline`.',
          'Update the `ggml-vulkan` / `stable-diffusion.cpp` submodule and check that `VkPipeline` is not `VK_NULL_HANDLE` before calling `vkCmdBindPipeline`.',
          'Actualiza el submódulo `ggml-vulkan` / `stable-diffusion.cpp` y valida que `VkPipeline` sea distinto de `VK_NULL_HANDLE` antes de `vkCmdBindPipeline`.',
        ),
        tr(
          'Reduza a resolução / tensores (ex.: 512x512 no img2img, dimensões múltiplas de 64) e confira canais/formato de `init_image` e `mask`.',
          'Reduce resolution / tensors (e.g. 512x512 in img2img, dimensions multiple of 64) and check `init_image` and `mask` channels/format.',
          'Reduce la resolución / tensores (ej.: 512x512 en img2img, dimensiones múltiplos de 64) y verifica los canales/formato de `init_image` y `mask`.',
        ),
        tr(
          'Clique em "Gerar Solução com IA" para analisar seus arquivos C++/CMake/Kotlin/Dart locais e obter o patch específico.',
          'Click "Generate AI Solution" to inspect your local C++/CMake/Kotlin/Dart files and get a targeted patch.',
          'Haz clic en "Generar Solución con IA" para analizar tus archivos C++/CMake/Kotlin/Dart locales y obtener el parche específico.',
        ),
      ],
    );
  }

  AndroidBuildDiagnostic? _classifyAndroidOutOfMemory(
    List<String> logLines,
    String joined,
    String lower,
  ) {
    final isOom = lower.contains('outofmemoryerror') ||
        lower.contains('std::bad_alloc') ||
        lower.contains('outofdevicememory') ||
        lower.contains('vk_error_out_of_device_memory') ||
        lower.contains('vk_error_out_of_host_memory') ||
        RegExp(
          r'\bout of (?:device |video |gpu )?memory\b',
          caseSensitive: false,
        ).hasMatch(joined);

    if (!isOom) return null;

    final oomLine = logLines.firstWhere(
      (l) => RegExp(
        r'outofmemoryerror|std::bad_alloc|outofdevicememory|out of (?:device |video |gpu )?memory|vk_error_out_of',
        caseSensitive: false,
      ).hasMatch(l),
      orElse: () => tr(
        'Memória insuficiente (OOM)',
        'Out of memory (OOM)',
        'Memoria insuficiente (OOM)',
      ),
    );
    final isGpuOrNative = lower.contains('std::bad_alloc') ||
        lower.contains('outofdevicememory') ||
        lower.contains('vk_error_out_of_device_memory') ||
        lower.contains('video memory') ||
        lower.contains('gpu memory');

    final native = _extractNativeCrashDetails(logLines);
    final dartLoc = _extractDartLocation(joined);
    final location = native.stackChain ??
        dartLoc ??
        RegExp(r'\bat\s+([^\r\n]+)').firstMatch(joined)?.group(1)?.trim();

    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(
        r'outofmemory|bad_alloc|outofdevicememory|vk_error_out_of|fatal signal',
        caseSensitive: false,
      ),
    );

    final oomTag =
        lower.contains('bad_alloc') ? 'std::bad_alloc' : 'OutOfDeviceMemory';
    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.androidOutOfMemory,
      isRuntimeCrash: true,
      title: isGpuOrNative
          ? tr(
              'Memória RAM / VRAM nativa esgotada ($oomTag)',
              'Native RAM / VRAM exhausted ($oomTag)',
              'Memoria RAM / VRAM nativa agotada ($oomTag)',
            )
          : tr(
              'Memória JVM / RAM esgotada (OutOfMemoryError)',
              'JVM / RAM memory exhausted (OutOfMemoryError)',
              'Memoria JVM / RAM agotada (OutOfMemoryError)',
            ),
      explanation: isGpuOrNative
          ? tr(
              'O aplicativo esgotou a RAM nativa ou a memória de GPU/Vulkan (VRAM compartilhada) do dispositivo ao alocar tensores, buffers ou modelos de IA.',
              'The app exhausted native RAM or device GPU/Vulkan memory (shared VRAM) while allocating tensors, buffers, or AI models.',
              'La aplicación agotó la RAM nativa o la memoria GPU/Vulkan (VRAM compartida) del dispositivo al asignar tensores, buffers o modelos de IA.',
            )
          : tr(
              'O aplicativo excedeu o limite de heap da JVM ou memória disponível do Android ao alocar objetos, bitmaps ou buffers.',
              'The app exceeded the Android JVM heap or available memory limit while allocating objects, bitmaps, or buffers.',
              'La aplicación excedió el límite de heap de la JVM o la memoria disponible de Android al asignar objetos, bitmaps o buffers.',
            ),
      crashSummary: oomLine.trim(),
      affectedLocation: location,
      relevantLogLines: relevant,
      steps: [
        tr(
          'Libere modelos, contextos nativos (`free`/`unload`) e `Bitmap.recycle()` antes de carregar uma nova inferência ou imagem.',
          'Release models, native contexts (`free`/`unload`), and `Bitmap.recycle()` before loading a new inference or image.',
          'Libera modelos, contextos nativos (`free`/`unload`) y `Bitmap.recycle()` antes de cargar una nueva inferencia o imagen.',
        ),
        tr(
          'Reduza resolução da imagem, `batch_size`, tamanho de contexto (`n_ctx`) ou use um modelo com quantização menor (ex.: Q4_K_M).',
          'Lower image resolution, `batch_size`, context size (`n_ctx`), or use a smaller quantized model (e.g. Q4_K_M).',
          'Reduce la resolución de imagen, `batch_size`, tamaño de contexto (`n_ctx`) o usa un modelo con menor cuantización (ej.: Q4_K_M).',
        ),
        tr(
          'Evite manter duas instâncias de modelo/engine carregadas simultaneamente em memória (ex.: LLM + Stable Diffusion ao mesmo tempo).',
          'Avoid keeping two model/engine instances loaded in memory at the same time (e.g. LLM + Stable Diffusion simultaneously).',
          'Evita mantener dos instancias de modelo/motor cargadas simultáneamente en memoria (ej.: LLM + Stable Diffusion a la vez).',
        ),
        tr(
          'Se for heap Java/Kotlin com imagens grandes, reduza o decode via `BitmapFactory.Options.inSampleSize` antes de enviar à UI/JNI.',
          'If this is Java/Kotlin heap with large images, downscale decoding via `BitmapFactory.Options.inSampleSize` before sending to UI/JNI.',
          'Si es heap de Java/Kotlin con imágenes grandes, reduce la decodificación con `BitmapFactory.Options.inSampleSize` antes de enviarla a UI/JNI.',
        ),
      ],
    );
  }

  AndroidBuildDiagnostic? _classifyNativeCrashSigsegvOrSigabrt(
    List<String> logLines,
    String joined,
    String lower,
  ) {
    final hasFatalSignal = RegExp(
      r'fatal signal\s+\d+\s*\(sig(?:segv|abrt|bus|ill|fpe)\)',
      caseSensitive: false,
    ).hasMatch(joined);
    final hasNullCause = lower.contains('cause: null pointer dereference');
    final hasBacktraceFrames = lower.contains('backtrace:') &&
        RegExp(
          r'#\d{2}\s+pc\s+[0-9a-f]+',
          caseSensitive: false,
        ).hasMatch(joined);
    final hasExplicitSignalAndCrash = (lower.contains('sigsegv') ||
            lower.contains('sigabrt') ||
            lower.contains('segv_maperr') ||
            lower.contains('segv_accerr')) &&
        (lower.contains('backtrace:') ||
            lower.contains('fault addr') ||
            lower.contains('fatal signal'));

    if (!hasFatalSignal &&
        !hasNullCause &&
        !hasBacktraceFrames &&
        !hasExplicitSignalAndCrash) {
      return null;
    }

    final native = _extractNativeCrashDetails(logLines);
    final sig = native.signalLabel ?? tr('NATIVO', 'NATIVE', 'NATIVO');
    final targetLib = native.appLib ?? native.primaryLib;
    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(
        r'fatal signal|cause:|backtrace:|#\d{2}\s+pc|sigsegv|sigabrt',
        caseSensitive: false,
      ),
    );

    final summaryParts = <String>[
      if (native.signalLabel != null)
        tr(
          'Sinal fatal (${native.signalLabel})',
          'Fatal signal (${native.signalLabel})',
          'Señal fatal (${native.signalLabel})',
        ),
      if (native.faultCause != null) native.faultCause!,
      if (native.faultAddr != null) 'addr ${native.faultAddr}',
      if (native.stackChain != null) native.stackChain!,
    ];

    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.nativeCrashSigsegvOrSigabrt,
      isRuntimeCrash: true,
      title: targetLib != null
          ? tr(
              'Crash nativo ($sig) em $targetLib',
              'Native crash ($sig) in $targetLib',
              'Fallo nativo ($sig) en $targetLib',
            )
          : tr(
              'Crash nativo C/C++ ($sig) no dispositivo',
              'Native C/C++ crash ($sig) on device',
              'Fallo nativo C/C++ ($sig) en el dispositivo',
            ),
      explanation: sig == 'SIGABRT'
          ? tr(
              'O código nativo C/C++ ou JNI abortou a execução (`SIGABRT` — `abort()`, `assert` falho ou exceção C++ não capturada antes de cruzar o JNI).',
              'Native C/C++ or JNI code aborted execution (`SIGABRT` — `abort()`, failed `assert`, or uncaught C++ exception before crossing JNI).',
              'El código nativo C/C++ o JNI abortó la ejecución (`SIGABRT` — `abort()`, `assert` fallido o excepción C++ no capturada antes de cruzar JNI).',
            )
          : tr(
              'O código nativo C/C++ acessou um endereço de memória inválido (`SIGSEGV` / ponteiro nulo ou buffer já liberado).',
              'Native C/C++ code accessed an invalid memory address (`SIGSEGV` / null pointer or already-freed buffer).',
              'El código nativo C/C++ accedió a una dirección de memoria inválida (`SIGSEGV` / puntero nulo o buffer ya liberado).',
            ),
      crashSummary: summaryParts.isNotEmpty
          ? summaryParts.join(' · ')
          : tr(
              'Falha nativa em runtime ($sig)',
              'Native runtime crash ($sig)',
              'Fallo nativo en tiempo de ejecución ($sig)',
            ),
      affectedLocation: native.stackChain ?? targetLib ?? native.javaCaller,
      relevantLogLines: relevant,
      steps: [
        if (native.stackChain != null)
          tr(
            'Cadeia de chamada: ${native.stackChain}.',
            'Call chain: ${native.stackChain}.',
            'Cadena de llamadas: ${native.stackChain}.',
          ),
        tr(
          'Verifique ponteiros nulos, handles já liberados (`free`) e retorno de funções de inicialização antes de usar o objeto em C/C++.',
          'Check for null pointers, already-freed handles (`free`), and initializer return values before using the object in C/C++.',
          'Verifica punteros nulos, handles ya liberados (`free`) y valores de retorno de inicialización antes de usar el objeto en C/C++.',
        ),
        tr(
          'Em chamadas JNI (Kotlin/Java -> C++), valide `GetStringUTFChars` / `GetByteArrayElements`, libere corretamente e cheque `env->ExceptionCheck()`.',
          'In JNI calls (Kotlin/Java -> C++), validate `GetStringUTFChars` / `GetByteArrayElements`, release them properly, and check `env->ExceptionCheck()`.',
          'En llamadas JNI (Kotlin/Java -> C++), valida `GetStringUTFChars` / `GetByteArrayElements`, libéralos correctamente y verifica `env->ExceptionCheck()`.',
        ),
        tr(
          'Garanta sincronização (mutex/thread dedicada) se a biblioteca nativa não for thread-safe entre UI/background isolates.',
          'Ensure synchronization (mutex/dedicated thread) if the native library is not thread-safe across UI/background isolates.',
          'Asegura sincronización (mutex/hilo dedicado) si la biblioteca nativa no es segura para hilos entre UI e isolates en segundo plano.',
        ),
        tr(
          'Clique em "Gerar Solução com IA" para inspecionar os arquivos C++/Kotlin do projeto e sugerir correções.',
          'Click "Generate AI Solution" to inspect the project\'s C++/Kotlin files and suggest fixes.',
          'Haz clic en "Generar Solución con IA" para inspeccionar los archivos C++/Kotlin del proyecto y sugerir correcciones.',
        ),
      ],
    );
  }

  AndroidBuildDiagnostic? _classifyAndroidInstallFailed(
    List<String> logLines,
    String joined,
  ) {
    final codeMatch =
        RegExp(r'\b(INSTALL_FAILED_[A-Z0-9_]+)\b').firstMatch(joined);
    if (codeMatch == null) return null;

    final code = codeMatch.group(1)!;
    final pkgMatch = RegExp(
      r'(?:package|app)\s+([a-zA-Z0-9_]+(?:\.[a-zA-Z0-9_]+)+)',
      caseSensitive: false,
    ).firstMatch(joined);
    final packageId = pkgMatch?.group(1);

    final matchingLine = logLines.firstWhere(
      (l) => l.contains(code),
      orElse: () => code,
    );
    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(
        r'INSTALL_FAILED_|adb(?:\.exe)?|Error launching',
        caseSensitive: false,
      ),
    );

    String explanation;
    List<String> steps;
    String? suggestedCmd;

    switch (code) {
      case 'INSTALL_FAILED_INSUFFICIENT_STORAGE':
        explanation = tr(
          'O celular não possui espaço livre suficiente para instalar o APK (especialmente se o app empacota modelos/assets grandes).',
          'The device does not have enough free storage to install the APK (especially if the app bundles large models/assets).',
          'El teléfono no tiene suficiente espacio libre para instalar el APK (especialmente si la app empaqueta modelos/assets grandes).',
        );
        steps = [
          tr(
            'Libere armazenamento interno no celular Android (exclua APKs antigos, cache ou vídeos).',
            'Free internal storage on the Android device (remove old APKs, cache, or videos).',
            'Libera almacenamiento interno en el teléfono Android (elimina APKs antiguos, caché o videos).',
          ),
          tr(
            'Se o app tiver assets/modelos gigantes no APK, considere baixá-los no primeiro uso em vez de embutir tudo no APK.',
            'If the app bundles huge assets/models inside the APK, consider downloading them on first launch instead.',
            'Si la app tiene assets/modelos gigantes en el APK, considera descargarlos en el primer uso en lugar de incrustarlos en el APK.',
          ),
        ];
        suggestedCmd = 'adb shell df -h /data';
        break;
      case 'INSTALL_FAILED_UPDATE_INCOMPATIBLE':
      case 'INSTALL_FAILED_VERSION_DOWNGRADE':
      case 'INSTALL_FAILED_UID_CHANGED':
        explanation = code == 'INSTALL_FAILED_VERSION_DOWNGRADE'
            ? tr(
                'Já existe uma versão com `versionCode` maior instalada no dispositivo.',
                'A version with a higher `versionCode` is already installed on the device.',
                'Ya existe una versión con un `versionCode` mayor instalada en el dispositivo.',
              )
            : tr(
                'Já existe uma instalação com assinatura diferente (ex.: Release/Play Store vs Debug) no dispositivo.',
                'An installation with a different signature (e.g. Release/Play Store vs Debug) already exists on the device.',
                'Ya existe una instalación con una firma diferente (ej.: Release/Play Store vs Debug) en el dispositivo.',
              );
        steps = [
          if (packageId != null)
            tr(
              'Desinstale a versão anterior no dispositivo com `adb uninstall $packageId`.',
              'Uninstall the previous version on the device with `adb uninstall $packageId`.',
              'Desinstala la versión anterior en el dispositivo con `adb uninstall $packageId`.',
            )
          else
            tr(
              'Desinstale o app manualmente no celular (ou via `adb uninstall <seu.pacote>`) e rode novamente.',
              'Uninstall the app manually on the device (or via `adb uninstall <your.package>`) and run again.',
              'Desinstala la app manualmente en el teléfono (o vía `adb uninstall <tu.paquete>`) y ejecuta de nuevo.',
            ),
          tr(
            'Em seguida, clique em Rodar novamente no FLRD.',
            'Then click Run again in FLRD.',
            'Luego haz clic en Ejecutar nuevamente en FLRD.',
          ),
        ];
        suggestedCmd =
            packageId != null ? 'adb uninstall $packageId' : 'adb devices -l';
        break;
      case 'INSTALL_FAILED_NO_MATCHING_ABIS':
        explanation = tr(
          'O APK compilado não contém bibliotecas nativas (.so) compatíveis com a arquitetura CPU do aparelho (ex.: arm64-v8a vs x86_64).',
          'The compiled APK does not include native libraries (.so) compatible with the device CPU architecture (e.g. arm64-v8a vs x86_64).',
          'El APK compilado no contiene bibliotecas nativas (.so) compatibles con la arquitectura de CPU del dispositivo (ej.: arm64-v8a vs x86_64).',
        );
        steps = [
          tr(
            'Verifique `abiFilters` em `android/app/build.gradle` (inclua `arm64-v8a` para aparelhos modernos ou `x86_64` para emulador).',
            'Check `abiFilters` in `android/app/build.gradle` (include `arm64-v8a` for modern phones or `x86_64` for emulators).',
            'Revisa `abiFilters` en `android/app/build.gradle` (incluye `arm64-v8a` para teléfonos modernos o `x86_64` para emuladores).',
          ),
          tr(
            'Rode `flutter clean` e recompile para o dispositivo conectado.',
            'Run `flutter clean` and rebuild for the connected device.',
            'Ejecuta `flutter clean` y recompila para el dispositivo conectado.',
          ),
        ];
        suggestedCmd = 'flutter clean';
        break;
      case 'INSTALL_FAILED_USER_RESTRICTED':
        explanation = tr(
          'O sistema do celular bloqueou a instalação do APK via ADB (comum em Xiaomi MIUI/HyperOS e alguns aparelhos corporativos).',
          'The phone system blocked APK installation via ADB (common on Xiaomi MIUI/HyperOS and managed corporate devices).',
          'El sistema del teléfono bloqueó la instalación del APK vía ADB (común en Xiaomi MIUI/HyperOS y algunos dispositivos corporativos).',
        );
        steps = [
          tr(
            'Em Opções do desenvolvedor no celular, ative "Instalar via USB" e desative temporariamente restrições de segurança de depuração.',
            'In Developer Options on the phone, enable "Install via USB" and temporarily disable USB debugging security restrictions.',
            'En Opciones de desarrollador del teléfono, activa "Instalar vía USB" y desactiva temporalmente las restricciones de seguridad de depuración.',
          ),
          tr(
            'Mantenha a tela do celular desbloqueada durante a instalação para confirmar o prompt se aparecer.',
            'Keep the phone screen unlocked during installation to confirm any prompt that appears.',
            'Mantén la pantalla del teléfono desbloqueada durante la instalación para confirmar el aviso si aparece.',
          ),
        ];
        break;
      case 'INSTALL_FAILED_OLDER_SDK':
        explanation = tr(
          'A versão do Android no celular é inferior ao `minSdk` exigido pelo projeto ou por um plugin.',
          'The Android version on the phone is lower than the `minSdk` required by the project or a plugin.',
          'La versión de Android del teléfono es inferior al `minSdk` requerido por el proyecto o por un plugin.',
        );
        steps = [
          tr(
            'Verifique `minSdk` em `android/app/build.gradle` e compare com a versão do Android do dispositivo conectado.',
            'Check `minSdk` in `android/app/build.gradle` and compare it with the connected device\'s Android version.',
            'Revisa `minSdk` en `android/app/build.gradle` y compáralo con la versión de Android del dispositivo conectado.',
          ),
        ];
        break;
      default:
        explanation = tr(
          'O `adb install` recusou a instalação do APK no aparelho com o código `$code`.',
          '`adb install` rejected the APK installation on the device with code `$code`.',
          '`adb install` rechazó la instalación del APK en el dispositivo con el código `$code`.',
        );
        steps = [
          tr(
            'Código retornado pelo Android PackageManager: `$code`.',
            'Code returned by Android PackageManager: `$code`.',
            'Código devuelto por Android PackageManager: `$code`.',
          ),
          if (packageId != null)
            tr(
              'Tente desinstalar a versão anterior (`adb uninstall $packageId`) e rodar `flutter clean`.',
              'Try uninstalling the previous version (`adb uninstall $packageId`) and running `flutter clean`.',
              'Intenta desinstalar la versión anterior (`adb uninstall $packageId`) y ejecutar `flutter clean`.',
            )
          else
            tr(
              'Tente desinstalar a versão anterior do app no celular e rodar `flutter clean`.',
              'Try uninstalling the previous version of the app on the phone and running `flutter clean`.',
              'Intenta desinstalar la versión anterior de la app en el teléfono y ejecutar `flutter clean`.',
            ),
        ];
        suggestedCmd =
            packageId != null ? 'adb uninstall $packageId' : 'flutter clean';
        break;
    }

    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.androidInstallFailed,
      isRuntimeCrash: false,
      title: tr(
        'Falha ao instalar APK no Android ($code)',
        'Failed to install APK on Android ($code)',
        'Error al instalar el APK en Android ($code)',
      ),
      explanation: explanation,
      crashSummary: matchingLine.trim(),
      affectedLocation: packageId != null ? '$code ($packageId)' : code,
      suggestedTerminalCommand: suggestedCmd,
      relevantLogLines: relevant,
      steps: steps,
    );
  }

  AndroidBuildDiagnostic? _classifyAdbDeviceDisconnected(
    List<String> logLines,
    String joined,
    String lower,
  ) {
    final isDisconnected = RegExp(
          r'adb(?:\.exe)?\s*:[^\n]*device\s+[^\n]*\bnot\s+found\b',
          caseSensitive: false,
        ).hasMatch(joined) ||
        RegExp(
          r'\berror:\s*device\s+[^\n]*\bnot\s+found\b',
          caseSensitive: false,
        ).hasMatch(joined) ||
        lower.contains('no devices/emulators found') ||
        lower.contains('adb.exe: device offline') ||
        lower.contains('error: device offline') ||
        RegExp(
          r'failed to install[^\n]*device\s+[^\n]*(not found|offline|disconnected)',
          caseSensitive: false,
        ).hasMatch(joined);

    if (!isDisconnected) return null;

    final serialMatch = RegExp(
      r"device\s+'([^']+)'\s+not\s+found|device\s+([^\s:']+)\s+not\s+found",
      caseSensitive: false,
    ).firstMatch(joined);
    final serial = serialMatch?.group(1) ?? serialMatch?.group(2);
    final matchingLine = logLines.firstWhere(
      (l) => RegExp(
        r'not found|no devices/emulators|device offline',
        caseSensitive: false,
      ).hasMatch(l),
      orElse: () => tr(
        'Dispositivo ADB não encontrado',
        'ADB device not found',
        'Dispositivo ADB no encontrado',
      ),
    );
    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(r'adb|not found|offline|no devices', caseSensitive: false),
    );

    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.adbDeviceDisconnected,
      isRuntimeCrash: false,
      title: serial != null
          ? tr(
              'Dispositivo Android ($serial) desconectado durante o ADB',
              'Android device ($serial) disconnected during ADB',
              'Dispositivo Android ($serial) desconectado durante ADB',
            )
          : tr(
              'Aparelho Android desconectado / não encontrado pelo ADB',
              'Android device disconnected / not found by ADB',
              'Dispositivo Android desconectado / no encontrado por ADB',
            ),
      explanation: tr(
        'A conexão ADB com o dispositivo foi perdida durante a instalação ou execução '
            '(cabo USB frouxo/instável, suspensão da tela ou porta USB do PC em economia de energia, '
            'ou troca automática de modo USB ao reconectar).',
        'The ADB connection to the device was lost during installation or execution '
            '(loose/unstable USB cable, screen sleep or PC USB power saving, '
            'or automatic USB mode switch on reconnect).',
        'La conexión ADB con el dispositivo se perdió durante la instalación o ejecución '
            '(cable USB suelto/inestable, suspensión de pantalla o ahorro de energía del puerto USB del PC, '
            'o cambio automático del modo USB al reconectar).',
      ),
      crashSummary: matchingLine.trim(),
      affectedLocation: serial != null
          ? tr(
              'Dispositivo ADB: $serial',
              'ADB device: $serial',
              'Dispositivo ADB: $serial',
            )
          : 'ADB / USB',
      suggestedTerminalCommand: 'adb devices -l',
      relevantLogLines: relevant,
      steps: [
        tr(
          'Reconecte o cabo USB em uma porta direta da placa-mãe (evite hubs USB) e desbloqueie a tela do aparelho.',
          'Reconnect the USB cable to a direct motherboard port (avoid USB hubs) and unlock the device screen.',
          'Vuelve a conectar el cable USB en un puerto directo de la placa base (evita hubs USB) y desbloquea la pantalla del dispositivo.',
        ),
        tr(
          'Confirme se a Depuração USB segue ativa e se o modo USB está em "Transferência de arquivos" (MTP).',
          'Confirm USB Debugging is still enabled and USB mode is set to "File Transfer" (MTP).',
          'Confirma que la Depuración USB siga activa y que el modo USB esté en "Transferencia de archivos" (MTP).',
        ),
        tr(
          'Clique em "Re-detectar & Rodar" abaixo para reescanear o dispositivo e relançar imediatamente.',
          'Click "Re-detect & Run" below to rescan the device and relaunch immediately.',
          'Haz clic en "Redetectar y Ejecutar" abajo para volver a escanear el dispositivo y relanzar de inmediato.',
        ),
      ],
    );
  }

  static String? _extractDartLocation(
    String joined, {
    String? projectPackageName,
  }) {
    const frameworkPrefixes = <String>{
      'flutter',
      'flutter_test',
      'flutter_riverpod',
      'riverpod',
      'provider',
      'go_router',
      'http',
    };

    final pkgFrames = RegExp(
      r'package:([a-zA-Z0-9_]+)/([^\s):]+\.dart:\d+(?::\d+)?)',
    ).allMatches(joined);

    String? firstNonFramework;
    for (final m in pkgFrames) {
      final pkg = m.group(1)!;
      final rel = m.group(2)!;
      if (projectPackageName != null &&
          projectPackageName.isNotEmpty &&
          pkg == projectPackageName) {
        return 'lib/$rel';
      }
      if (!frameworkPrefixes.contains(pkg)) {
        firstNonFramework ??= 'lib/$rel';
      }
    }
    if (firstNonFramework != null) return firstNonFramework;

    final directLib = RegExp(
      r'(?:file:///[^\s)]*/)?(lib/[^\s):]+\.dart:\d+(?::\d+)?)',
    ).firstMatch(joined);
    if (directLib != null) return directLib.group(1);

    final anyDart = RegExp(r'([^\s(:]+\.dart:\d+(?::\d+)?)').firstMatch(joined);
    return anyDart?.group(1);
  }

  AndroidBuildDiagnostic? _classifyDartRuntimeException(
    List<String> logLines,
    String joined,
    String lower, {
    String? projectPackageName,
  }) {
    final hasUnhandled = lower.contains('unhandled exception:');
    final hasCaughtBanner = joined.contains('══╡ EXCEPTION CAUGHT BY') ||
        lower.contains('exception caught by');

    if (!hasUnhandled && !hasCaughtBanner) return null;

    String? exceptionSummary;
    final unhandledIdx = logLines.indexWhere(
      (l) => l.toLowerCase().contains('unhandled exception:'),
    );
    if (unhandledIdx != -1) {
      final raw = logLines[unhandledIdx];
      final idx = raw.toLowerCase().indexOf('unhandled exception:');
      exceptionSummary = raw.substring(idx).trim();
    } else {
      final bannerIdx = logLines.indexWhere(
        (l) =>
            l.contains('══╡ EXCEPTION CAUGHT BY') ||
            l.toLowerCase().contains('exception caught by'),
      );
      if (bannerIdx != -1) {
        for (var i = bannerIdx + 1;
            i < logLines.length && i <= bannerIdx + 4;
            i++) {
          final candidate = logLines[i].trim();
          if (candidate.isNotEmpty && !candidate.startsWith('═')) {
            exceptionSummary = candidate;
            break;
          }
        }
        exceptionSummary ??= logLines[bannerIdx].trim();
      }
    }

    final location = _extractDartLocation(
      joined,
      projectPackageName: projectPackageName,
    );
    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(
        r'unhandled exception:|exception caught by|package:|lib/[^\s]+\.dart',
        caseSensitive: false,
      ),
    );

    final titleLoc = location != null ? ' ($location)' : '';
    final expLocPt = location != null ? ' em `$location`' : '';
    final expLocEn = location != null ? ' at `$location`' : '';
    final expLocEs = location != null ? ' en `$location`' : '';

    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.dartRuntimeException,
      isRuntimeCrash: true,
      title: tr(
        'Exceção Dart em runtime$titleLoc',
        'Dart runtime exception$titleLoc',
        'Excepción de Dart en tiempo de ejecución$titleLoc',
      ),
      explanation: tr(
        'O código Flutter/Dart lançou uma exceção não tratada durante a execução no dispositivo$expLocPt. '
            'Revise o stack trace capturado ou clique em "Gerar Solução com IA" para receber uma correção direcionada ao arquivo.',
        'Flutter/Dart code threw an unhandled exception while running on the device$expLocEn. '
            'Review the captured stack trace or click "Generate AI Solution" for a targeted file fix.',
        'El código Flutter/Dart lanzó una excepción no controlada durante la ejecución en el dispositivo$expLocEs. '
            'Revisa el stack trace capturado o haz clic en "Generar Solución con IA" para recibir una corrección dirigida al archivo.',
      ),
      crashSummary: exceptionSummary,
      affectedLocation: location,
      relevantLogLines: relevant,
      steps: [
        if (exceptionSummary != null)
          tr(
            'Erro capturado: $exceptionSummary',
            'Captured error: $exceptionSummary',
            'Error capturado: $exceptionSummary',
          ),
        if (location != null)
          tr(
            'Local no código Dart: $location',
            'Dart code location: $location',
            'Ubicación en el código Dart: $location',
          ),
        tr(
          'Trate valores nulos, índices de lista ou falhas assíncronas (`try/catch`, checagem de `mounted`) no ponto indicado.',
          'Handle null values, list bounds, or async errors (`try/catch`, `mounted` check) at the indicated location.',
          'Controla valores nulos, índices de lista o errores asíncronos (`try/catch`, verificación de `mounted`) en el punto indicado.',
        ),
        tr(
          'Clique em "Gerar Solução com IA" para inspecionar o arquivo Dart local e gerar o patch sugerido.',
          'Click "Generate AI Solution" to inspect the local Dart file and generate the suggested patch.',
          'Haz clic en "Generar Solución con IA" para inspeccionar el archivo Dart local y generar el parche sugerido.',
        ),
      ],
    );
  }

  static ({
    String? currentSdk,
    String requiredSdk,
    List<String> plugins,
    String targetGradleFile,
  })? extractAndroidCompileSdkMismatch(String joined) {
    final lower = joined.toLowerCase();
    final hasCompileSdkCue = lower.contains('compile against android sdk') ||
        lower.contains('requires android sdk version') ||
        lower.contains('compiles against android sdk') ||
        lower.contains('compile against a higher android sdk') ||
        lower.contains('compile against version');
    if (!hasCompileSdkCue) return null;

    var maxRequired = 0;
    final sdkCandidates = <RegExp>[
      RegExp(
        r'requires\s+android\s+sdk\s+version\s+(\d+)',
        caseSensitive: false,
      ),
      RegExp(
        r'compiles\s+against\s+android\s+sdk\s+(\d+)',
        caseSensitive: false,
      ),
      RegExp(r'compileSdk\s*=\s*(\d+)', caseSensitive: false),
      RegExp(
        r'compile\s+against\s+version\s+(\d+)\s+or\s+later',
        caseSensitive: false,
      ),
    ];

    for (final rx in sdkCandidates) {
      for (final m in rx.allMatches(joined)) {
        final v = int.tryParse(m.group(1) ?? '');
        if (v != null && v > maxRequired) {
          maxRequired = v;
        }
      }
    }
    if (maxRequired <= 0) return null;

    final currentMatch = RegExp(
      r'configured\s+to\s+compile\s+against\s+android\s+sdk\s+(\d+)',
      caseSensitive: false,
    ).firstMatch(joined);
    final currentSdk = currentMatch?.group(1);

    final plugins = <String>{};
    for (final m in RegExp(
      r'The\s+plugin\s+([a-zA-Z0-9_.-]+)\s+requires\s+Android\s+SDK',
      caseSensitive: false,
    ).allMatches(joined)) {
      plugins.add(m.group(1)!);
    }
    for (final m in RegExp(
      r'^\s*(?:\[[^\]]*\]\s*)?-\s*([a-zA-Z0-9_.-]+)\s+compiles\s+against\s+Android\s+SDK',
      caseSensitive: false,
      multiLine: true,
    ).allMatches(joined)) {
      plugins.add(m.group(1)!);
    }

    final isKts = lower.contains('build.gradle.kts');
    return (
      currentSdk: currentSdk,
      requiredSdk: '$maxRequired',
      plugins: plugins.toList(growable: false),
      targetGradleFile:
          isKts ? 'android/app/build.gradle.kts' : 'android/app/build.gradle',
    );
  }

  static String _normalizeDartErrorFile(String rawFile) {
    final posix = rawFile.replaceAll('\\', '/').trim();
    final libIdx = posix.lastIndexOf('/lib/');
    if (libIdx >= 0) {
      return posix.substring(libIdx + 1);
    }
    final testIdx = posix.lastIndexOf('/test/');
    if (testIdx >= 0) {
      return posix.substring(testIdx + 1);
    }
    return posix;
  }

  AndroidBuildDiagnostic? _classifyDartCompileError(
    List<String> logLines,
    String joined,
    String lower, {
    String? projectPackageName,
  }) {
    final errMatches = RegExp(
      r'(?:^|\s|\]\s*|file:///)([a-zA-Z0-9_./\\:-]+\.dart):(\d+)(?::(\d+))?:\s*Error:\s*([^\r\n]+)',
      caseSensitive: false,
      multiLine: true,
    ).allMatches(joined).toList(growable: false);

    final hasKernelFailure = lower
            .contains('target kernel_snapshot_program failed') ||
        lower.contains("execution failed for task ':app:compileflutterbuild");

    if (errMatches.isEmpty && !hasKernelFailure) return null;

    String? primaryLocation;
    String? primaryMessage;
    final uniqueErrors = <String>[];
    for (final m in errMatches) {
      final normFile = _normalizeDartErrorFile(m.group(1)!);
      final lineNum = m.group(2)!;
      final msg = m.group(4)!.trim();
      final loc = '$normFile:$lineNum';
      primaryLocation ??= loc;
      primaryMessage ??= msg;
      final summary = '$loc -> $msg';
      if (!uniqueErrors.contains(summary) && uniqueErrors.length < 4) {
        uniqueErrors.add(summary);
      }
    }

    primaryLocation ??= _extractDartLocation(
      joined,
      projectPackageName: projectPackageName,
    );

    final sdkMismatch = extractAndroidCompileSdkMismatch(joined);
    final isGoogleFontsTextThemeConflict =
        (lower.contains("the argument type 'texttheme") ||
                lower.contains('texttheme/*1*/')) &&
            (lower.contains('material_ui') ||
                lower.contains('text_theme.dart') ||
                lower.contains('googlefonts') ||
                lower.contains('google_fonts'));

    final relevant = _extractRelevantLogWindow(
      logLines,
      RegExp(
        r'\.dart:\d+(?::\d+)?:\s*Error:|TextTheme|google_fonts|material_ui|compileSdk|Android SDK \d+|Target kernel_snapshot_program',
        caseSensitive: false,
      ),
      contextBefore: 2,
      contextAfter: 8,
    );

    if (isGoogleFontsTextThemeConflict) {
      final fileOnly =
          primaryLocation?.split(':').first ?? 'lib/core/theme/app_theme.dart';
      final locOrFile = primaryLocation ?? fileOnly;
      final pluginsStrPt = sdkMismatch != null
          ? (sdkMismatch.plugins.isNotEmpty
              ? sdkMismatch.plugins.join(', ')
              : 'um plugin Android')
          : '';
      final pluginsStrEn = sdkMismatch != null
          ? (sdkMismatch.plugins.isNotEmpty
              ? sdkMismatch.plugins.join(', ')
              : 'an Android plugin')
          : '';
      final pluginsStrEs = sdkMismatch != null
          ? (sdkMismatch.plugins.isNotEmpty
              ? sdkMismatch.plugins.join(', ')
              : 'un plugin de Android')
          : '';
      final sdkNotePt = sdkMismatch != null
          ? ' Além disso, $pluginsStrPt exige `compileSdk = ${sdkMismatch.requiredSdk}`.'
          : '';
      final sdkNoteEn = sdkMismatch != null
          ? ' In addition, $pluginsStrEn requires `compileSdk = ${sdkMismatch.requiredSdk}`.'
          : '';
      final sdkNoteEs = sdkMismatch != null
          ? ' Además, $pluginsStrEs exige `compileSdk = ${sdkMismatch.requiredSdk}`.'
          : '';
      final gradleTailPt = sdkMismatch != null
          ? ' e atualizar `compileSdk = ${sdkMismatch.requiredSdk}` no Gradle.'
          : '.';
      final gradleTailEn = sdkMismatch != null
          ? ' and update `compileSdk = ${sdkMismatch.requiredSdk}` in Gradle.'
          : '.';
      final gradleTailEs = sdkMismatch != null
          ? ' y actualizar `compileSdk = ${sdkMismatch.requiredSdk}` en Gradle.'
          : '.';
      final step1TailPt = sdkMismatch != null
          ? ' e definir `compileSdk = ${sdkMismatch.requiredSdk}` em `${sdkMismatch.targetGradleFile}`.'
          : '.';
      final step1TailEn = sdkMismatch != null
          ? ' and set `compileSdk = ${sdkMismatch.requiredSdk}` in `${sdkMismatch.targetGradleFile}`.'
          : '.';
      final step1TailEs = sdkMismatch != null
          ? ' y definir `compileSdk = ${sdkMismatch.requiredSdk}` en `${sdkMismatch.targetGradleFile}`.'
          : '.';
      return AndroidBuildDiagnostic(
        issueType: AndroidBuildIssueType.dartCompileError,
        isRuntimeCrash: false,
        title: sdkMismatch != null
            ? tr(
                'Erro de tema (google_fonts) em $primaryLocation + compileSdk ${sdkMismatch.requiredSdk}',
                'Theme error (google_fonts) in $primaryLocation + compileSdk ${sdkMismatch.requiredSdk}',
                'Error de tema (google_fonts) en $primaryLocation + compileSdk ${sdkMismatch.requiredSdk}',
              )
            : tr(
                'Conflito google_fonts × Material 3 em $locOrFile',
                'google_fonts × Material 3 conflict in $locOrFile',
                'Conflicto google_fonts × Material 3 en $locOrFile',
              ),
        affectedLocation: sdkMismatch != null
            ? tr(
                '$locOrFile e ${sdkMismatch.targetGradleFile}',
                '$locOrFile and ${sdkMismatch.targetGradleFile}',
                '$locOrFile y ${sdkMismatch.targetGradleFile}',
              )
            : locOrFile,
        crashSummary: primaryMessage ??
            tr(
              "Conflito de tipo 'TextTheme' entre flutter/material.dart e material_ui.",
              "Type conflict on 'TextTheme' between flutter/material.dart and material_ui.",
              "Conflicto de tipo 'TextTheme' entre flutter/material.dart y material_ui.",
            ),
        explanation: tr(
          'A versão do pacote `google_fonts` conflitou no tipo `TextTheme` entre `flutter/material.dart` e `material_ui` '
              'ao chamar `GoogleFonts.*TextTheme(ThemeData...textTheme)` em `$fileOnly`.$sdkNotePt '
              'A solução prática é trocar para `fontFamily: GoogleFonts.<fonte>().fontFamily` (que usa String simples em vez de TextTheme)$gradleTailPt',
          'The `google_fonts` package version conflicted on the `TextTheme` type between `flutter/material.dart` and `material_ui` '
              'when calling `GoogleFonts.*TextTheme(ThemeData...textTheme)` in `$fileOnly`.$sdkNoteEn '
              'The practical fix is to switch to `fontFamily: GoogleFonts.<font>().fontFamily` (which uses a plain String instead of TextTheme)$gradleTailEn',
          'La versión del paquete `google_fonts` entró en conflicto con el tipo `TextTheme` entre `flutter/material.dart` y `material_ui` '
              'al llamar a `GoogleFonts.*TextTheme(ThemeData...textTheme)` en `$fileOnly`.$sdkNoteEs '
              'La solución práctica es cambiar a `fontFamily: GoogleFonts.<fuente>().fontFamily` (que usa un String simple en lugar de TextTheme)$gradleTailEs',
        ),
        relevantLogLines: relevant,
        steps: [
          tr(
            'Clique em "Ver & Aplicar Correções" acima para substituir `textTheme: GoogleFonts.*TextTheme(...)` por `fontFamily: GoogleFonts.<fonte>().fontFamily` automaticamente em `$fileOnly`$step1TailPt',
            'Click "View & Apply Fixes" above to automatically replace `textTheme: GoogleFonts.*TextTheme(...)` with `fontFamily: GoogleFonts.<font>().fontFamily` in `$fileOnly`$step1TailEn',
            'Haz clic en "Ver y Aplicar Correcciones" arriba para reemplazar automáticamente `textTheme: GoogleFonts.*TextTheme(...)` por `fontFamily: GoogleFonts.<fuente>().fontFamily` en `$fileOnly`$step1TailEs',
          ),
          tr(
            'Ou, se preferir não usar Google Fonts no projeto, remova o pacote no terminal com `flutter pub remove google_fonts` e retire o import de `$fileOnly`.',
            'Or, if you prefer not to use Google Fonts in the project, remove the package in the terminal with `flutter pub remove google_fonts` and delete the import from `$fileOnly`.',
            'O, si prefieres no usar Google Fonts en el proyecto, elimina el paquete en la terminal con `flutter pub remove google_fonts` y quita la importación de `$fileOnly`.',
          ),
          tr(
            'Depois de aplicar a correção, clique em "Aplicar e Relançar no Celular".',
            'After applying the fix, click "Apply & Relaunch on Device".',
            'Después de aplicar la corrección, haz clic en "Aplicar y Relanzar en el Dispositivo".',
          ),
        ],
      );
    }

    final isMissingImport = lower.contains("target of uri doesn't exist") ||
        lower.contains('error when reading') ||
        lower.contains('not found:');

    final expLocPt = primaryLocation != null ? ' em `$primaryLocation`' : '';
    final expLocEn = primaryLocation != null ? ' in `$primaryLocation`' : '';
    final expLocEs = primaryLocation != null ? ' en `$primaryLocation`' : '';

    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.dartCompileError,
      isRuntimeCrash: false,
      title: primaryLocation != null
          ? tr(
              'Erro de compilação Dart em $primaryLocation',
              'Dart compilation error in $primaryLocation',
              'Error de compilación de Dart en $primaryLocation',
            )
          : tr(
              'Falha na compilação do código Dart',
              'Dart code compilation failed',
              'Error al compilar el código Dart',
            ),
      affectedLocation: primaryLocation,
      crashSummary: primaryMessage ?? 'Target kernel_snapshot_program failed',
      suggestedTerminalCommand: isMissingImport ? 'flutter pub get' : null,
      explanation: primaryMessage != null
          ? tr(
              'O compilador Dart encontrou um erro$expLocPt: $primaryMessage',
              'The Dart compiler encountered an error$expLocEn: $primaryMessage',
              'El compilador de Dart encontró un error$expLocEs: $primaryMessage',
            )
          : tr(
              'A compilação do código Dart falhou antes de empacotar o APK Android (`compileFlutterBuildDebug`).',
              'Dart code compilation failed before packaging the Android APK (`compileFlutterBuildDebug`).',
              'La compilación del código Dart falló antes de empaquetar el APK de Android (`compileFlutterBuildDebug`).',
            ),
      relevantLogLines: relevant,
      steps: [
        if (uniqueErrors.isNotEmpty)
          tr(
            'Erro(s) encontrado(s): ${uniqueErrors.join(" | ")}',
            'Error(s) found: ${uniqueErrors.join(" | ")}',
            'Error(es) encontrado(s): ${uniqueErrors.join(" | ")}',
          ),
        if (primaryLocation != null)
          tr(
            'Abra `$primaryLocation` para revisar a linha apontada.',
            'Open `$primaryLocation` to inspect the reported line.',
            'Abre `$primaryLocation` para revisar la línea indicada.',
          ),
        if (sdkMismatch != null)
          tr(
            'Aviso adicional detectado: atualize `compileSdk = ${sdkMismatch.requiredSdk}` em `${sdkMismatch.targetGradleFile}` (use o botão "Ver & Aplicar Correções" se disponível).',
            'Additional warning detected: update `compileSdk = ${sdkMismatch.requiredSdk}` in `${sdkMismatch.targetGradleFile}` (use the "View & Apply Fixes" button if available).',
            'Advertencia adicional detectada: actualiza `compileSdk = ${sdkMismatch.requiredSdk}` en `${sdkMismatch.targetGradleFile}` (usa el botón "Ver y Aplicar Correcciones" si está disponible).',
          ),
        if (isMissingImport)
          tr(
            'Execute `flutter pub get` para baixar dependências ou corrigir imports quebrados.',
            'Run `flutter pub get` to download dependencies or fix broken imports.',
            'Ejecuta `flutter pub get` para descargar dependencias o corregir importaciones rotas.',
          ),
        tr(
          'Use "Gerar Solução com IA" caso queira uma sugestão automática contextualizada no seu arquivo.',
          'Use "Generate AI Solution" if you want an automatic fix tailored to your file.',
          'Usa "Generar Solución con IA" si deseas una sugerencia automática contextualizada para tu archivo.',
        ),
      ],
    );
  }

  AndroidBuildDiagnostic? _classifyAndroidCompileSdkTooLow(
    List<String> logLines,
    String joined,
    String lower,
  ) {
    final sdkMismatch = extractAndroidCompileSdkMismatch(joined);
    if (sdkMismatch == null) return null;

    final pluginLabel = sdkMismatch.plugins.isNotEmpty
        ? sdkMismatch.plugins.join(', ')
        : tr('plugin Android', 'Android plugin', 'plugin de Android');
    final currentLabel =
        sdkMismatch.currentSdk ?? tr('atual', 'current', 'actual');

    return AndroidBuildDiagnostic(
      issueType: AndroidBuildIssueType.androidCompileSdkTooLow,
      isRuntimeCrash: false,
      title: tr(
        'Plugin ($pluginLabel) exige Android compileSdk ${sdkMismatch.requiredSdk} (projeto usa $currentLabel)',
        'Plugin ($pluginLabel) requires Android compileSdk ${sdkMismatch.requiredSdk} (project uses $currentLabel)',
        'El plugin ($pluginLabel) requiere Android compileSdk ${sdkMismatch.requiredSdk} (el proyecto usa $currentLabel)',
      ),
      affectedLocation: sdkMismatch.targetGradleFile,
      crashSummary: tr(
        '$pluginLabel requer Android SDK ${sdkMismatch.requiredSdk}, mas o projeto está compilando contra SDK $currentLabel.',
        '$pluginLabel requires Android SDK ${sdkMismatch.requiredSdk}, but the project is compiling against SDK $currentLabel.',
        '$pluginLabel requiere Android SDK ${sdkMismatch.requiredSdk}, pero el proyecto compila contra SDK $currentLabel.',
      ),
      explanation: tr(
        'O plugin `$pluginLabel` exige `compileSdk = ${sdkMismatch.requiredSdk}` no Gradle do Android '
            '(projeto usa SDK $currentLabel; versões mais novas do SDK Android são retrocompatíveis e não impedem o app de rodar em celulares mais antigos com `minSdk` menor).',
        'The plugin `$pluginLabel` requires `compileSdk = ${sdkMismatch.requiredSdk}` in Android Gradle '
            '(project uses SDK $currentLabel; newer Android SDK versions are backwards-compatible and do not prevent running on older phones with a lower `minSdk`).',
        'El plugin `$pluginLabel` exige `compileSdk = ${sdkMismatch.requiredSdk}` en el Gradle de Android '
            '(el proyecto usa SDK $currentLabel; las versiones más recientes de Android SDK son retrocompatibles y no impiden ejecutar la app en teléfonos antiguos con menor `minSdk`).',
      ),
      relevantLogLines: _extractRelevantLogWindow(
        logLines,
        RegExp(
          r'compileSdk|Android SDK \d+|compiles against Android SDK',
          caseSensitive: false,
        ),
      ),
      steps: [
        tr(
          'Clique em "Ver & Aplicar Correções" acima para ajustar `compileSdk = ${sdkMismatch.requiredSdk}` em `${sdkMismatch.targetGradleFile}` automaticamente.',
          'Click "View & Apply Fixes" above to automatically set `compileSdk = ${sdkMismatch.requiredSdk}` in `${sdkMismatch.targetGradleFile}`.',
          'Haz clic en "Ver y Aplicar Correcciones" arriba para ajustar `compileSdk = ${sdkMismatch.requiredSdk}` en `${sdkMismatch.targetGradleFile}` automáticamente.',
        ),
        tr(
          'Ou edite `${sdkMismatch.targetGradleFile}` manualmente dentro de `android { compileSdk = ${sdkMismatch.requiredSdk} }` e relance o app.',
          'Or edit `${sdkMismatch.targetGradleFile}` manually inside `android { compileSdk = ${sdkMismatch.requiredSdk} }` and relaunch the app.',
          'O edita `${sdkMismatch.targetGradleFile}` manualmente dentro de `android { compileSdk = ${sdkMismatch.requiredSdk} }` y relanza la app.',
        ),
      ],
    );
  }

  /// Extracts `name:` from `pubspec.yaml` when available so `package:<name>/...`
  /// frames resolve cleanly to `lib/...`.
  static String? extractPubspecPackageName(String? pubspecContent) {
    if (pubspecContent == null || pubspecContent.isEmpty) return null;
    final match = RegExp(
      r'^\s*name\s*:\s*([a-zA-Z0-9_]+)',
      multiLine: true,
    ).firstMatch(pubspecContent);
    return match?.group(1)?.trim();
  }

  /// Inspects failed build, install, or runtime logs together with locally
  /// installed JDKs, Ninja, MSVC host compilers, and project files.
  Future<AndroidBuildDiagnostic?> diagnoseBuildFailure(
    List<String> logLines, {
    String? projectPath,
  }) async {
    String? projectGradleVersion;
    String? projectPackageName;
    var hasAppCMakeLists = false;
    if (projectPath != null && projectPath.trim().isNotEmpty) {
      final cleanProj = projectPath.trim();
      final wrapperPath = _joinOsPath(
        _joinOsPath(_joinOsPath(cleanProj, 'android'), 'gradle'),
        _joinOsPath('wrapper', 'gradle-wrapper.properties'),
      );
      projectGradleVersion = extractGradleWrapperVersion(
        _readFileSync(wrapperPath),
      );

      final pubspecPath = _joinOsPath(cleanProj, 'pubspec.yaml');
      projectPackageName = extractPubspecPackageName(
        _readFileSync(pubspecPath),
      );

      final appCMakePath = _appCMakeListsPath(cleanProj);
      hasAppCMakeLists = _fileExists(appCMakePath);
    }

    final initial = classifyBuildFailureLogs(
      logLines,
      projectGradleVersion: projectGradleVersion,
      projectPackageName: projectPackageName,
      hasAppCMakeLists: hasAppCMakeLists,
    );
    if (initial == null) return null;

    if (initial.issueType == AndroidBuildIssueType.javaGradleIncompatibility) {
      final jdks = await discoverCompatibleJdks();
      return classifyBuildFailureLogs(
        logLines,
        availableCompatibleJdks: jdks,
        projectGradleVersion: projectGradleVersion,
        projectPackageName: projectPackageName,
        hasAppCMakeLists: hasAppCMakeLists,
      );
    }

    if (initial.issueType == AndroidBuildIssueType.cmakeBuildToolMissing) {
      final ninjas = await discoverLocalNinjaPaths();
      return classifyBuildFailureLogs(
        logLines,
        projectGradleVersion: projectGradleVersion,
        projectPackageName: projectPackageName,
        detectedNinjaPath: ninjas.isNotEmpty ? ninjas.first : null,
        hasAppCMakeLists: hasAppCMakeLists,
      );
    }

    if (initial.issueType ==
        AndroidBuildIssueType.cmakeMsvcEnvironmentMissing) {
      final vcvarsPath = await discoverVcvars64BatPath();
      final msvcEnv = vcvarsPath != null
          ? await _loadMsvcVcvarsEnvironment()
          : const <String, String>{};
      final hasLibs = msvcEnv.keys.any((k) => k.toUpperCase() == 'LIB');
      return classifyBuildFailureLogs(
        logLines,
        projectGradleVersion: projectGradleVersion,
        projectPackageName: projectPackageName,
        detectedMsvcCompilerPath: vcvarsPath,
        hasMsvcLibs: hasLibs,
        hasAppCMakeLists: hasAppCMakeLists,
      );
    }

    if (initial.issueType == AndroidBuildIssueType.cmakeHostCompilerMismatch) {
      final clPath = await discoverMsvcCompilerPath();
      return classifyBuildFailureLogs(
        logLines,
        projectGradleVersion: projectGradleVersion,
        projectPackageName: projectPackageName,
        detectedMsvcCompilerPath: clPath,
        hasAppCMakeLists: hasAppCMakeLists,
      );
    }

    return initial;
  }

  String _parentDir(String filePath) {
    final idx = filePath.lastIndexOf(RegExp(r'[/\\]'));
    return idx > 0 ? filePath.substring(0, idx) : '';
  }

  String _appCMakeListsPath(String projectPath) {
    return _joinOsPath(
      _joinOsPath(
        _joinOsPath(
          _joinOsPath(_joinOsPath(projectPath, 'android'), 'app'),
          'src',
        ),
        'main',
      ),
      _joinOsPath('cpp', 'CMakeLists.txt'),
    );
  }

  /// Merges [prioritizedDirs] ahead of existing [basePath] entries without duplicates.
  static String mergePathEntries(
    String? basePath,
    List<String> prioritizedDirs, {
    required bool isWindows,
  }) {
    final sep = isWindows ? ';' : ':';
    final result = <String>[];
    final seen = <String>{};

    void addEntry(String raw) {
      var trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      while (trimmed.length > 3 &&
          (trimmed.endsWith('\\') || trimmed.endsWith('/'))) {
        trimmed = trimmed.substring(0, trimmed.length - 1);
      }
      final key = isWindows ? trimmed.toLowerCase() : trimmed;
      if (seen.add(key)) {
        result.add(trimmed);
      }
    }

    for (final dir in prioritizedDirs) {
      addEntry(dir);
    }
    if (basePath != null && basePath.isNotEmpty) {
      for (final part in basePath.split(sep)) {
        addEntry(part);
      }
    }
    return result.join(sep);
  }

  String _expandWindowsEnvTokens(String input, Map<String, String> env) {
    final lowerLookup = <String, String>{};
    for (final entry in env.entries) {
      lowerLookup[entry.key.toLowerCase()] = entry.value;
    }
    return input.replaceAllMapped(RegExp(r'%([^%]+)%'), (m) {
      final token = m.group(1) ?? '';
      return lowerLookup[token.toLowerCase()] ?? m.group(0)!;
    });
  }

  Future<List<String>> _readFreshWindowsRegistryPath() async {
    if (!_isWindows || kIsWeb) return const [];
    final env = _environmentProvider();
    final collected = <String>[];

    const regKeys = <String>[
      r'HKCU\Environment',
      r'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment',
    ];

    for (final key in regKeys) {
      try {
        final res = await _processRunner(
            'reg',
            [
              'query',
              key,
              '/v',
              'Path',
            ],
            runInShell: false);
        if (res.exitCode != 0) continue;
        final match = RegExp(
          r'Path\s+REG_(?:EXPAND_)?SZ\s+(.+)',
          caseSensitive: false,
        ).firstMatch(res.stdout.toString());
        final raw = match?.group(1)?.trim();
        if (raw == null || raw.isEmpty) continue;
        for (final part in raw.split(';')) {
          final expanded = _expandWindowsEnvTokens(part, env);
          if (expanded.isNotEmpty) {
            collected.add(expanded);
          }
        }
      } catch (_) {}
    }

    return collected;
  }

  Future<String?> _findSdkRootQuick() async {
    final env = _environmentProvider();
    final candidates = <String>[
      if ((env['ANDROID_HOME'] ?? '').trim().isNotEmpty) env['ANDROID_HOME']!,
      if ((env['ANDROID_SDK_ROOT'] ?? '').trim().isNotEmpty)
        env['ANDROID_SDK_ROOT']!,
      if (_isWindows && (env['LOCALAPPDATA'] ?? '').trim().isNotEmpty)
        _joinOsPath(_joinOsPath(env['LOCALAPPDATA']!, 'Android'), 'Sdk'),
      if (_isWindows) r'C:\Android\Sdk',
      if (!_isWindows && (env['HOME'] ?? '').trim().isNotEmpty)
        _joinOsPath(env['HOME']!, 'Library/Android/sdk'),
      if (!_isWindows && (env['HOME'] ?? '').trim().isNotEmpty)
        _joinOsPath(env['HOME']!, 'Android/Sdk'),
    ];
    for (final c in candidates) {
      final clean = c.trim();
      if (clean.isNotEmpty && _dirExists(clean)) return clean;
    }
    final adbAndSdk = await _locateAdbAndSdk();
    return adbAndSdk.sdkPath;
  }

  /// Discovers locally installed `ninja` executables (WinGet, Android SDK CMake, PATH).
  Future<List<String>> discoverLocalNinjaPaths() async {
    if (kIsWeb) return const [];
    final env = _environmentProvider();
    final exeName = _isWindows ? 'ninja.exe' : 'ninja';
    final found = <String>[];
    final seen = <String>{};

    void checkDir(String? dirPath) {
      if (dirPath == null || dirPath.trim().isEmpty) return;
      final candidate = _joinOsPath(dirPath.trim(), exeName);
      if (_fileExists(candidate)) {
        final key = _isWindows ? candidate.toLowerCase() : candidate;
        if (seen.add(key)) {
          found.add(candidate);
        }
      }
    }

    if (_isWindows) {
      final localAppData = (env['LOCALAPPDATA'] ?? '').trim();
      if (localAppData.isNotEmpty) {
        checkDir(
          _joinOsPath(_joinOsPath(localAppData, 'Microsoft'), r'WinGet\Links'),
        );
        final packagesDir = _joinOsPath(
          _joinOsPath(localAppData, 'Microsoft'),
          r'WinGet\Packages',
        );
        if (_dirExists(packagesDir)) {
          for (final pkg in _listSubdirectories(packagesDir)) {
            if (pkg.toLowerCase().contains('ninja')) {
              checkDir(pkg);
            }
          }
        }
      }
      checkDir(r'C:\ProgramData\chocolatey\bin');
    } else {
      checkDir('/opt/homebrew/bin');
      checkDir('/usr/local/bin');
      checkDir('/usr/bin');
    }

    final sdkPath = await _findSdkRootQuick();
    if (sdkPath != null) {
      final cmakeRoot = _joinOsPath(sdkPath, 'cmake');
      if (_dirExists(cmakeRoot)) {
        final versions = List<String>.from(_listSubdirectories(cmakeRoot))
          ..sort((a, b) => _compareVersions(b, a));
        for (final verDir in versions) {
          checkDir(_joinOsPath(verDir, 'bin'));
        }
      }
    }

    final pathKey = env.containsKey('Path') ? 'Path' : 'PATH';
    final sep = _isWindows ? ';' : ':';
    for (final entry in (env[pathKey] ?? '').split(sep)) {
      checkDir(entry);
    }

    return found;
  }

  /// Discovers Android NDK `shader-tools` directories containing `glslc`.
  Future<List<String>> discoverNdkShaderToolDirs() async {
    if (kIsWeb) return const [];
    final sdkPath = await _findSdkRootQuick();
    if (sdkPath == null) return const [];

    final ndkRoot = _joinOsPath(sdkPath, 'ndk');
    if (!_dirExists(ndkRoot)) return const [];

    final found = <String>[];
    final ndkVersions = List<String>.from(_listSubdirectories(ndkRoot))
      ..sort((a, b) => _compareVersions(b, a));
    final glslcName = _isWindows ? 'glslc.exe' : 'glslc';
    final hostTags = _isWindows
        ? const ['windows-x86_64', 'windows-x64']
        : const ['darwin-x86_64', 'linux-x86_64'];

    for (final ndkDir in ndkVersions) {
      for (final tag in hostTags) {
        final dir = _joinOsPath(_joinOsPath(ndkDir, 'shader-tools'), tag);
        if (_fileExists(_joinOsPath(dir, glslcName))) {
          found.add(dir);
        }
      }
    }
    return found;
  }

  Future<String?> _findVisualStudioInstallPath() async {
    if (!_isWindows || kIsWeb) return null;
    final env = _environmentProvider();
    final pf86 = env['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)';
    final pf = env['ProgramFiles'] ?? r'C:\Program Files';

    final vswherePath = _joinOsPath(
      _joinOsPath(_joinOsPath(pf86, 'Microsoft Visual Studio'), 'Installer'),
      'vswhere.exe',
    );
    if (_fileExists(vswherePath)) {
      try {
        final res = await _processRunner(
            vswherePath,
            const [
              '-latest',
              '-products',
              '*',
              '-requires',
              'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
              '-property',
              'installationPath',
            ],
            runInShell: false);
        if (res.exitCode == 0) {
          final firstLine = res.stdout
              .toString()
              .split(RegExp(r'\r?\n'))
              .map((l) => l.trim())
              .firstWhere((l) => l.isNotEmpty, orElse: () => '');
          if (firstLine.isNotEmpty && _dirExists(firstLine)) {
            return firstLine;
          }
        }
      } catch (_) {}
    }

    for (final root in [pf86, pf]) {
      final vsRoot = _joinOsPath(root, 'Microsoft Visual Studio');
      if (!_dirExists(vsRoot)) continue;
      for (final year in const ['2022', '2019', '18']) {
        final yearDir = _joinOsPath(vsRoot, year);
        if (!_dirExists(yearDir)) continue;
        for (final edition in const [
          'BuildTools',
          'Community',
          'Professional',
          'Enterprise',
        ]) {
          final edDir = _joinOsPath(yearDir, edition);
          if (_dirExists(edDir)) return edDir;
        }
      }
    }

    return null;
  }

  /// Discovers Visual Studio `vcvars64.bat` if MSVC C++ tools are installed.
  Future<String?> discoverVcvars64BatPath() async {
    final vsPath = await _findVisualStudioInstallPath();
    if (vsPath == null) return null;
    final bat = _joinOsPath(
      _joinOsPath(_joinOsPath(vsPath, 'VC'), 'Auxiliary'),
      _joinOsPath('Build', 'vcvars64.bat'),
    );
    return _fileExists(bat) ? bat : null;
  }

  /// Discovers MSVC host compiler (`cl.exe`) on Windows if installed.
  Future<String?> discoverMsvcCompilerPath() async {
    if (!_isWindows || kIsWeb) return null;
    final vsPath = await _findVisualStudioInstallPath();
    if (vsPath == null) return null;

    final msvcRoot = _joinOsPath(_joinOsPath(vsPath, 'VC'), r'Tools\MSVC');
    if (!_dirExists(msvcRoot)) return null;
    final toolsets = List<String>.from(_listSubdirectories(msvcRoot))
      ..sort((a, b) => _compareVersions(b, a));
    for (final tsDir in toolsets) {
      final clPath = _joinOsPath(tsDir, r'bin\Hostx64\x64\cl.exe');
      if (_fileExists(clPath)) return clPath;
    }
    return null;
  }

  Future<Map<String, String>> _loadMsvcVcvarsEnvironment() async {
    if (!_isWindows || kIsWeb) return const {};
    if (_cachedMsvcEnv != null) return _cachedMsvcEnv!;

    final vcvars = await discoverVcvars64BatPath();
    if (vcvars == null) return const {};

    try {
      final res = await _processRunner(
          'cmd.exe',
          [
            '/c',
            'call',
            vcvars,
            '&&',
            'set',
          ],
          runInShell: false);
      if (res.exitCode != 0) return const {};

      const relevantKeys = <String>{
        'PATH',
        'INCLUDE',
        'LIB',
        'LIBPATH',
        'VSINSTALLDIR',
        'VCINSTALLDIR',
        'WINDOWSSDKDIR',
        'WINDOWSSDKVERSION',
        'WINDOWSSDKLIBVERSION',
        'UCRTVERSION',
        'VCTOOLSINSTALLDIR',
      };

      final captured = <String, String>{};
      for (final rawLine in res.stdout.toString().split(RegExp(r'\r?\n'))) {
        final eq = rawLine.indexOf('=');
        if (eq <= 0) continue;
        final key = rawLine.substring(0, eq).trim();
        final value = rawLine.substring(eq + 1);
        if (relevantKeys.contains(key.toUpperCase())) {
          captured[key] = value;
        }
      }
      if (captured.isNotEmpty) {
        _cachedMsvcEnv = captured;
      }
      return captured;
    } catch (_) {
      return const {};
    }
  }

  /// Builds an enriched process environment with fresh Registry `PATH`,
  /// discovered Ninja/glslc binaries, and (when available) MSVC `vcvars64`.
  Future<Map<String, String>> buildBuildEnvironment({
    bool includeMsvc = true,
  }) async {
    final env = Map<String, String>.from(_environmentProvider());
    if (kIsWeb) return env;

    final prioritizedDirs = <String>[];
    final ninjas = await discoverLocalNinjaPaths();
    for (final ninjaExe in ninjas) {
      final dir = _parentDir(ninjaExe);
      if (dir.isNotEmpty) prioritizedDirs.add(dir);
    }

    final shaderDirs = await discoverNdkShaderToolDirs();
    prioritizedDirs.addAll(shaderDirs);

    final pathKey = env.containsKey('Path')
        ? 'Path'
        : (env.containsKey('PATH') ? 'PATH' : 'PATH');

    if (_isWindows) {
      if (includeMsvc) {
        final msvcEnv = await _loadMsvcVcvarsEnvironment();
        for (final entry in msvcEnv.entries) {
          final upper = entry.key.toUpperCase();
          if (upper == 'PATH') {
            for (final seg in entry.value.split(';')) {
              final cleaned = seg.trim();
              if (cleaned.isNotEmpty) {
                prioritizedDirs.add(cleaned);
              }
            }
          } else {
            final existingKey = env.keys.firstWhere(
              (k) => k.toUpperCase() == upper,
              orElse: () => entry.key,
            );
            env[existingKey] = entry.value;
          }
        }
      }

      final regPathDirs = await _readFreshWindowsRegistryPath();
      prioritizedDirs.addAll(regPathDirs);
    }

    if (prioritizedDirs.isNotEmpty) {
      env[pathKey] = mergePathEntries(
        env[pathKey],
        prioritizedDirs,
        isWindows: _isWindows,
      );
    }

    return env;
  }

  /// Deletes AGP/CMake's generated `android/app/.cxx` directory so subsequent
  /// builds re-run toolchain detection cleanly with the updated environment.
  Future<bool> clearAndroidCxxCache(String projectPath) async {
    if (kIsWeb || projectPath.trim().isEmpty) return false;
    final cxxPath = _joinOsPath(
      _joinOsPath(_joinOsPath(projectPath.trim(), 'android'), 'app'),
      '.cxx',
    );
    if (!_dirExists(cxxPath)) return true;
    return _deleteDirectorySync(cxxPath);
  }

  /// Stops background Gradle daemons so subsequent builds spawn a fresh daemon
  /// inheriting FLRD's updated `INCLUDE`, `LIB`, `PATH`, Ninja, and `JAVA_HOME`.
  Future<bool> stopProjectGradleDaemons({String? projectPath}) async {
    if (kIsWeb) return false;
    _didStopStaleGradleDaemon = true;
    try {
      if (projectPath != null && projectPath.trim().isNotEmpty) {
        final androidDir = _joinOsPath(projectPath.trim(), 'android');
        final wrapperName = _isWindows ? 'gradlew.bat' : 'gradlew';
        final wrapperPath = _joinOsPath(androidDir, wrapperName);
        if (_fileExists(wrapperPath)) {
          final res = await _processRunner(
            wrapperPath,
            const ['--stop'],
            workingDirectory: androidDir,
            runInShell: _isWindows,
          ).timeout(const Duration(seconds: 8));
          if (res.exitCode == 0) return true;
        }
      }

      final fallback = await _processRunner(
              'gradle',
              const [
                '--stop',
              ],
              runInShell: _isWindows)
          .timeout(const Duration(seconds: 5));
      return fallback.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static const String _cmakeFixMarker =
      '# --- FLRD_WINDOWS_HOST_TOOLCHAIN_FIX ---';
  static const String _cmakeFixEndMarker =
      '# --- END FLRD_WINDOWS_HOST_TOOLCHAIN_FIX ---';

  /// Patches `android/app/src/main/cpp/CMakeLists.txt` idempotently so CMake
  /// cross-compiles host generators (like `ggml-vulkan` / `vulkan-shaders-gen`)
  /// with MSVC `cl.exe` and Android NDK `glslc.exe` instead of NDK `clang.exe`.
  Future<bool> applyWindowsHostToolchainCmakeFix(
    String projectPath, {
    String? msvcCompilerPath,
  }) async {
    if (kIsWeb || projectPath.trim().isEmpty) return false;
    final cmakePath = _appCMakeListsPath(projectPath.trim());
    final existing = _readFileSync(cmakePath);
    if (existing == null) return false;
    if (existing.contains(_cmakeFixMarker)) return true;

    final clPath = (msvcCompilerPath ?? await discoverMsvcCompilerPath())
        ?.replaceAll('\\', '/');
    final useCrLf = existing.contains('\r\n');
    final nl = useCrLf ? '\r\n' : '\n';

    final blockLines = <String>[
      _cmakeFixMarker,
      'if(CMAKE_HOST_WIN32 AND ANDROID)',
      if (clPath != null && clPath.isNotEmpty) ...[
        '    if(EXISTS "$clPath")',
        '        set(_flrd_cl_exe "$clPath")',
        '    endif()',
      ],
      '    if(NOT _flrd_cl_exe)',
      '        file(GLOB _flrd_msvc_cl',
      '            "C:/Program Files/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe"',
      '            "C:/Program Files (x86)/Microsoft Visual Studio/*/*/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe"',
      '        )',
      '        if(_flrd_msvc_cl)',
      '            list(SORT _flrd_msvc_cl)',
      '            list(REVERSE _flrd_msvc_cl)',
      '            list(GET _flrd_msvc_cl 0 _flrd_cl_exe)',
      '        endif()',
      '    endif()',
      '    if(_flrd_cl_exe)',
      '        set(HOST_C_COMPILER "\${_flrd_cl_exe}" CACHE FILEPATH "Host C compiler (FLRD)" FORCE)',
      '        set(HOST_CXX_COMPILER "\${_flrd_cl_exe}" CACHE FILEPATH "Host CXX compiler (FLRD)" FORCE)',
      '    endif()',
      '    set(_flrd_ndk_dir "\${ANDROID_NDK}")',
      '    if(NOT _flrd_ndk_dir AND CMAKE_ANDROID_NDK)',
      '        set(_flrd_ndk_dir "\${CMAKE_ANDROID_NDK}")',
      '    endif()',
      '    if(_flrd_ndk_dir)',
      '        find_program(_flrd_glslc',
      '            NAMES glslc glslc.exe',
      '            PATHS "\${_flrd_ndk_dir}/shader-tools/windows-x86_64" "\${_flrd_ndk_dir}/shader-tools/windows-x64"',
      '            NO_DEFAULT_PATH',
      '            NO_CMAKE_FIND_ROOT_PATH',
      '        )',
      '        if(_flrd_glslc)',
      '            set(Vulkan_GLSLC_EXECUTABLE "\${_flrd_glslc}" CACHE FILEPATH "Vulkan glslc (FLRD)" FORCE)',
      '        endif()',
      '    endif()',
      'endif()',
      _cmakeFixEndMarker,
    ];
    final fixBlock = blockLines.join(nl);

    final addSubdirMatch = RegExp(
      r'^[\t ]*add_subdirectory\s*\(',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(existing);

    String updated;
    if (addSubdirMatch != null) {
      final idx = addSubdirMatch.start;
      updated =
          '${existing.substring(0, idx)}$fixBlock$nl$nl${existing.substring(idx)}';
    } else {
      final projectMatch = RegExp(
        r'^[\t ]*project\s*\([^\n]*\)',
        multiLine: true,
        caseSensitive: false,
      ).firstMatch(existing);
      if (projectMatch != null) {
        final idx = projectMatch.end;
        updated =
            '${existing.substring(0, idx)}$nl$nl$fixBlock${existing.substring(idx)}';
      } else {
        updated = '$fixBlock$nl$nl$existing';
      }
    }

    return _writeFileSync(cmakePath, updated);
  }

  Future<({String? adbPath, String? sdkPath})> _locateAdbAndSdk() async {
    final env = _environmentProvider();
    final adbExe = _isWindows ? 'adb.exe' : 'adb';

    String? adbPath;
    String? sdkPath;

    final candidateSdkRoots = <String>[];
    void addSdkCandidate(String? raw) {
      final cleaned = raw?.trim();
      if (cleaned != null &&
          cleaned.isNotEmpty &&
          !candidateSdkRoots.contains(cleaned)) {
        candidateSdkRoots.add(cleaned);
      }
    }

    addSdkCandidate(env['ANDROID_HOME']);
    addSdkCandidate(env['ANDROID_SDK_ROOT']);

    if (_isWindows) {
      final localAppData = env['LOCALAPPDATA'];
      final userProfile = env['USERPROFILE'];
      if (localAppData != null && localAppData.isNotEmpty) {
        addSdkCandidate(
          _joinOsPath(_joinOsPath(localAppData, 'Android'), 'Sdk'),
        );
      }
      addSdkCandidate(r'C:\Android\Sdk');
      addSdkCandidate(r'C:\Android');
      if (userProfile != null && userProfile.isNotEmpty) {
        addSdkCandidate(
          _joinOsPath(_joinOsPath(userProfile, 'Android'), 'Sdk'),
        );
      }
    } else {
      final home = env['HOME'];
      if (home != null && home.isNotEmpty) {
        addSdkCandidate(_joinOsPath(home, 'Library/Android/sdk'));
        addSdkCandidate(_joinOsPath(home, 'Android/Sdk'));
      }
    }

    for (final root in candidateSdkRoots) {
      if (_dirExists(root)) {
        sdkPath ??= root;
        final candidateAdb = _joinOsPath(
          _joinOsPath(root, 'platform-tools'),
          adbExe,
        );
        if (_fileExists(candidateAdb)) {
          adbPath = candidateAdb;
          sdkPath = root;
          break;
        }
      }
    }

    // Fallback: locate `adb` in system PATH via `where.exe` / `which`.
    if (adbPath == null) {
      try {
        final locator = _isWindows ? 'where.exe' : 'which';
        final res = await _processRunner(
            locator,
            [
              'adb',
            ],
            runInShell: _isWindows);
        if (res.exitCode == 0) {
          final firstLine = res.stdout
              .toString()
              .split(RegExp(r'\r?\n'))
              .map((l) => l.trim())
              .firstWhere((l) => l.isNotEmpty, orElse: () => '');
          if (firstLine.isNotEmpty) {
            adbPath = firstLine;
            if (sdkPath == null) {
              final pathCtx = _isWindows ? p.windows : p.posix;
              final ptDir = pathCtx.dirname(firstLine);
              if (pathCtx.basename(ptDir).toLowerCase() == 'platform-tools') {
                sdkPath = pathCtx.dirname(ptDir);
              }
            }
          }
        }
      } catch (_) {}
    }

    return (adbPath: adbPath, sdkPath: sdkPath);
  }

  Future<bool> _checkJavaAvailable() async {
    try {
      final res = await _processRunner(
          'java',
          const [
            '-version',
          ],
          runInShell: _isWindows);
      if (res.exitCode == 0) return true;
    } catch (_) {}

    final env = _environmentProvider();
    final javaHome = env['JAVA_HOME'];
    final javaExe = _isWindows ? 'java.exe' : 'java';
    if (javaHome != null && javaHome.isNotEmpty) {
      if (_fileExists(_joinOsPath(_joinOsPath(javaHome, 'bin'), javaExe))) {
        return true;
      }
    }

    if (_isWindows) {
      const studioJbr =
          r'C:\Program Files\Android\Android Studio\jbr\bin\java.exe';
      if (_fileExists(studioJbr)) return true;
    }

    return false;
  }

  Future<List<AdbDeviceEntry>> _runAdbDevices(String adbPath) async {
    try {
      final res = await _processRunner(
          adbPath,
          const [
            'devices',
            '-l',
          ],
          runInShell: false);
      if (res.exitCode != 0) return const [];
      return parseAdbDevicesOutput(res.stdout.toString());
    } catch (_) {
      return const [];
    }
  }

  Future<List<WindowsUsbDeviceInfo>> _probeWindowsUsbDevices() async {
    const psScript = r'''
$ProgressPreference = 'SilentlyContinue'
$items = @(Get-CimInstance Win32_PnPEntity -Filter "DeviceID LIKE 'USB\\%'" | Where-Object { $_.Service -eq 'WINUSB' -or $_.Service -eq 'WUDFWpdMtp' -or $_.Name -match 'ADB|Android|Samsung|Galaxy|Pixel|Motorola|Xiaomi|Redmi|OnePlus|Phone|SM-' } | Select-Object Name, Status, ConfigManagerErrorCode, Service, DeviceID, @{N='CompatibleID';E={$_.CompatibleID}})
ConvertTo-Json -InputObject $items -Compress
''';
    try {
      final encoded = encodePowerShellScriptBase64(psScript);
      final res = await _processRunner(
          'powershell',
          [
            '-NoProfile',
            '-NonInteractive',
            '-EncodedCommand',
            encoded,
          ],
          runInShell: false);
      if (res.exitCode != 0) return const [];
      return parseWindowsUsbDevicesJson(res.stdout.toString());
    } catch (_) {
      return const [];
    }
  }

  /// Encodes a PowerShell script as UTF-16LE Base64 for `-EncodedCommand`.
  static String encodePowerShellScriptBase64(String script) {
    final codeUnits = script.codeUnits;
    final bytes = Uint8List(codeUnits.length * 2);
    for (var i = 0; i < codeUnits.length; i++) {
      bytes[i * 2] = codeUnits[i] & 0xFF;
      bytes[i * 2 + 1] = (codeUnits[i] >> 8) & 0xFF;
    }
    return base64Encode(bytes);
  }

  /// Parses `adb devices -l` stdout lines into structured [AdbDeviceEntry] items.
  static List<AdbDeviceEntry> parseAdbDevicesOutput(String rawStdout) {
    final entries = <AdbDeviceEntry>[];
    final lineRegex = RegExp(
      r'^(\S+)\s+(device|unauthorized|offline|authorizing|no permissions|recovery|sideload|bootloader)\b(.*)$',
    );
    final modelRegex = RegExp(r'\bmodel:(\S+)');

    for (final rawLine in rawStdout.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty ||
          line.startsWith('*') ||
          line.toLowerCase().startsWith('list of devices')) {
        continue;
      }

      final match = lineRegex.firstMatch(line);
      if (match == null) continue;

      final serial = match.group(1)!;
      final state = match.group(2)!;
      final details = match.group(3) ?? '';
      final modelRaw = modelRegex.firstMatch(details)?.group(1);
      final model = modelRaw?.replaceAll('_', ' ');

      entries.add(
        AdbDeviceEntry(
          serial: serial,
          state: state,
          model: model,
          rawLine: line,
        ),
      );
    }

    return entries;
  }

  /// Parses JSON returned by the Windows `Win32_PnPEntity` CIM query.
  static List<WindowsUsbDeviceInfo> parseWindowsUsbDevicesJson(
    String rawStdout,
  ) {
    final trimmed = rawStdout.trim();
    if (trimmed.isEmpty) return const [];

    // Locate the outermost JSON array or object in case PowerShell emits CLIXML/progress preamble.
    String? jsonSlice;
    final arrStart = trimmed.indexOf('[');
    final arrEnd = trimmed.lastIndexOf(']');
    if (arrStart != -1 && arrEnd > arrStart) {
      jsonSlice = trimmed.substring(arrStart, arrEnd + 1);
    } else {
      final objStart = trimmed.indexOf('{');
      final objEnd = trimmed.lastIndexOf('}');
      if (objStart != -1 && objEnd > objStart) {
        jsonSlice = trimmed.substring(objStart, objEnd + 1);
      }
    }
    if (jsonSlice == null) return const [];

    try {
      final decoded = jsonDecode(jsonSlice);
      final rawList = decoded is List
          ? decoded
          : (decoded is Map ? [decoded] : const <Object?>[]);

      final results = <WindowsUsbDeviceInfo>[];
      for (final item in rawList) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);

        final compatibleIds = <String>[];
        final rawCompat = map['CompatibleID'];
        if (rawCompat is List) {
          compatibleIds.addAll(rawCompat.map((e) => e.toString()));
        } else if (rawCompat is Map && rawCompat['value'] is List) {
          compatibleIds.addAll(
            (rawCompat['value'] as List).map((e) => e.toString()),
          );
        } else if (rawCompat is String && rawCompat.isNotEmpty) {
          compatibleIds.add(rawCompat);
        }

        final rawErrCode = map['ConfigManagerErrorCode'];
        final errorCode = rawErrCode is int
            ? rawErrCode
            : int.tryParse(rawErrCode?.toString() ?? '') ?? 0;

        results.add(
          WindowsUsbDeviceInfo(
            name: (map['Name'] ?? '').toString().trim(),
            status: (map['Status'] ?? '').toString().trim(),
            errorCode: errorCode,
            service: (map['Service'] ?? '').toString().trim(),
            deviceId: (map['DeviceID'] ?? '').toString().trim(),
            compatibleIds: compatibleIds,
          ),
        );
      }
      return results;
    } catch (_) {
      return const [];
    }
  }

  /// Builds a comprehensive, human-friendly diagnosis from collected probe results.
  static AndroidConnectionDiagnostic buildConnectionDiagnostic({
    required List<ConnectedAndroidDevice> devices,
    String? adbPath,
    String? discoveredSdkPath,
    bool hasJava = false,
    List<AdbDeviceEntry> adbDevices = const [],
    List<WindowsUsbDeviceInfo> usbDevices = const [],
    bool isWindows = true,
  }) {
    if (devices.isNotEmpty) {
      return AndroidConnectionDiagnostic(
        devices: devices,
        issueType: AndroidConnectionIssueType.none,
        title: tr(
          '${devices.length} aparelho(s) Android pronto(s)',
          '${devices.length} Android device(s) ready',
          '${devices.length} dispositivo(s) Android listo(s)',
        ),
        summary: tr(
          'Dispositivo pronto para depuração em tempo real.',
          'Device ready for live debugging.',
          'Dispositivo listo para depuración en tiempo real.',
        ),
        adbPath: adbPath,
        discoveredSdkPath: discoveredSdkPath,
        hasJava: hasJava,
      );
    }

    final adbUsb = usbDevices.where((d) => d.isAdbInterface).toList();
    final phoneUsb =
        usbDevices.where((d) => !d.isAdbInterface && d.isPhoneLike).toList();

    final primaryAdbUsb = adbUsb.isNotEmpty ? adbUsb.first : null;
    final matchingPhoneUsb = _findMatchingPhoneSibling(
      adbInterface: primaryAdbUsb,
      phoneDevices: phoneUsb,
    );

    final usbLabel = _formatDetectedUsbLabel(
      adbInterface: primaryAdbUsb,
      phoneSibling: matchingPhoneUsb,
    );
    final isSamsungUsb =
        (matchingPhoneUsb?.vidPidKey?.contains('04E8') ?? false) ||
            (primaryAdbUsb?.vidPidKey?.contains('04E8') ?? false) ||
            (usbLabel?.toLowerCase().contains('samsung') ?? false) ||
            (usbLabel?.toLowerCase().contains('s25') ?? false) ||
            (usbLabel?.toLowerCase().contains('galaxy') ?? false);

    final checks = <AndroidEnvironmentCheck>[
      if (isWindows)
        AndroidEnvironmentCheck(
          label: tr(
            'Celular na USB (Windows)',
            'Phone on USB (Windows)',
            'Teléfono en USB (Windows)',
          ),
          status: (primaryAdbUsb != null || matchingPhoneUsb != null)
              ? DiagnosticCheckStatus.ok
              : DiagnosticCheckStatus.warning,
          detail: (matchingPhoneUsb != null)
              ? tr(
                  '${matchingPhoneUsb.name} detectado',
                  '${matchingPhoneUsb.name} detected',
                  '${matchingPhoneUsb.name} detectado',
                )
              : (primaryAdbUsb != null
                  ? tr(
                      '${primaryAdbUsb.name} detectado',
                      '${primaryAdbUsb.name} detected',
                      '${primaryAdbUsb.name} detectado',
                    )
                  : tr(
                      'Nenhum celular Android visto na porta USB',
                      'No Android phone seen on the USB port',
                      'No se detectó ningún teléfono Android en el puerto USB',
                    )),
        ),
      if (isWindows)
        AndroidEnvironmentCheck(
          label: tr(
            'Depuração USB (Interface ADB)',
            'USB Debugging (ADB Interface)',
            'Depuración USB (Interfaz ADB)',
          ),
          status: primaryAdbUsb == null
              ? (matchingPhoneUsb != null
                  ? DiagnosticCheckStatus.error
                  : DiagnosticCheckStatus.warning)
              : (primaryAdbUsb.isHealthy
                  ? DiagnosticCheckStatus.ok
                  : DiagnosticCheckStatus.error),
          detail: primaryAdbUsb == null
              ? (matchingPhoneUsb != null
                  ? tr(
                      'Interface ADB ausente (Depuração USB desligada ou modo só carregamento)',
                      'ADB interface missing (USB Debugging off or charge-only mode)',
                      'Interfaz ADB ausente (Depuración USB desactivada o modo solo carga)',
                    )
                  : tr(
                      'Aguardando aparelho com Depuração USB ativa',
                      'Waiting for a device with USB Debugging enabled',
                      'Esperando dispositivo con Depuración USB activa',
                    ))
              : (primaryAdbUsb.isHealthy
                  ? tr(
                      'Interface ADB ativa no Windows (${primaryAdbUsb.service})',
                      'ADB interface active on Windows (${primaryAdbUsb.service})',
                      'Interfaz ADB activa en Windows (${primaryAdbUsb.service})',
                    )
                  : tr(
                      'Erro no driver USB (${primaryAdbUsb.status}, código ${primaryAdbUsb.errorCode})',
                      'USB driver error (${primaryAdbUsb.status}, code ${primaryAdbUsb.errorCode})',
                      'Error en el controlador USB (${primaryAdbUsb.status}, código ${primaryAdbUsb.errorCode})',
                    )),
        ),
      AndroidEnvironmentCheck(
        label: 'Android SDK & ADB (adb.exe)',
        status: adbPath != null
            ? DiagnosticCheckStatus.ok
            : (discoveredSdkPath != null
                ? DiagnosticCheckStatus.warning
                : DiagnosticCheckStatus.error),
        detail: adbPath != null
            ? tr(
                'Encontrado em $adbPath',
                'Found at $adbPath',
                'Encontrado en $adbPath',
              )
            : (discoveredSdkPath != null
                ? tr(
                    'SDK em $discoveredSdkPath, mas falta Platform-Tools (adb.exe)',
                    'SDK at $discoveredSdkPath, but Platform-Tools (adb.exe) is missing',
                    'SDK en $discoveredSdkPath, pero falta Platform-Tools (adb.exe)',
                  )
                : tr(
                    'Não encontrado no sistema (Android SDK ausente)',
                    'Not found on system (Android SDK missing)',
                    'No encontrado en el sistema (falta Android SDK)',
                  )),
      ),
      AndroidEnvironmentCheck(
        label: tr(
          'Java JDK (Compilação Gradle)',
          'Java JDK (Gradle Build)',
          'Java JDK (Compilación Gradle)',
        ),
        status:
            hasJava ? DiagnosticCheckStatus.ok : DiagnosticCheckStatus.warning,
        detail: hasJava
            ? tr(
                'Java disponível no ambiente',
                'Java available in the environment',
                'Java disponible en el entorno',
              )
            : tr(
                'Java JDK não encontrado (necessário para compilar no aparelho)',
                'Java JDK not found (required to compile for the device)',
                'Java JDK no encontrado (necesario para compilar en el dispositivo)',
              ),
      ),
    ];

    // 1. ADB found an unauthorized device waiting for RSA prompt approval.
    final unauthList = adbDevices.where((d) => d.isUnauthorized).toList();
    if (unauthList.isNotEmpty) {
      final target = unauthList.first;
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.unauthorized,
        title: tr(
          'Autorize a Depuração USB na tela do aparelho',
          'Authorize USB Debugging on the device screen',
          'Autoriza la Depuración USB en la pantalla del dispositivo',
        ),
        summary: tr(
          'O PC e o ADB já enxergaram ${target.displayName}, mas ele está aguardando você aceitar a chave RSA na tela do celular.',
          'The PC and ADB already see ${target.displayName}, but it is waiting for you to accept the RSA key prompt on the phone screen.',
          'El PC y ADB ya detectaron ${target.displayName}, pero está esperando que aceptes la clave RSA en la pantalla del teléfono.',
        ),
        steps: [
          tr(
            'Desbloqueie a tela do seu celular Android agora.',
            'Unlock your Android phone screen now.',
            'Desbloquea la pantalla de tu teléfono Android ahora.',
          ),
          tr(
            'Toque em "Permitir" na janela "Permitir depuração USB?" (marque "Sempre permitir a partir deste computador").',
            'Tap "Allow" on the "Allow USB debugging?" dialog (check "Always allow from this computer").',
            'Toca "Permitir" en la ventana "¿Permitir depuración USB?" (marca "Permitir siempre desde esta computadora").',
          ),
          tr(
            'Se a janela não apareceu: vá em Opções do desenvolvedor > Revogar autorizações de depuração USB e reconecte o cabo.',
            'If the prompt did not appear: go to Developer Options > Revoke USB debugging authorizations and reconnect the cable.',
            'Si la ventana no apareció: ve a Opciones de desarrollador > Revocar autorizaciones de depuración USB y reconecta el cable.',
          ),
          tr(
            'Clique em "Testar Conexão Novamente" aqui no FLRD.',
            'Click "Test Connection Again" here in FLRD.',
            'Haz clic en "Probar Conexión de Nuevo" aquí en FLRD.',
          ),
        ],
        checks: [
          ...checks,
          AndroidEnvironmentCheck(
            label: tr(
              'Autorização ADB no aparelho',
              'ADB authorization on device',
              'Autorización ADB en el dispositivo',
            ),
            status: DiagnosticCheckStatus.error,
            detail: tr(
              '${target.displayName} está como "unauthorized"',
              '${target.displayName} is reported as "unauthorized"',
              '${target.displayName} aparece como "unauthorized"',
            ),
          ),
        ],
        detectedUsbDeviceName: usbLabel ?? target.displayName,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
      );
    }

    // 2. ADB found an offline device.
    final offlineList = adbDevices.where((d) => d.isOffline).toList();
    if (offlineList.isNotEmpty) {
      final target = offlineList.first;
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.offline,
        title: tr(
          'Aparelho desconectado / Offline no ADB',
          'Device disconnected / Offline in ADB',
          'Dispositivo desconectado / Offline en ADB',
        ),
        summary: tr(
          'O ${target.displayName} apareceu no ADB como offline. Normalmente ocorre por cabo USB instável ou modo de conexão USB.',
          '${target.displayName} appeared in ADB as offline. This is usually caused by an unstable USB cable or USB connection mode.',
          '${target.displayName} apareció en ADB como offline. Normalmente ocurre por un cable USB inestable o por el modo de conexión USB.',
        ),
        steps: [
          tr(
            'Desconecte o cabo USB e ligue em outra porta USB direta do computador (evite hubs ou adaptadores soltos).',
            'Unplug the USB cable and plug it into another direct USB port on the computer (avoid hubs or loose adapters).',
            'Desconecta el cable USB y conéctalo a otro puerto USB directo del ordenador (evita hubs o adaptadores flojos).',
          ),
          tr(
            'Na notificação USB do celular, selecione "Transferência de arquivos / Android Auto" (MTP).',
            'In the phone\'s USB notification, select "File Transfer / Android Auto" (MTP).',
            'En la notificación USB del teléfono, selecciona "Transferencia de archivos / Android Auto" (MTP).',
          ),
          tr(
            'Desative e reative a chave "Depuração USB" em Opções do desenvolvedor.',
            'Toggle "USB Debugging" off and back on in Developer Options.',
            'Desactiva y vuelve a activar "Depuración USB" en Opciones de desarrollador.',
          ),
          tr(
            'Clique em "Testar Conexão Novamente".',
            'Click "Test Connection Again".',
            'Haz clic en "Probar Conexión de Nuevo".',
          ),
        ],
        checks: [
          ...checks,
          AndroidEnvironmentCheck(
            label: tr(
              'Autorização ADB no aparelho',
              'ADB authorization on device',
              'Autorización ADB en el dispositivo',
            ),
            status: DiagnosticCheckStatus.warning,
            detail: tr(
              '${target.displayName} está como "offline"',
              '${target.displayName} is reported as "offline"',
              '${target.displayName} aparece como "offline"',
            ),
          ),
        ],
        detectedUsbDeviceName: usbLabel ?? target.displayName,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
        suggestedCommand: 'adb kill-server; adb start-server',
      );
    }

    // 3. ADB sees a ready device, yet `flutter devices` returned 0 -> Flutter SDK config/licenses issue.
    final readyAdb = adbDevices.where((d) => d.isReady).toList();
    if (readyAdb.isNotEmpty) {
      final target = readyAdb.first;
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.adbReadyFlutterBlocked,
        title: tr(
          'Aparelho detectado no ADB, mas bloqueado no Flutter',
          'Device detected in ADB, but blocked in Flutter',
          'Dispositivo detectado en ADB, pero bloqueado en Flutter',
        ),
        summary: tr(
          'O ADB já comunicou com ${target.displayName}, porém o Flutter não conseguiu listar o aparelho por configuração pendente do SDK ou licenças.',
          'ADB already communicated with ${target.displayName}, but Flutter could not list the device due to pending SDK configuration or licenses.',
          'ADB ya se comunicó con ${target.displayName}, pero Flutter no pudo listar el dispositivo por configuración pendiente del SDK o licencias.',
        ),
        steps: [
          if (discoveredSdkPath != null)
            tr(
              'Clique em "Configurar SDK no Flutter" abaixo para vincular "$discoveredSdkPath".',
              'Click "Configure SDK in Flutter" below to link "$discoveredSdkPath".',
              'Haz clic en "Configurar SDK en Flutter" abajo para vincular "$discoveredSdkPath".',
            )
          else
            tr(
              'Configure o caminho do Android SDK com: flutter config --android-sdk <caminho>',
              'Configure the Android SDK path with: flutter config --android-sdk <path>',
              'Configura la ruta del Android SDK con: flutter config --android-sdk <ruta>',
            ),
          tr(
            'Aceite as licenças Android executando: flutter doctor --android-licenses',
            'Accept Android licenses by running: flutter doctor --android-licenses',
            'Acepta las licencias de Android ejecutando: flutter doctor --android-licenses',
          ),
          if (!hasJava)
            tr(
              'Instale o Java JDK 17 para permitir compilar o app no aparelho.',
              'Install Java JDK 17 so the app can be compiled for the device.',
              'Instala Java JDK 17 para permitir compilar la app en el dispositivo.',
            ),
          tr(
            'Abra o Android Studio > SDK Manager > SDK Tools e marque "Android SDK Command-line Tools (latest)".',
            'Open Android Studio > SDK Manager > SDK Tools and check "Android SDK Command-line Tools (latest)".',
            'Abre Android Studio > SDK Manager > SDK Tools y marca "Android SDK Command-line Tools (latest)".',
          ),
        ],
        checks: [
          ...checks,
          AndroidEnvironmentCheck(
            label: tr(
              'Autorização ADB no aparelho',
              'ADB authorization on device',
              'Autorización ADB en el dispositivo',
            ),
            status: DiagnosticCheckStatus.ok,
            detail: tr(
              '${target.displayName} autorizado no ADB',
              '${target.displayName} authorized in ADB',
              '${target.displayName} autorizado en ADB',
            ),
          ),
        ],
        detectedUsbDeviceName: usbLabel ?? target.displayName,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
        suggestedCommand: discoveredSdkPath != null
            ? 'flutter config --android-sdk "$discoveredSdkPath"; flutter doctor --android-licenses'
            : 'flutter doctor --android-licenses',
      );
    }

    // 4. Windows sees an active ADB USB Interface (exact S25 Ultra case!), but `adb.exe` / SDK is missing!
    if (adbPath == null && primaryAdbUsb != null) {
      final hasSdkWithoutPlatformTools = discoveredSdkPath != null;
      final usbName = usbLabel ?? primaryAdbUsb.name;
      final missingComponent = hasSdkWithoutPlatformTools
          ? 'Platform-Tools (adb.exe)'
          : 'Android SDK (adb.exe)';
      final javaTailPt = hasJava ? '' : ' nem o Java JDK';
      final javaTailEn = hasJava ? '' : ' or Java JDK';
      final javaTailEs = hasJava ? '' : ' ni Java JDK';
      return AndroidConnectionDiagnostic(
        issueType: hasSdkWithoutPlatformTools
            ? AndroidConnectionIssueType.unconfiguredSdkFound
            : AndroidConnectionIssueType.usbInterfaceWithoutSdk,
        title: hasSdkWithoutPlatformTools
            ? tr(
                'SDK encontrado sem Platform-Tools (adb.exe)',
                'SDK found without Platform-Tools (adb.exe)',
                'SDK encontrado sin Platform-Tools (adb.exe)',
              )
            : tr(
                'Celular conectado com Depuração USB, mas falta o Android SDK / ADB',
                'Phone connected with USB Debugging, but Android SDK / ADB is missing',
                'Teléfono conectado con Depuración USB, pero falta Android SDK / ADB',
              ),
        summary: tr(
          'O Windows já detectou "$usbName" com Depuração USB ativa, mas o computador ainda não possui o $missingComponent$javaTailPt instalado.',
          'Windows already detected "$usbName" with USB Debugging enabled, but this computer does not yet have $missingComponent$javaTailEn installed.',
          'Windows ya detectó "$usbName" con Depuración USB activa, pero este equipo aún no tiene instalado $missingComponent$javaTailEs.',
        ),
        steps: hasSdkWithoutPlatformTools
            ? [
                tr(
                  'Abra o Android Studio > Settings > Android SDK > aba "SDK Tools".',
                  'Open Android Studio > Settings > Android SDK > "SDK Tools" tab.',
                  'Abre Android Studio > Settings > Android SDK > pestaña "SDK Tools".',
                ),
                tr(
                  'Marque "Android SDK Platform-Tools" e "Android SDK Command-line Tools (latest)" e clique em Apply.',
                  'Check "Android SDK Platform-Tools" and "Android SDK Command-line Tools (latest)" and click Apply.',
                  'Marca "Android SDK Platform-Tools" y "Android SDK Command-line Tools (latest)" y haz clic en Apply.',
                ),
                tr(
                  'Se precisar, clique em "Configurar SDK no Flutter" para apontar para "$discoveredSdkPath".',
                  'If needed, click "Configure SDK in Flutter" to point to "$discoveredSdkPath".',
                  'Si hace falta, haz clic en "Configurar SDK en Flutter" para apuntar a "$discoveredSdkPath".',
                ),
                tr(
                  'Depois volte e clique em "Testar Conexão Novamente".',
                  'Then come back and click "Test Connection Again".',
                  'Luego vuelve y haz clic en "Probar Conexión de Nuevo".',
                ),
              ]
            : [
                tr(
                  'Instale o Android Studio (ele baixa o Android SDK + adb.exe) e o Java JDK 17 — você pode usar o comando PowerShell pronto abaixo ou o botão de download.',
                  'Install Android Studio (it downloads the Android SDK + adb.exe) and Java JDK 17 — you can use the ready PowerShell command below or the download button.',
                  'Instala Android Studio (descarga Android SDK + adb.exe) y Java JDK 17 — puedes usar el comando de PowerShell abajo o el botón de descarga.',
                ),
                tr(
                  'Abra o Android Studio uma vez e conclua o assistente inicial ("Standard") para baixar o SDK automaticamente.',
                  'Open Android Studio once and finish the initial ("Standard") wizard to download the SDK automatically.',
                  'Abre Android Studio una vez y completa el asistente inicial ("Standard") para descargar el SDK automáticamente.',
                ),
                tr(
                  'Aceite as licenças rodando no terminal: flutter doctor --android-licenses',
                  'Accept licenses by running in the terminal: flutter doctor --android-licenses',
                  'Acepta las licencias ejecutando en la terminal: flutter doctor --android-licenses',
                ),
                tr(
                  'Com o cabo conectado, desbloqueie o celular e toque em "Permitir depuração USB?".',
                  'With the cable connected, unlock the phone and tap "Allow USB debugging?".',
                  'Con el cable conectado, desbloquea el teléfono y toca "¿Permitir depuración USB?".',
                ),
              ],
        checks: checks,
        detectedUsbDeviceName: usbLabel,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
        suggestedCommand: hasSdkWithoutPlatformTools
            ? 'flutter config --android-sdk "$discoveredSdkPath"'
            : 'winget install -e --id Google.AndroidStudio; winget install -e --id EclipseAdoptium.Temurin.17.JDK',
        actionUrl: 'https://developer.android.com/studio',
        actionUrlLabel: tr(
          'Baixar Android Studio',
          'Download Android Studio',
          'Descargar Android Studio',
        ),
      );
    }

    // 5. `adb.exe` IS installed, Windows sees ADB Interface, yet `adb devices` returned nothing -> OEM USB Driver or cable/port!
    if (adbPath != null && primaryAdbUsb != null) {
      final usbName = usbLabel ?? primaryAdbUsb.name;
      final driverErrPt = !primaryAdbUsb.isHealthy
          ? ' Há erro de driver (código ${primaryAdbUsb.errorCode}).'
          : '';
      final driverErrEn = !primaryAdbUsb.isHealthy
          ? ' There is a driver error (code ${primaryAdbUsb.errorCode}).'
          : '';
      final driverErrEs = !primaryAdbUsb.isHealthy
          ? ' Hay un error de controlador (código ${primaryAdbUsb.errorCode}).'
          : '';
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.driverOrUsbModeSuspected,
        title: tr(
          'Interface ADB detectada, mas o ADB não respondeu',
          'ADB interface detected, but ADB did not respond',
          'Interfaz ADB detectada, pero ADB no respondió',
        ),
        summary: tr(
          'O Windows enxergou "$usbName" na USB, mas o adb.exe não listou o aparelho.$driverErrPt',
          'Windows detected "$usbName" over USB, but adb.exe did not list the device.$driverErrEn',
          'Windows detectó "$usbName" por USB, pero adb.exe no listó el dispositivo.$driverErrEs',
        ),
        steps: [
          if (isSamsungUsb)
            tr(
              'Instale o Samsung Android USB Driver oficial para Windows (muitas vezes o driver genérico WinUSB não conclui a mão dupla com aparelhos Galaxy).',
              'Install the official Samsung Android USB Driver for Windows (the generic WinUSB driver often fails handshaking with Galaxy devices).',
              'Instala el controlador oficial Samsung Android USB Driver para Windows (a menudo el controlador genérico WinUSB falla con dispositivos Galaxy).',
            )
          else
            tr(
              'Instale ou atualize o Driver USB oficial do fabricante (ou Google USB Driver).',
              'Install or update the manufacturer\'s official USB Driver (or Google USB Driver).',
              'Instala o actualiza el controlador USB oficial del fabricante (o Google USB Driver).',
            ),
          tr(
            'Mude a conexão USB no celular para "Transferência de arquivos" (MTP) em vez de "Carregamento apenas".',
            'Switch the phone\'s USB connection to "File Transfer" (MTP) instead of "Charging only".',
            'Cambia la conexión USB del teléfono a "Transferencia de archivos" (MTP) en lugar de "Solo carga".',
          ),
          tr(
            'Teste outro cabo USB de dados (cabos só de energia falham) e porta USB direta no PC.',
            'Try another data-capable USB cable (power-only cables fail) and a direct USB port on the PC.',
            'Prueba otro cable USB de datos (los cables solo de carga fallan) y un puerto USB directo del PC.',
          ),
          tr(
            'Reinicie o servidor ADB com: adb kill-server; adb start-server',
            'Restart the ADB server with: adb kill-server; adb start-server',
            'Reinicia el servidor ADB con: adb kill-server; adb start-server',
          ),
        ],
        checks: checks,
        detectedUsbDeviceName: usbLabel,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
        suggestedCommand: 'adb kill-server; adb start-server',
        actionUrl: isSamsungUsb
            ? 'https://developer.samsung.com/android-usb-driver'
            : 'https://developer.android.com/studio/run/win-usb',
        actionUrlLabel: isSamsungUsb
            ? tr(
                'Baixar Driver USB Samsung',
                'Download Samsung USB Driver',
                'Descargar Driver USB Samsung',
              )
            : tr(
                'Guia Driver USB Google',
                'Google USB Driver Guide',
                'Guía del Driver USB de Google',
              ),
      );
    }

    // 6. Windows sees a phone (MTP/WPD) WITHOUT any ADB interface!
    if (primaryAdbUsb == null && matchingPhoneUsb != null) {
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.usbPhoneWithoutAdbInterface,
        title: tr(
          'Celular conectado na USB sem Depuração ADB ativa',
          'Phone connected on USB without ADB Debugging enabled',
          'Teléfono conectado por USB sin Depuración ADB activa',
        ),
        summary: tr(
          'O Windows reconheceu "${matchingPhoneUsb.name}" apenas como armazenamento de arquivos (MTP), sem a interface de depuração ADB.',
          'Windows recognized "${matchingPhoneUsb.name}" only as file storage (MTP), without the ADB debugging interface.',
          'Windows reconoció "${matchingPhoneUsb.name}" solo como almacenamiento de archivos (MTP), sin la interfaz de depuración ADB.',
        ),
        steps: [
          tr(
            'No celular, vá em Configurações > Sobre o telefone > Informações do software e toque 7 vezes em "Número de compilação".',
            'On the phone, go to Settings > About phone > Software information and tap "Build number" 7 times.',
            'En el teléfono, ve a Ajustes > Acerca del teléfono > Información del software y toca 7 veces "Número de compilación".',
          ),
          tr(
            'Entre em Configurações > Opções do desenvolvedor e ative "Depuração USB".',
            'Go to Settings > Developer options and enable "USB debugging".',
            'Entra en Ajustes > Opciones de desarrollador y activa "Depuración USB".',
          ),
          tr(
            'Na notificação USB do celular, confirme o modo "Transferência de arquivos / Android Auto".',
            'In the phone\'s USB notification, confirm "File Transfer / Android Auto" mode.',
            'En la notificación USB del teléfono, confirma el modo "Transferencia de archivos / Android Auto".',
          ),
          tr(
            'Desconecte e reconecte o cabo USB (aceite o popup RSA na tela se aparecer).',
            'Unplug and reconnect the USB cable (accept the RSA prompt on the screen if it appears).',
            'Desconecta y vuelve a conectar el cable USB (acepta el aviso RSA en pantalla si aparece).',
          ),
        ],
        checks: checks,
        detectedUsbDeviceName: matchingPhoneUsb.name,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
      );
    }

    // 7. No USB ADB/phone interface AND missing Android SDK/ADB altogether!
    if (adbPath == null) {
      final javaTailPt = hasJava ? '' : ' nem o Java JDK';
      final javaTailEn = hasJava ? '' : ' or Java JDK';
      final javaTailEs = hasJava ? '' : ' ni Java JDK';
      return AndroidConnectionDiagnostic(
        issueType: AndroidConnectionIssueType.missingAndroidSdk,
        title: tr(
          'Android SDK e ADB não encontrados neste computador',
          'Android SDK and ADB not found on this computer',
          'Android SDK y ADB no encontrados en este equipo',
        ),
        summary: tr(
          'Este PC ainda não tem o Android SDK (adb.exe)$javaTailPt configurado para detectar ou compilar apps em celulares Android.',
          'This computer does not yet have Android SDK (adb.exe)$javaTailEn configured to detect or build apps on Android phones.',
          'Este equipo aún no tiene configurado Android SDK (adb.exe)$javaTailEs para detectar o compilar apps en teléfonos Android.',
        ),
        steps: [
          tr(
            'Instale o Android Studio e o Java JDK 17 (use o comando PowerShell pronto abaixo ou clique em "Baixar Android Studio").',
            'Install Android Studio and Java JDK 17 (use the ready PowerShell command below or click "Download Android Studio").',
            'Instala Android Studio y Java JDK 17 (usa el comando de PowerShell abajo o haz clic en "Descargar Android Studio").',
          ),
          tr(
            'Abra o Android Studio uma vez para baixar automaticamente o Android SDK e o Platform-Tools (adb.exe).',
            'Open Android Studio once to automatically download the Android SDK and Platform-Tools (adb.exe).',
            'Abre Android Studio una vez para descargar automáticamente Android SDK y Platform-Tools (adb.exe).',
          ),
          tr(
            'Conecte seu celular Android via cabo USB de dados com a Depuração USB ativada.',
            'Connect your Android phone using a data USB cable with USB Debugging enabled.',
            'Conecta tu teléfono Android con un cable USB de datos y la Depuración USB activada.',
          ),
          tr(
            'Clique em "Testar Conexão Novamente".',
            'Click "Test Connection Again".',
            'Haz clic en "Probar Conexión de Nuevo".',
          ),
        ],
        checks: checks,
        discoveredSdkPath: discoveredSdkPath,
        adbPath: adbPath,
        hasJava: hasJava,
        suggestedCommand: discoveredSdkPath != null
            ? 'flutter config --android-sdk "$discoveredSdkPath"'
            : 'winget install -e --id Google.AndroidStudio; winget install -e --id EclipseAdoptium.Temurin.17.JDK',
        actionUrl: 'https://developer.android.com/studio',
        actionUrlLabel: tr(
          'Baixar Android Studio',
          'Download Android Studio',
          'Descargar Android Studio',
        ),
      );
    }

    // 8. SDK & ADB are installed properly, just no Android device/emulator plugged in yet.
    return AndroidConnectionDiagnostic(
      issueType: AndroidConnectionIssueType.noDeviceConnected,
      title: tr(
        'Nenhum celular ou emulador Android conectado',
        'No Android phone or emulator connected',
        'Ningún teléfono o emulador Android conectado',
      ),
      summary: tr(
        'O Android SDK e o ADB estão prontos neste PC, mas nenhum aparelho foi detectado na porta USB ou emulador ativo.',
        'Android SDK and ADB are ready on this PC, but no device was detected on USB or running emulator.',
        'Android SDK y ADB están listos en este PC, pero no se detectó ningún dispositivo en el puerto USB ni un emulador activo.',
      ),
      steps: [
        tr(
          'Conecte o celular com um cabo USB de transferência de dados (alguns cabos carregam mas não passam dados).',
          'Connect the phone with a data-transfer USB cable (some cables only charge and do not transfer data).',
          'Conecta el teléfono con un cable USB de transferencia de datos (algunos cables solo cargan y no transfieren datos).',
        ),
        tr(
          'Ative "Depuração USB" em Configurações > Opções do desenvolvedor.',
          'Enable "USB Debugging" in Settings > Developer options.',
          'Activa "Depuración USB" en Ajustes > Opciones de desarrollador.',
        ),
        tr(
          'Mude o modo USB para "Transferência de arquivos" e desbloqueie a tela do aparelho.',
          'Switch USB mode to "File Transfer" and unlock the device screen.',
          'Cambia el modo USB a "Transferencia de archivos" y desbloquea la pantalla del dispositivo.',
        ),
        tr(
          'Ou inicie um Emulador Android pelo Android Studio e clique em "Testar Conexão Novamente".',
          'Or start an Android Emulator from Android Studio and click "Test Connection Again".',
          'O inicia un Emulador de Android desde Android Studio y haz clic en "Probar Conexión de Nuevo".',
        ),
      ],
      checks: checks,
      discoveredSdkPath: discoveredSdkPath,
      adbPath: adbPath,
      hasJava: hasJava,
    );
  }

  static WindowsUsbDeviceInfo? _findMatchingPhoneSibling({
    required WindowsUsbDeviceInfo? adbInterface,
    required List<WindowsUsbDeviceInfo> phoneDevices,
  }) {
    if (phoneDevices.isEmpty) return null;
    final adbVidPid = adbInterface?.vidPidKey;
    if (adbVidPid != null) {
      for (final phone in phoneDevices) {
        if (phone.vidPidKey == adbVidPid) {
          return phone;
        }
      }
    }
    return phoneDevices.first;
  }

  static String? _formatDetectedUsbLabel({
    required WindowsUsbDeviceInfo? adbInterface,
    required WindowsUsbDeviceInfo? phoneSibling,
  }) {
    if (phoneSibling != null && adbInterface != null) {
      return '${phoneSibling.name} (${adbInterface.name})';
    }
    return phoneSibling?.name ?? adbInterface?.name;
  }

  /// Parses JSON output from `flutter devices --machine`, extracting Android devices.
  static List<ConnectedAndroidDevice> parseDevicesOutput(String rawStdout) {
    final trimmed = rawStdout.trim();
    if (trimmed.isEmpty) return const [];

    // Locate the outermost JSON array in case Flutter CLI prepends tool logs.
    final startIdx = trimmed.indexOf('[');
    final endIdx = trimmed.lastIndexOf(']');
    if (startIdx == -1 || endIdx <= startIdx) return const [];

    final jsonSlice = trimmed.substring(startIdx, endIdx + 1);
    final decoded = jsonDecode(jsonSlice);
    if (decoded is! List) return const [];

    final devices = <ConnectedAndroidDevice>[];
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      if (map['isSupported'] == false) continue;

      final platform = (map['targetPlatform'] ?? '').toString().toLowerCase();
      final sdk = (map['sdk'] ?? '').toString().toLowerCase();
      if (!platform.contains('android') && !sdk.contains('android')) continue;

      final device = ConnectedAndroidDevice.fromFlutterJson(map);
      if (device.id.isNotEmpty) {
        devices.add(device);
      }
    }

    // Physical devices first, then emulators alphabetically.
    devices.sort((a, b) {
      if (a.isEmulator != b.isEmulator) {
        return a.isEmulator ? 1 : -1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return devices;
  }

  /// Arguments for a `flutter run --machine` session in [runMode].
  ///
  /// Debug is the CLI default and takes no flag; profile and release add
  /// `--profile` / `--release` so the device runs the optimized build.
  static List<String> buildRunArguments({
    required String deviceId,
    FlutterRunMode runMode = FlutterRunMode.debug,
  }) {
    return [
      'run',
      '--machine',
      if (runMode.flutterFlag != null) runMode.flutterFlag!,
      '-d',
      deviceId,
    ];
  }

  /// Spawns an interactive `flutter run --machine -d <deviceId>` daemon process
  /// with an enriched toolchain environment (fresh Registry PATH, Ninja, NDK glslc, MSVC).
  Future<Process> startAppProcess({
    required String projectPath,
    required String deviceId,
    FlutterRunMode runMode = FlutterRunMode.debug,
  }) async {
    final runArguments = buildRunArguments(
      deviceId: deviceId,
      runMode: runMode,
    );
    final customStarter = _customProcessStarter;
    if (customStarter != null && _customProcessEnvStarter == null) {
      return customStarter(
        'flutter',
        runArguments,
        workingDirectory: projectPath,
        runInShell: _isWindows,
      );
    }

    final env = await buildBuildEnvironment();

    // Pre-existing Gradle daemons retain launch-time env vars (missing INCLUDE/LIB/WinGet PATH).
    // Reset stale daemons once on first real launch when FLRD injects Windows MSVC/build tools.
    if (_customProcessStarter == null &&
        _customProcessEnvStarter == null &&
        _isWindows &&
        !_didStopStaleGradleDaemon &&
        (env.containsKey('LIB') || env.containsKey('INCLUDE'))) {
      await stopProjectGradleDaemons(projectPath: projectPath);
    }

    final starter = _customProcessEnvStarter ?? _defaultProcessEnvStarter;
    return starter(
      'flutter',
      runArguments,
      workingDirectory: projectPath,
      runInShell: _isWindows,
      environment: env,
    );
  }

  /// Parses a single daemon JSON-RPC line (`[{"event":...}]` or `[{"id":...}]`).
  /// Returns `null` when [line] is plain non-JSON tool output.
  static Map<String, dynamic>? parseDaemonMessageLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('[{') || !trimmed.endsWith('}]')) {
      return null;
    }

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        return Map<String, dynamic>.from(decoded.first as Map);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Serializes a Flutter daemon JSON-RPC command line.
  static String encodeDaemonCommand({
    required int id,
    required String method,
    required Map<String, dynamic> params,
  }) {
    return '${jsonEncode([
          {'id': id, 'method': method, 'params': params},
        ])}\n';
  }

  /// Ensures a spawned Flutter run process tree is terminated cleanly.
  Future<void> killProcessTree(Process process) async {
    try {
      if (_isWindows) {
        await _processRunner(
            'taskkill',
            [
              '/F',
              '/T',
              '/PID',
              '${process.pid}',
            ],
            runInShell: true);
      } else {
        process.kill();
      }
    } catch (_) {
      try {
        process.kill();
      } catch (_) {}
    }
  }

  /// Extracts the Android `applicationId` from Gradle build file contents
  /// (`build.gradle` Groovy or `build.gradle.kts` Kotlin DSL).
  static String? parseApplicationIdFromGradle(String content) {
    final match = RegExp(
      r'''applicationId\s*(?:=|\(|\s)\s*["']([A-Za-z][\w]*(?:\.[\w]+)+)["']''',
    ).firstMatch(content);
    return match?.group(1);
  }

  /// Extracts the `package` attribute from an AndroidManifest.xml content.
  static String? parsePackageFromManifest(String content) {
    final match = RegExp(
      r'''<manifest[^>]*\bpackage\s*=\s*["']([A-Za-z][\w]*(?:\.[\w]+)+)["']''',
    ).firstMatch(content);
    return match?.group(1);
  }

  /// Resolves the Android package id (`applicationId`) of the Flutter project
  /// at [projectPath], used to filter logcat down to that app. Returns `null`
  /// when no Gradle applicationId or manifest package can be found.
  String? resolveAndroidPackageId(String projectPath) {
    for (final gradleName in const ['build.gradle.kts', 'build.gradle']) {
      final content = _readFileSync(
        p.join(projectPath, 'android', 'app', gradleName),
      );
      if (content == null) continue;
      final id = parseApplicationIdFromGradle(content);
      if (id != null) return id;
    }
    final manifest = _readFileSync(
      p.join(
        projectPath,
        'android',
        'app',
        'src',
        'main',
        'AndroidManifest.xml',
      ),
    );
    if (manifest != null) return parsePackageFromManifest(manifest);
    return null;
  }

  /// Arguments for a streaming `adb logcat` capture on [deviceId].
  ///
  /// No server-side tag filter: crash stack traces span several tags
  /// (AndroidRuntime, DEBUG, flutter, ActivityManager), so FLRD filters
  /// client-side by package id instead of dropping lines on the device.
  static List<String> buildLogcatArguments({required String deviceId}) {
    return ['-s', deviceId, 'logcat', '-v', 'threadtime'];
  }

  /// Clears the device log buffer so a capture starts from a clean slate.
  Future<void> clearLogcat({required String deviceId}) async {
    final located = await _locateAdbAndSdk();
    final adbPath = located.adbPath;
    if (adbPath == null || adbPath.isEmpty) return;
    try {
      await _processRunner(
          adbPath,
          [
            '-s',
            deviceId,
            'logcat',
            '-c',
          ],
          runInShell: _isWindows);
    } catch (_) {
      // Best effort: a stale buffer only means older lines in the capture.
    }
  }

  /// Starts a streaming `adb logcat` process for [deviceId].
  ///
  /// Throws a [ProcessException] when adb cannot be located, so the caller
  /// can surface an honest error instead of a silent empty capture.
  Future<Process> startLogcatProcess({required String deviceId}) async {
    final located = await _locateAdbAndSdk();
    final adbPath = located.adbPath;
    if (adbPath == null || adbPath.isEmpty) {
      throw ProcessException(
        'adb',
        buildLogcatArguments(deviceId: deviceId),
        'ADB (adb.exe) not found in the Android SDK.',
      );
    }
    final starter = _customProcessStarter;
    if (starter != null) {
      return starter(
        adbPath,
        buildLogcatArguments(deviceId: deviceId),
        runInShell: _isWindows,
      );
    }
    return Process.start(
      adbPath,
      buildLogcatArguments(deviceId: deviceId),
      runInShell: _isWindows,
    );
  }

  /// Captures a PNG screenshot from the connected Android device via `adb`
  /// and saves it to `<projectPath>/.flrd/screenshots/` (or system temp).
  Future<({String? filePath, String? errorMessage})> captureDeviceScreenshot({
    String? deviceId,
    String? projectPath,
  }) async {
    final located = await _locateAdbAndSdk();
    final adbPath = located.adbPath;
    if (adbPath == null || adbPath.isEmpty) {
      return (
        filePath: null,
        errorMessage: tr(
          'ADB (adb.exe) não encontrado no Android SDK.',
          'ADB (adb.exe) not found in Android SDK.',
          'ADB (adb.exe) no encontrado en el Android SDK.',
        ),
      );
    }

    final args = <String>[
      if (deviceId != null && deviceId.trim().isNotEmpty) ...[
        '-s',
        deviceId.trim(),
      ],
      'exec-out',
      'screencap',
      '-p',
    ];

    try {
      final result = await Process.run(adbPath, args, stdoutEncoding: null);
      if (result.exitCode != 0) {
        final errText = result.stderr?.toString().trim() ?? '';
        return (
          filePath: null,
          errorMessage: errText.isNotEmpty
              ? errText
              : tr(
                  'Falha ao capturar tela (código ${result.exitCode}).',
                  'Failed to capture screen (code ${result.exitCode}).',
                  'Error al capturar la pantalla (código ${result.exitCode}).',
                ),
        );
      }

      final bytes = result.stdout is List<int>
          ? result.stdout as List<int>
          : const <int>[];
      if (bytes.isEmpty) {
        return (
          filePath: null,
          errorMessage: tr(
            'O dispositivo retornou uma captura vazia.',
            'The device returned an empty screenshot.',
            'El dispositivo devolvió una captura vacía.',
          ),
        );
      }

      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      final cleanProject = projectPath?.trim() ?? '';
      final targetDir = cleanProject.isNotEmpty
          ? Directory(p.join(cleanProject, '.flrd', 'screenshots'))
          : Directory(p.join(Directory.systemTemp.path, 'flrd_screenshots'));
      targetDir.createSync(recursive: true);

      final outFile = File(p.join(targetDir.path, 'screen_$stamp.png'));
      outFile.writeAsBytesSync(bytes, flush: true);
      return (filePath: outFile.path, errorMessage: null);
    } catch (e) {
      return (
        filePath: null,
        errorMessage: tr(
          'Erro ao capturar tela: $e',
          'Error capturing screen: $e',
          'Error al capturar la pantalla: $e',
        ),
      );
    }
  }
}

/// Client-side logcat filter that keeps only lines relevant to one app,
/// plus a context window after a crash so the full stack trace survives
/// even when individual frames do not mention the package id.
class LogcatCrashFilter {
  LogcatCrashFilter({required this.packageId, this.crashContextLines = 60});

  final String packageId;

  /// Lines kept after a crash marker (FATAL EXCEPTION, native tombstone).
  final int crashContextLines;

  int _remainingContext = 0;

  /// Markers that open a fresh crash context window. Plain stack-frame tags
  /// (AndroidRuntime, DEBUG) deliberately do not reset the window, or a
  /// long trace would keep the filter open forever.
  static const List<String> _crashMarkers = [
    'FATAL EXCEPTION',
    '*** *** ***',
    'Fatal signal',
    'Abort message',
  ];

  static const List<String> _crashTags = [
    'AndroidRuntime',
    ' E DEBUG',
    'tombstone',
  ];

  /// Whether [line] should be shown in the capture console.
  bool accept(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return false;

    final mentionsPackage = packageId.isNotEmpty && trimmed.contains(packageId);
    final isCrashLine = _crashMarkers.any(trimmed.contains);
    final isFlutterLine = trimmed.contains(' flutter ') ||
        trimmed.contains(' I flutter') ||
        trimmed.contains(' E flutter') ||
        trimmed.contains('FlutterJNI') ||
        trimmed.contains('flutter (');
    // ActivityManager process start/death lines name the package, so they
    // are already covered by [mentionsPackage]; this catches the generic
    // "Process <pkg> has died" variants on older Android versions.
    final isProcessDeath = trimmed.contains('has died') ||
        trimmed.contains('ProcessRecord') && mentionsPackage;

    if (isCrashLine) {
      _remainingContext = crashContextLines;
      return true;
    }
    final isCrashTagLine = _crashTags.any(trimmed.contains);
    if (mentionsPackage || isFlutterLine || isProcessDeath || isCrashTagLine) {
      if (_remainingContext > 0) _remainingContext--;
      return true;
    }
    if (_remainingContext > 0) {
      _remainingContext--;
      return true;
    }
    return false;
  }

  /// Whether [line] looks like an error/crash line for console styling.
  static bool isErrorLine(String line) {
    return line.contains('FATAL EXCEPTION') ||
        line.contains('AndroidRuntime') ||
        line.contains(' E ') ||
        line.contains('Fatal signal');
  }
}
