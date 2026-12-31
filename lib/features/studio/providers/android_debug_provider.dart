import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../../core/localization/app_strings.dart';
import '../../ai/services/dart_verification_service.dart';
import '../../ai/services/gemini_ai_service.dart';
import '../models/connected_device.dart';
import '../models/flutter_run_mode.dart';
import '../services/android_device_runner_service.dart';
import '../services/diagnostic_code_fix_service.dart';
import '../services/live_device_screen_tracker_service.dart';

typedef LiveScreenTrackerFactory = LiveDeviceScreenTrackerService Function();

/// Sentinel marker to allow explicitly setting nullable fields in copyWith.
const Object _unset = Object();

/// Immutable state representing connected Android devices and any active debug session.
@immutable
class AndroidDebugState {
  final List<ConnectedAndroidDevice> devices;
  final ConnectedAndroidDevice? selectedDevice;
  final DeviceRunStatus status;
  final String? activeAppId;
  final String? projectPath;
  final String? vmServiceUri;
  final String? devToolsUri;
  final LiveDeviceScreenSnapshot? liveDeviceScreen;
  final String? progressMessage;
  final String? errorMessage;
  final AndroidConnectionDiagnostic? lastDiagnostic;
  final AndroidBuildDiagnostic? buildDiagnostic;
  final bool isApplyingBuildFix;
  final List<DeviceLogEntry> logs;

  /// Build mode selected for the next launch (and used by the active one).
  final FlutterRunMode runMode;

  /// Whether an `adb logcat` capture filtered by [logcatPackageId] is live.
  final bool isLogcatActive;
  final String? logcatPackageId;

  const AndroidDebugState({
    this.devices = const [],
    this.selectedDevice,
    this.status = DeviceRunStatus.idle,
    this.runMode = FlutterRunMode.debug,
    this.isLogcatActive = false,
    this.logcatPackageId,
    this.activeAppId,
    this.projectPath,
    this.vmServiceUri,
    this.devToolsUri,
    this.liveDeviceScreen,
    this.progressMessage,
    this.errorMessage,
    this.lastDiagnostic,
    this.buildDiagnostic,
    this.isApplyingBuildFix = false,
    this.logs = const [],
  });

  bool get hasConnectedDevice => devices.isNotEmpty;

  bool get isActiveSession =>
      status == DeviceRunStatus.launching ||
      status == DeviceRunStatus.running ||
      status == DeviceRunStatus.reloading;

  bool get isRunningOrReloading =>
      status == DeviceRunStatus.running || status == DeviceRunStatus.reloading;

  /// Hot Reload / Hot Restart exist only in debug builds.
  bool get supportsHotReload => runMode.supportsHotReload;

  AndroidDebugState copyWith({
    List<ConnectedAndroidDevice>? devices,
    Object? selectedDevice = _unset,
    DeviceRunStatus? status,
    Object? activeAppId = _unset,
    Object? projectPath = _unset,
    Object? vmServiceUri = _unset,
    Object? devToolsUri = _unset,
    Object? liveDeviceScreen = _unset,
    Object? progressMessage = _unset,
    Object? errorMessage = _unset,
    Object? lastDiagnostic = _unset,
    Object? buildDiagnostic = _unset,
    bool? isApplyingBuildFix,
    List<DeviceLogEntry>? logs,
    FlutterRunMode? runMode,
    bool? isLogcatActive,
    Object? logcatPackageId = _unset,
  }) {
    return AndroidDebugState(
      devices: devices ?? this.devices,
      selectedDevice: identical(selectedDevice, _unset)
          ? this.selectedDevice
          : selectedDevice as ConnectedAndroidDevice?,
      status: status ?? this.status,
      activeAppId: identical(activeAppId, _unset)
          ? this.activeAppId
          : activeAppId as String?,
      projectPath: identical(projectPath, _unset)
          ? this.projectPath
          : projectPath as String?,
      vmServiceUri: identical(vmServiceUri, _unset)
          ? this.vmServiceUri
          : vmServiceUri as String?,
      devToolsUri: identical(devToolsUri, _unset)
          ? this.devToolsUri
          : devToolsUri as String?,
      liveDeviceScreen: identical(liveDeviceScreen, _unset)
          ? this.liveDeviceScreen
          : liveDeviceScreen as LiveDeviceScreenSnapshot?,
      progressMessage: identical(progressMessage, _unset)
          ? this.progressMessage
          : progressMessage as String?,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      lastDiagnostic: identical(lastDiagnostic, _unset)
          ? this.lastDiagnostic
          : lastDiagnostic as AndroidConnectionDiagnostic?,
      buildDiagnostic: identical(buildDiagnostic, _unset)
          ? this.buildDiagnostic
          : buildDiagnostic as AndroidBuildDiagnostic?,
      isApplyingBuildFix: isApplyingBuildFix ?? this.isApplyingBuildFix,
      logs: logs ?? this.logs,
      runMode: runMode ?? this.runMode,
      isLogcatActive: isLogcatActive ?? this.isLogcatActive,
      logcatPackageId: identical(logcatPackageId, _unset)
          ? this.logcatPackageId
          : logcatPackageId as String?,
    );
  }
}

/// Manages Android device discovery, live `flutter run --machine` debug sessions,
/// automatic debounced Hot Reload on file saves, long-build progress heartbeats,
/// and build/install/runtime crash diagnostics + AI root-cause analysis.
class AndroidDebugNotifier extends StateNotifier<AndroidDebugState> {
  final AndroidDeviceRunnerService _service;
  final Duration _buildHeartbeatInterval;
  final http.Client? _aiHttpClient;
  final VerificationProcessRunner? _verificationProcessRunner;
  final LiveScreenTrackerFactory? _liveScreenTrackerFactory;

  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  Process? _logcatProcess;
  StreamSubscription<String>? _logcatSub;
  LiveDeviceScreenTrackerService? _liveScreenTracker;
  StreamSubscription<LiveDeviceScreenSnapshot>? _liveScreenSub;
  Timer? _reloadDebounceTimer;
  Timer? _exitDrainTimer;
  Timer? _buildHeartbeatTimer;
  Timer? _runtimeCrashDebounceTimer;
  int _nextRequestId = 1;
  final Map<int, String> _pendingRpcMethods = {};
  final List<String> _currentRunLines = [];
  int _launchGeneration = 0;
  bool _hasActiveAppStarted = false;
  bool _evaluatedCurrentRunFailure = false;
  bool _isDiagnosingFailure = false;
  bool _gradleTaskStarted = false;
  bool _userRequestedStop = false;
  DateTime? _gradleBuildStartedAt;
  int _heartbeatTickCount = 0;

  static const int _maxLogEntries = 800;

  AndroidDebugNotifier(
    this._service, {
    Duration buildHeartbeatInterval = const Duration(seconds: 20),
    http.Client? aiHttpClient,
    VerificationProcessRunner? verificationProcessRunner,
    LiveScreenTrackerFactory? liveScreenTrackerFactory,
  })  : _buildHeartbeatInterval = buildHeartbeatInterval,
        _aiHttpClient = aiHttpClient,
        _verificationProcessRunner = verificationProcessRunner,
        _liveScreenTrackerFactory = liveScreenTrackerFactory,
        super(const AndroidDebugState());

  static bool get _isFlutterTestEnvironment {
    if (kIsWeb) return false;
    try {
      final value = Platform.environment['FLUTTER_TEST'];
      return value != null && value.toLowerCase() != 'false' && value != '0';
    } catch (_) {
      return false;
    }
  }

  bool get _shouldRunPostPatchDartVerification =>
      _verificationProcessRunner != null || !_isFlutterTestEnvironment;

  static String _formatPostPatchVerifyFailureLog(
    DartVerificationResult verify,
  ) {
    final String firstSummary;
    if (verify.errors.isNotEmpty) {
      final first = verify.errors.first;
      final path = first.filePath?.trim();
      final loc = (path != null && path.isNotEmpty)
          ? '$path${first.line != null ? ':${first.line}' : ''}: '
          : '';
      firstSummary = '$loc${first.message}'.trim();
    } else {
      final fallback = verify.errorSummary?.trim() ?? '';
      firstSummary = fallback.isNotEmpty
          ? fallback
          : tr(
              'falha na análise estática Dart.',
              'Dart static analysis failed.',
              'falló el análisis estático de Dart.',
            );
    }

    return tr(
      '⚠️ flutter analyze reportou ${verify.errors.length} erro(s) após o patch: $firstSummary — use Reverter Patches se necessário.',
      '⚠️ flutter analyze reported ${verify.errors.length} error(s) after patching: $firstSummary — use Revert Patches if needed.',
      '⚠️ flutter analyze reportó ${verify.errors.length} error(es) después del parche: $firstSummary — usa Revertir Parches si es necesario.',
    );
  }

  void _appendLog(
    String rawMessage, {
    bool isError = false,
    bool isSystem = false,
    bool isResolution = false,
  }) {
    if (!mounted) return;
    final clean = rawMessage.trimRight();
    if (clean.isEmpty) return;

    // Exclude FLRD's own resolution blocks from raw run log classification so
    // re-running log diagnostics never re-triggers on diagnostic prose.
    if (!isResolution) {
      _currentRunLines.add(clean);
      if (_currentRunLines.length > _maxLogEntries) {
        _currentRunLines.removeRange(
          0,
          _currentRunLines.length - _maxLogEntries,
        );
      }
    }

    final updated = List<DeviceLogEntry>.from(state.logs)
      ..add(
        DeviceLogEntry(
          timestamp: DateTime.now(),
          message: clean,
          isError: isError,
          isSystem: isSystem,
          isResolution: isResolution,
        ),
      );
    if (updated.length > _maxLogEntries) {
      updated.removeRange(0, updated.length - _maxLogEntries);
    }
    state = state.copyWith(logs: updated);
  }

  void _appendResolutionBlock(
    AndroidBuildDiagnostic diagnostic, {
    String? aiSummary,
  }) {
    final lines = DiagnosticCodeFixService.formatTerminalResolutionLines(
      diagnostic,
      aiSummary: aiSummary,
    );
    for (final line in lines) {
      _appendLog(line, isSystem: true, isResolution: true);
    }
  }

  static bool _looksLikeGradleOrNativeBuild(String text) {
    final lower = text.toLowerCase();
    return lower.contains('gradle') ||
        lower.contains('assemble') ||
        lower.contains('cmake') ||
        lower.contains('ninja') ||
        lower.contains('building apk') ||
        lower.contains('compiling');
  }

  static String _formatElapsedSeconds(int totalSeconds) {
    if (totalSeconds < 60) return '${totalSeconds}s';
    final minutes = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return secs == 0 ? '${minutes}m' : '${minutes}m ${secs}s';
  }

  void _startBuildHeartbeatIfNeeded() {
    if (_gradleTaskStarted ||
        !mounted ||
        state.status != DeviceRunStatus.launching) {
      return;
    }
    _gradleTaskStarted = true;
    _gradleBuildStartedAt = DateTime.now();
    _heartbeatTickCount = 0;
    _buildHeartbeatTimer?.cancel();
    _buildHeartbeatTimer = Timer.periodic(_buildHeartbeatInterval, (_) {
      if (!mounted || state.status != DeviceRunStatus.launching) {
        _stopBuildHeartbeat();
        return;
      }
      _heartbeatTickCount++;
      final wallSeconds = DateTime.now()
          .difference(_gradleBuildStartedAt ?? DateTime.now())
          .inSeconds;
      final minTickSeconds =
          _heartbeatTickCount * _buildHeartbeatInterval.inSeconds;
      final elapsedSeconds =
          wallSeconds > minTickSeconds ? wallSeconds : minTickSeconds;
      final elapsedLabel = _formatElapsedSeconds(elapsedSeconds);
      final msg = tr(
        'Compilação Gradle/C++/CMake em andamento ($elapsedLabel) — módulos nativos podem compilar em silêncio...',
        'Gradle/C++/CMake build in progress ($elapsedLabel) — native modules may compile silently...',
        'Compilación Gradle/C++/CMake en curso ($elapsedLabel) — los módulos nativos pueden compilar en silencio...',
      );
      state = state.copyWith(progressMessage: msg);
      _appendLog('⏳ $msg', isSystem: true);
    });
  }

  void _stopBuildHeartbeat() {
    _buildHeartbeatTimer?.cancel();
    _buildHeartbeatTimer = null;
  }

  static bool _lineIndicatesCrashOrFatalIssue(String line) {
    final lower = line.toLowerCase();
    return lower.contains('app failed to start') ||
        lower.contains('lost connection to device') ||
        lower.contains('target kernel_snapshot_program failed') ||
        lower.contains('execution failed for task') ||
        RegExp(
          r'\.dart:\d+(?::\d+)?:\s*error:',
          caseSensitive: false,
        ).hasMatch(line) ||
        lower.contains('failed to link shaders') ||
        lower.contains('pipeline create failed') ||
        lower.contains('vkcmdbindpipeline') ||
        lower.contains('fatal signal ') ||
        lower.contains('sigsegv') ||
        lower.contains('sigabrt') ||
        lower.contains('cause: null pointer dereference') ||
        lower.contains('backtrace:') ||
        lower.contains('outofmemoryerror') ||
        lower.contains('std::bad_alloc') ||
        lower.contains('outofdevicememory') ||
        lower.contains('vk_error_out_of_device_memory') ||
        lower.contains('vk_error_out_of_host_memory') ||
        lower.contains('unhandled exception:') ||
        lower.contains('exception caught by') ||
        lower.contains('install_failed_') ||
        lower.contains('adb.exe: device') ||
        lower.contains('no devices/emulators found') ||
        lower.contains('device offline');
  }

  bool _hasFatalBuildFailureInCurrentRun() {
    final joined = _currentRunLines.join('\n');
    final lower = joined.toLowerCase();
    return lower.contains('app failed to start') ||
        lower.contains('gradle build failed') ||
        lower.contains('failure: build failed with an exception') ||
        lower.contains('execution failed for task') ||
        lower.contains('target kernel_snapshot_program failed') ||
        RegExp(
          r'\.dart:\d+(?::\d+)?:\s*error:',
          caseSensitive: false,
        ).hasMatch(joined) ||
        lower.contains('compile against a higher android sdk version') ||
        lower.contains('requires android sdk version') ||
        lower.contains('failed with exit code') ||
        lower.contains('cmake error') ||
        lower.contains(
          'cmake was unable to find a build program corresponding to',
        ) ||
        lower.contains('cmake_make_program is not set') ||
        lower.contains('unable to find library -lkernel32') ||
        lower.contains('unable to find library -lmingw32') ||
        lower.contains('is not able to compile a simple test program') ||
        lower.contains('host compiler not found') ||
        lower.contains('vulkan_glslc_executable-notfound') ||
        lower.contains('cmake_mt-notfound') ||
        lower.contains('lnk1181') ||
        lower.contains('lnk1104') ||
        lower.contains('kernel32.lib') ||
        lower.contains('libcmt.lib') ||
        lower.contains('detecting c compiler abi info - failed') ||
        lower.contains('licenses not accepted') ||
        lower.contains('cmdline-tools component is missing') ||
        lower.contains('adb.exe: device') ||
        lower.contains('no devices/emulators found') ||
        lower.contains('device offline') ||
        lower.contains('install_failed_') ||
        lower.contains('failed to link shaders') ||
        lower.contains('pipeline create failed') ||
        lower.contains('vkcmdbindpipeline') ||
        lower.contains('fatal signal ') ||
        lower.contains('sigsegv') ||
        lower.contains('sigabrt') ||
        lower.contains('cause: null pointer dereference') ||
        lower.contains('backtrace:') ||
        lower.contains('outofmemoryerror') ||
        lower.contains('std::bad_alloc') ||
        lower.contains('outofdevicememory') ||
        lower.contains('vk_error_out_of_device_memory') ||
        lower.contains('vk_error_out_of_host_memory') ||
        lower.contains('unhandled exception:') ||
        lower.contains('exception caught by') ||
        lower.contains('lost connection to device');
  }

  void _scheduleRuntimeCrashEvaluation() {
    if (!mounted || _userRequestedStop || _isDiagnosingFailure) return;
    _runtimeCrashDebounceTimer?.cancel();
    final gen = _launchGeneration;
    _runtimeCrashDebounceTimer = Timer(const Duration(milliseconds: 45), () {
      if (!mounted || gen != _launchGeneration || _userRequestedStop) return;
      unawaited(
        _evaluateBuildFailureDiagnostics(
          generation: gen,
          allowEnrichExisting: true,
        ),
      );
    });
  }

  void _inspectStreamedLineForDiagnostics(String line) {
    if (!mounted || _userRequestedStop) return;
    final lower = line.toLowerCase();

    if (!_hasActiveAppStarted &&
        !_gradleTaskStarted &&
        state.status == DeviceRunStatus.launching &&
        _looksLikeGradleOrNativeBuild(line)) {
      _startBuildHeartbeatIfNeeded();
    }

    if (!_hasActiveAppStarted && lower.contains('app failed to start')) {
      _stopBuildHeartbeat();
      if (state.status != DeviceRunStatus.error) {
        state = state.copyWith(
          status: DeviceRunStatus.error,
          activeAppId: null,
          progressMessage: null,
          errorMessage: state.errorMessage ??
              tr(
                'O app falhou ao iniciar.',
                'App failed to start.',
                'La aplicación no pudo iniciarse.',
              ),
        );
      }
      unawaited(
        _evaluateBuildFailureDiagnostics(
          generation: _launchGeneration,
          forceErrorStatus: true,
        ),
      );
      return;
    }

    if (lower.contains('lost connection to device')) {
      _stopBuildHeartbeat();
      _runtimeCrashDebounceTimer?.cancel();
      _runtimeCrashDebounceTimer = null;
      if (state.status != DeviceRunStatus.error) {
        state = state.copyWith(
          status: DeviceRunStatus.error,
          activeAppId: null,
          progressMessage: null,
          errorMessage: state.buildDiagnostic?.title ??
              state.errorMessage ??
              tr(
                'Conexão perdida com o dispositivo.',
                'Lost connection to device.',
                'Se perdió la conexión con el dispositivo.',
              ),
        );
      }
      unawaited(
        _evaluateBuildFailureDiagnostics(
          generation: _launchGeneration,
          forceErrorStatus: true,
          allowEnrichExisting: true,
        ),
      );
      return;
    }

    if (_lineIndicatesCrashOrFatalIssue(line)) {
      _scheduleRuntimeCrashEvaluation();
    }
  }

  Future<void> _evaluateBuildFailureDiagnostics({
    required int generation,
    String? projectPath,
    bool forceErrorStatus = false,
    bool allowEnrichExisting = false,
  }) async {
    if (!mounted || generation != _launchGeneration || _isDiagnosingFailure) {
      return;
    }
    if (_evaluatedCurrentRunFailure && !allowEnrichExisting) {
      return;
    }
    if (_evaluatedCurrentRunFailure &&
        allowEnrichExisting &&
        (state.buildDiagnostic?.isGeneratingAiFix == true ||
            state.buildDiagnostic?.aiFixSuggestion != null)) {
      return;
    }

    _isDiagnosingFailure = true;
    final snapshot = List<String>.from(_currentRunLines);
    final lineCountAtStart = snapshot.length;
    try {
      final effectiveProj = projectPath ?? state.projectPath;
      final baseDiagnostic = await _service.diagnoseBuildFailure(
        snapshot,
        projectPath: effectiveProj,
      );
      if (!mounted || generation != _launchGeneration) return;
      if (baseDiagnostic != null) {
        final diagnostic =
            DiagnosticCodeFixService.enrichDiagnosticWithLocalAnalysis(
          baseDiagnostic,
          projectPath: effectiveProj,
          crashLogs: snapshot,
        );
        final wasAlreadyEvaluated = _evaluatedCurrentRunFailure;
        final previous = state.buildDiagnostic;
        if (wasAlreadyEvaluated &&
            previous != null &&
            previous.issueType == diagnostic.issueType &&
            previous.affectedLocation == diagnostic.affectedLocation &&
            previous.relevantLogLines.length >=
                diagnostic.relevantLogLines.length &&
            previous.suggestedPatches.length >=
                diagnostic.suggestedPatches.length) {
          return;
        }

        _evaluatedCurrentRunFailure = true;
        final keepAliveForDartException = !forceErrorStatus &&
            diagnostic.issueType ==
                AndroidBuildIssueType.dartRuntimeException &&
            _hasActiveAppStarted &&
            _process != null &&
            state.isActiveSession;

        if (keepAliveForDartException) {
          state = state.copyWith(
            buildDiagnostic: diagnostic,
            errorMessage: diagnostic.title,
          );
        } else {
          _stopBuildHeartbeat();
          state = state.copyWith(
            status: DeviceRunStatus.error,
            progressMessage: null,
            errorMessage: diagnostic.title,
            buildDiagnostic: diagnostic,
          );
        }

        if (!wasAlreadyEvaluated) {
          _appendResolutionBlock(diagnostic);
        }
      }
    } finally {
      _isDiagnosingFailure = false;
      // Re-run once if additional failure lines arrived while inspecting environment.
      if (mounted &&
          generation == _launchGeneration &&
          !_evaluatedCurrentRunFailure &&
          _currentRunLines.length > lineCountAtStart &&
          _hasFatalBuildFailureInCurrentRun()) {
        unawaited(
          _evaluateBuildFailureDiagnostics(
            generation: generation,
            projectPath: projectPath,
            forceErrorStatus: forceErrorStatus,
          ),
        );
      }
    }
  }

  /// Scans connected Android devices via `flutter devices --machine` and runs
  /// USB/ADB/SDK environment diagnostics whenever no ready device is found.
  Future<void> scanDevices() async {
    if (kIsWeb || state.status == DeviceRunStatus.scanning) return;

    final previousStatus = state.status;
    if (!state.isActiveSession) {
      state = state.copyWith(
        status: DeviceRunStatus.scanning,
        errorMessage: null,
      );
    }

    try {
      final diagnostic = await _service.scanAndroidEnvironment();
      if (!mounted) return;

      final devices = diagnostic.devices;
      ConnectedAndroidDevice? nextSelected = state.selectedDevice;
      if (nextSelected == null ||
          !devices.any((d) => d.id == nextSelected!.id)) {
        nextSelected = devices.isNotEmpty ? devices.first : null;
      }

      final isScanError =
          diagnostic.issueType == AndroidConnectionIssueType.scanError;
      if (isScanError) {
        _appendLog(
          tr(
            'Erro ao buscar aparelhos Android: ${diagnostic.summary}',
            'Error scanning Android devices: ${diagnostic.summary}',
            'Error al buscar dispositivos Android: ${diagnostic.summary}',
          ),
          isError: true,
        );
      }

      state = state.copyWith(
        devices: devices,
        selectedDevice: nextSelected,
        lastDiagnostic: diagnostic,
        status: state.isActiveSession ? previousStatus : DeviceRunStatus.idle,
        errorMessage: isScanError ? diagnostic.summary : null,
      );
    } catch (e) {
      if (!mounted) return;
      _appendLog(
        tr(
          'Erro ao buscar aparelhos Android: $e',
          'Error scanning Android devices: $e',
          'Error al buscar dispositivos Android: $e',
        ),
        isError: true,
      );
      state = state.copyWith(
        status: state.isActiveSession ? previousStatus : DeviceRunStatus.idle,
        errorMessage: e.toString(),
      );
    }
  }

  /// Configures Flutter CLI `--android-sdk` and immediately re-scans connected devices.
  Future<bool> configureAndroidSdk(String sdkPath) async {
    final ok = await _service.configureFlutterAndroidSdk(sdkPath);
    if (!mounted) return ok;
    await scanDevices();
    return ok;
  }

  void selectDevice(ConnectedAndroidDevice device) {
    state = state.copyWith(selectedDevice: device);
  }

  /// Selects the build mode for the next launch. Ignored while a session is
  /// active, so the running build never diverges from what the UI shows.
  void selectRunMode(FlutterRunMode mode) {
    if (state.isActiveSession) return;
    state = state.copyWith(runMode: mode);
  }

  /// Launches the project in [projectPath] on [device] (or `state.selectedDevice`)
  /// in [runMode] (or the mode selected in state).
  Future<bool> launchProject(
    String projectPath, {
    ConnectedAndroidDevice? device,
    FlutterRunMode? runMode,
  }) async {
    final effectiveRunMode = runMode ?? state.runMode;
    if (kIsWeb) {
      _appendLog(
        tr(
          'Execução direta em dispositivo Android requer o aplicativo Desktop (Windows/macOS/Linux).',
          'Direct execution on an Android device requires the Desktop app (Windows/macOS/Linux).',
          'La ejecución directa en un dispositivo Android requiere la aplicación de escritorio (Windows/macOS/Linux).',
        ),
        isError: true,
      );
      return false;
    }

    final targetDevice = device ?? state.selectedDevice;
    if (targetDevice == null) {
      state = state.copyWith(
        status: DeviceRunStatus.error,
        errorMessage: tr(
          'Nenhum aparelho Android selecionado.',
          'No Android device selected.',
          'Ningún dispositivo Android seleccionado.',
        ),
      );
      return false;
    }

    final projectDir = Directory(projectPath);
    final pubspecFile = File(p.join(projectPath, 'pubspec.yaml'));
    if (!projectDir.existsSync() || !pubspecFile.existsSync()) {
      final msg = tr(
        'Projeto Flutter inválido ou sem pubspec.yaml em: $projectPath',
        'Invalid Flutter project or missing pubspec.yaml at: $projectPath',
        'Proyecto Flutter inválido o sin pubspec.yaml en: $projectPath',
      );
      _appendLog(msg, isError: true);
      state = state.copyWith(status: DeviceRunStatus.error, errorMessage: msg);
      return false;
    }

    // Stop any previous session before launching a new one.
    await stopSession(silent: true);
    if (!mounted) return false;

    final runGeneration = ++_launchGeneration;
    _hasActiveAppStarted = false;
    _evaluatedCurrentRunFailure = false;
    _isDiagnosingFailure = false;
    _gradleTaskStarted = false;
    _userRequestedStop = false;
    _gradleBuildStartedAt = null;
    _heartbeatTickCount = 0;
    _currentRunLines.clear();

    final normalizedProjectPath = p.normalize(projectPath);
    final preservedLogs = state.logs;
    state = state.copyWith(
      selectedDevice: targetDevice,
      runMode: effectiveRunMode,
      status: DeviceRunStatus.launching,
      activeAppId: null,
      projectPath: normalizedProjectPath,
      vmServiceUri: null,
      devToolsUri: null,
      liveDeviceScreen: null,
      progressMessage: tr(
        'Preparando build para ${targetDevice.name}...',
        'Preparing build for ${targetDevice.name}...',
        'Preparando compilación para ${targetDevice.name}...',
      ),
      errorMessage: null,
      buildDiagnostic: null,
      isApplyingBuildFix: false,
      logs: preservedLogs,
    );

    if (preservedLogs.isNotEmpty) {
      _appendLog('────────────────────────────────────────', isSystem: true);
    }

    _appendLog(
      tr(
        '🚀 Lançando app (${effectiveRunMode.label}) no ${targetDevice.displayLabel} (${targetDevice.id})...',
        '🚀 Launching app (${effectiveRunMode.label}) on ${targetDevice.displayLabel} (${targetDevice.id})...',
        '🚀 Iniciando app (${effectiveRunMode.label}) en ${targetDevice.displayLabel} (${targetDevice.id})...',
      ),
      isSystem: true,
    );
    if (!effectiveRunMode.supportsHotReload) {
      _appendLog(
        tr(
          'ℹ️ Modo ${effectiveRunMode.label}: Hot Reload indisponível. Use o botão Logcat para capturar crashes desta build.',
          'ℹ️ ${effectiveRunMode.label} mode: Hot Reload is unavailable. Use the Logcat button to capture crashes from this build.',
          'ℹ️ Modo ${effectiveRunMode.label}: Hot Reload no disponible. Usa el botón Logcat para capturar fallos de esta compilación.',
        ),
        isSystem: true,
      );
    }

    try {
      final proc = await _service.startAppProcess(
        projectPath: projectPath,
        deviceId: targetDevice.id,
        runMode: effectiveRunMode,
      );
      if (!mounted) {
        await _service.killProcessTree(proc);
        return false;
      }

      _process = proc;
      final stdoutDone = Completer<void>();
      final stderrDone = Completer<void>();

      _stdoutSub = proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        _handleStdoutLine,
        onDone: () {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
        },
        onError: (_) {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
        },
      );

      _stderrSub = proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          if (line.trim().isNotEmpty) {
            _appendLog(line, isError: true);
            _inspectStreamedLineForDiagnostics(line);
          }
        },
        onDone: () {
          if (!stderrDone.isCompleted) stderrDone.complete();
        },
        onError: (_) {
          if (!stderrDone.isCompleted) stderrDone.complete();
        },
      );

      unawaited(
        proc.exitCode.then((code) async {
          if (!mounted || _process != proc) return;
          // Allow buffered stdout/stderr chunks to flush through LineSplitter
          // before tearing down subscriptions and classifying build/runtime failures.
          if (!stdoutDone.isCompleted || !stderrDone.isCompleted) {
            final drainCompleter = Completer<void>();
            _exitDrainTimer?.cancel();
            _exitDrainTimer = Timer(const Duration(milliseconds: 25), () {
              if (!drainCompleter.isCompleted) drainCompleter.complete();
            });
            unawaited(
              Future.wait([stdoutDone.future, stderrDone.future]).then((_) {
                _exitDrainTimer?.cancel();
                _exitDrainTimer = null;
                if (!drainCompleter.isCompleted) drainCompleter.complete();
              }),
            );
            await drainCompleter.future;
          }
          if (!mounted || _process != proc) return;
          final wasRunning = state.isActiveSession;
          _cleanupSubscriptions();
          _process = null;

          final hasCrashLogs = _hasFatalBuildFailureInCurrentRun();
          final failedLaunchOrCrash = !_userRequestedStop &&
              ((code != 0 &&
                      (wasRunning || !_hasActiveAppStarted || hasCrashLogs)) ||
                  (hasCrashLogs && state.buildDiagnostic == null));

          if (failedLaunchOrCrash) {
            if (state.status != DeviceRunStatus.error || code != 0) {
              _appendLog(
                tr(
                  '❌ Processo encerrado com código $code. O terminal permanece aberto para diagnóstico.',
                  '❌ Process exited with code $code. The terminal stays open for diagnostics.',
                  '❌ El proceso finalizó con código $code. La terminal permanece abierta para diagnóstico.',
                ),
                isError: true,
              );
            }
            state = state.copyWith(
              status: DeviceRunStatus.error,
              activeAppId: null,
              liveDeviceScreen: null,
              progressMessage: null,
              errorMessage: state.buildDiagnostic?.title ??
                  state.errorMessage ??
                  tr(
                    'Processo encerrado com código $code.',
                    'Process exited with code $code.',
                    'El proceso finalizó con código $code.',
                  ),
            );
            if (!_evaluatedCurrentRunFailure || state.buildDiagnostic == null) {
              unawaited(
                _evaluateBuildFailureDiagnostics(
                  generation: runGeneration,
                  projectPath: normalizedProjectPath,
                  forceErrorStatus: true,
                  allowEnrichExisting: true,
                ),
              );
            }
          } else if (state.status != DeviceRunStatus.error) {
            if (wasRunning) {
              _appendLog(
                tr(
                  '⏹️ Conexão/execução encerrada (código $code). O terminal permanece ativo.',
                  '⏹️ Connection/execution ended (code $code). The terminal remains active.',
                  '⏹️ Conexión/ejecución finalizada (código $code). La terminal permanece activa.',
                ),
                isSystem: true,
              );
            }
            state = state.copyWith(
              status: DeviceRunStatus.idle,
              activeAppId: null,
              liveDeviceScreen: null,
              progressMessage: null,
            );
          }
        }),
      );

      return true;
    } catch (e) {
      if (!mounted) return false;
      _stopBuildHeartbeat();
      _appendLog(
        tr(
          '❌ Falha ao iniciar flutter run: $e',
          '❌ Failed to start flutter run: $e',
          '❌ Error al iniciar flutter run: $e',
        ),
        isError: true,
      );
      state = state.copyWith(
        status: DeviceRunStatus.error,
        errorMessage: e.toString(),
        progressMessage: null,
      );
      return false;
    }
  }

  void _handleStdoutLine(String line) {
    if (!mounted) return;
    final parsed = AndroidDeviceRunnerService.parseDaemonMessageLine(line);
    if (parsed == null) {
      _appendLog(line);
      _inspectStreamedLineForDiagnostics(line);
      return;
    }

    // Handle RPC response to commands we sent (app.restart, app.stop, etc.).
    if (parsed.containsKey('id')) {
      final id = parsed['id'];
      final method = id is int ? _pendingRpcMethods.remove(id) : null;
      final error = parsed['error'];
      if (error != null) {
        _appendLog(
          tr(
            '❌ Erro ($method): $error',
            '❌ Error ($method): $error',
            '❌ Error ($method): $error',
          ),
          isError: true,
        );
        if (state.status == DeviceRunStatus.reloading) {
          state = state.copyWith(status: DeviceRunStatus.running);
        }
        return;
      }

      final result = parsed['result'];
      if (method == 'app.restart') {
        if (result is Map && result['code'] != null && result['code'] != 0) {
          _appendLog(
            tr(
              '⚠️ Hot Reload falhou: ${result['message'] ?? result['code']}',
              '⚠️ Hot Reload failed: ${result['message'] ?? result['code']}',
              '⚠️ Falló el Hot Reload: ${result['message'] ?? result['code']}',
            ),
            isError: true,
          );
        } else {
          final deviceLabel = state.selectedDevice?.name ??
              tr('dispositivo', 'device', 'dispositivo');
          _appendLog(
            tr(
              '⚡ Hot Reload concluído no $deviceLabel!',
              '⚡ Hot Reload completed on $deviceLabel!',
              '⚡ ¡Hot Reload completado en $deviceLabel!',
            ),
            isSystem: true,
          );
        }
        if (state.status == DeviceRunStatus.reloading) {
          state = state.copyWith(
            status: DeviceRunStatus.running,
            progressMessage: null,
          );
        }
      }
      return;
    }

    final event = parsed['event']?.toString();
    final rawParams = parsed['params'];
    final params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};

    switch (event) {
      case 'app.start':
        final appId = params['appId']?.toString();
        state = state.copyWith(
          activeAppId: appId,
          status: DeviceRunStatus.launching,
        );
        break;

      case 'app.progress':
        final finished = params['finished'] == true;
        final message = params['message']?.toString();
        if (!finished && message != null && message.isNotEmpty) {
          state = state.copyWith(progressMessage: message);
          _appendLog('⏳ $message', isSystem: true);
          if (_looksLikeGradleOrNativeBuild(message)) {
            _startBuildHeartbeatIfNeeded();
          }
        } else if (finished && state.progressMessage != null) {
          state = state.copyWith(progressMessage: null);
        }
        break;

      case 'app.debugPort':
        final wsUri = params['wsUri']?.toString();
        state = state.copyWith(vmServiceUri: wsUri);
        if (wsUri != null) {
          _appendLog(
            tr(
              '🔌 VM Service ativo: $wsUri',
              '🔌 VM Service active: $wsUri',
              '🔌 VM Service activo: $wsUri',
            ),
            isSystem: true,
          );
          _startLiveScreenTracking(wsUri);
        }
        break;

      case 'app.devTools':
        final uri = params['uri']?.toString();
        state = state.copyWith(devToolsUri: uri);
        break;

      case 'app.started':
        _hasActiveAppStarted = true;
        _stopBuildHeartbeat();
        state = state.copyWith(
          status: DeviceRunStatus.running,
          progressMessage: null,
          errorMessage: _evaluatedCurrentRunFailure ? state.errorMessage : null,
          buildDiagnostic:
              _evaluatedCurrentRunFailure ? state.buildDiagnostic : null,
        );
        _appendLog(
          state.supportsHotReload
              ? tr(
                  '✅ App em execução em tempo real no ${state.selectedDevice?.name ?? "Android"}! Edições salvas serão aplicadas via Hot Reload.',
                  '✅ App running live on ${state.selectedDevice?.name ?? "Android"}! Saved edits apply via Hot Reload.',
                  '✅ ¡App ejecutándose en tiempo real en ${state.selectedDevice?.name ?? "Android"}! Los cambios guardados se aplicarán vía Hot Reload.',
                )
              : tr(
                  '✅ App em execução (${state.runMode.label}) no ${state.selectedDevice?.name ?? "Android"}! O Hot Reload fica desativado neste modo.',
                  '✅ App running (${state.runMode.label}) on ${state.selectedDevice?.name ?? "Android"}! Hot Reload is off in this mode.',
                  '✅ ¡App en ejecución (${state.runMode.label}) en ${state.selectedDevice?.name ?? "Android"}! Hot Reload está desactivado en este modo.',
                ),
          isSystem: true,
        );
        if (_liveScreenTracker != null) {
          unawaited(_liveScreenTracker!.refreshNow());
        } else if (state.vmServiceUri != null) {
          _startLiveScreenTracking(state.vmServiceUri!);
        }
        break;

      case 'app.log':
        final logText = params['log']?.toString() ?? '';
        final isErr = params['error'] == true;
        if (logText.isNotEmpty) {
          _appendLog(logText, isError: isErr);
          _inspectStreamedLineForDiagnostics(logText);
        }
        break;

      case 'app.stop':
        _stopBuildHeartbeat();
        _stopLiveScreenTracking();
        _runtimeCrashDebounceTimer?.cancel();
        _runtimeCrashDebounceTimer = null;
        final stopErr = params['error']?.toString();
        if (_userRequestedStop) {
          state = state.copyWith(
            status: DeviceRunStatus.idle,
            activeAppId: null,
            liveDeviceScreen: null,
            progressMessage: null,
          );
          break;
        }
        if (stopErr != null && stopErr.isNotEmpty) {
          _appendLog(
            tr(
              '❌ Sessão encerrada com erro: $stopErr (terminal mantido aberto).',
              '❌ Session ended with error: $stopErr (terminal kept open).',
              '❌ Sesión finalizada con error: $stopErr (terminal mantenida abierta).',
            ),
            isError: true,
          );
          state = state.copyWith(
            status: DeviceRunStatus.error,
            activeAppId: null,
            liveDeviceScreen: null,
            progressMessage: null,
            errorMessage: stopErr,
          );
          unawaited(
            _evaluateBuildFailureDiagnostics(
              generation: _launchGeneration,
              forceErrorStatus: true,
              allowEnrichExisting: true,
            ),
          );
        } else if (_hasFatalBuildFailureInCurrentRun()) {
          _appendLog(
            _hasActiveAppStarted
                ? tr(
                    '❌ App encerrado inesperadamente após erro/crash em runtime. Terminal mantido aberto para diagnóstico.',
                    '❌ App closed unexpectedly after a runtime error/crash. Terminal kept open for diagnostics.',
                    '❌ La app se cerró inesperadamente tras un error/fallo en tiempo de ejecución. Terminal mantenida abierta para diagnóstico.',
                  )
                : tr(
                    '❌ Build/instalação falhou antes de iniciar no dispositivo. Terminal mantido aberto para diagnóstico.',
                    '❌ Build/install failed before starting on the device. Terminal kept open for diagnostics.',
                    '❌ La compilación/instalación falló antes de iniciar en el dispositivo. Terminal mantenida abierta para diagnóstico.',
                  ),
            isError: true,
          );
          state = state.copyWith(
            status: DeviceRunStatus.error,
            activeAppId: null,
            liveDeviceScreen: null,
            progressMessage: null,
            errorMessage: state.buildDiagnostic?.title ??
                (_hasActiveAppStarted
                    ? tr(
                        'App encerrado após falha em execução.',
                        'App closed after a runtime failure.',
                        'La app se cerró tras un fallo en ejecución.',
                      )
                    : tr(
                        'Falha ao iniciar app no dispositivo.',
                        'Failed to start app on the device.',
                        'Error al iniciar la app en el dispositivo.',
                      )),
          );
          unawaited(
            _evaluateBuildFailureDiagnostics(
              generation: _launchGeneration,
              forceErrorStatus: true,
              allowEnrichExisting: true,
            ),
          );
        } else {
          _appendLog(
            tr(
              '⏹️ App encerrado no dispositivo. Terminal mantido aberto.',
              '⏹️ App stopped on the device. Terminal kept open.',
              '⏹️ App detenida en el dispositivo. Terminal mantenida abierta.',
            ),
            isSystem: true,
          );
          state = state.copyWith(
            status: DeviceRunStatus.idle,
            activeAppId: null,
            liveDeviceScreen: null,
            progressMessage: null,
          );
        }
        break;

      case 'daemon.logMessage':
        final msg = params['message']?.toString() ?? '';
        final level = params['level']?.toString() ?? '';
        if (msg.isNotEmpty) {
          _appendLog(msg, isError: level == 'error');
          _inspectStreamedLineForDiagnostics(msg);
        }
        break;

      default:
        break;
    }
  }

  void _sendRpcCommand(String method, Map<String, dynamic> params) {
    final proc = _process;
    if (proc == null) return;

    final id = _nextRequestId++;
    _pendingRpcMethods[id] = method;
    final payload = AndroidDeviceRunnerService.encodeDaemonCommand(
      id: id,
      method: method,
      params: params,
    );
    try {
      proc.stdin.write(payload);
    } catch (e) {
      _appendLog(
        tr(
          'Erro ao enviar comando ($method): $e',
          'Error sending command ($method): $e',
          'Error al enviar el comando ($method): $e',
        ),
        isError: true,
      );
    }
  }

  /// Sends a Hot Reload command (`app.restart`, `fullRestart: false`) to the running device.
  Future<void> hotReload({String reason = 'manual'}) async {
    final appId = state.activeAppId;
    if (!state.supportsHotReload) {
      _appendLog(
        'ℹ️ Hot Reload is only available in Debug mode '
        '(current: ${state.runMode.label}). Stop and relaunch in Debug to use it.',
        isSystem: true,
      );
      return;
    }
    if (!state.isRunningOrReloading || appId == null || _process == null) {
      return;
    }

    state = state.copyWith(status: DeviceRunStatus.reloading);
    final reasonLabel = switch (reason) {
      'manual' => tr('manual', 'manual', 'manual'),
      'save' => tr('ao salvar', 'on save', 'al guardar'),
      _ => reason,
    };
    _appendLog(
      tr(
        '⚡ Executando Hot Reload ($reasonLabel)...',
        '⚡ Running Hot Reload ($reasonLabel)...',
        '⚡ Ejecutando Hot Reload ($reasonLabel)...',
      ),
      isSystem: true,
    );
    _sendRpcCommand('app.restart', {
      'appId': appId,
      'fullRestart': false,
      'reason': reason,
    });
  }

  /// Sends a full Hot Restart command (`app.restart`, `fullRestart: true`) to the running device.
  Future<void> hotRestart() async {
    final appId = state.activeAppId;
    if (!state.supportsHotReload) {
      _appendLog(
        'ℹ️ Hot Restart is only available in Debug mode '
        '(current: ${state.runMode.label}).',
        isSystem: true,
      );
      return;
    }
    if (!state.isRunningOrReloading || appId == null || _process == null) {
      return;
    }

    state = state.copyWith(status: DeviceRunStatus.reloading);
    _appendLog(
      tr(
        '🔄 Executando Hot Restart...',
        '🔄 Running Hot Restart...',
        '🔄 Ejecutando Hot Restart...',
      ),
      isSystem: true,
    );
    _sendRpcCommand('app.restart', {
      'appId': appId,
      'fullRestart': true,
      'reason': 'restart',
    });
  }

  /// Called when code inside [projectPath] is persisted to disk (Editor save, AI generation, Widget Studio).
  /// Debounces rapid writes and triggers real-time Hot Reload if an Android session is running for that project.
  void onCodeSaved(String projectPath) {
    if (!state.supportsHotReload) return;
    if (!state.isRunningOrReloading || state.projectPath == null) return;

    final activeNorm = p.normalize(state.projectPath!).toLowerCase();
    final savedNorm = p.normalize(projectPath).toLowerCase();
    if (activeNorm != savedNorm) return;

    _reloadDebounceTimer?.cancel();
    _reloadDebounceTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted && state.isRunningOrReloading) {
        hotReload(reason: 'save');
      }
    });
  }

  /// Stops the active Android debug session and terminates child processes cleanly.
  Future<void> stopSession({bool silent = false}) async {
    _userRequestedStop = true;
    _reloadDebounceTimer?.cancel();
    _reloadDebounceTimer = null;
    _stopBuildHeartbeat();
    _runtimeCrashDebounceTimer?.cancel();
    _runtimeCrashDebounceTimer = null;

    final proc = _process;
    final appId = state.activeAppId;
    _process = null;

    if (proc != null) {
      if (appId != null) {
        try {
          final id = _nextRequestId++;
          proc.stdin.write(
            AndroidDeviceRunnerService.encodeDaemonCommand(
              id: id,
              method: 'app.stop',
              params: {'appId': appId},
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 250));
        } catch (_) {}
      }
      _cleanupSubscriptions();
      await _service.killProcessTree(proc);
    } else {
      _cleanupSubscriptions();
    }

    _pendingRpcMethods.clear();

    if (!mounted) return;
    if (!silent) {
      _appendLog(
        tr(
          '⏹️ Debug no aparelho encerrado.',
          '⏹️ Device debugging stopped.',
          '⏹️ Depuración en el dispositivo finalizada.',
        ),
        isSystem: true,
      );
      state = state.copyWith(
        status: DeviceRunStatus.idle,
        activeAppId: null,
        vmServiceUri: null,
        devToolsUri: null,
        liveDeviceScreen: null,
        progressMessage: null,
      );
    }
  }

  void clearLogs() {
    state = state.copyWith(logs: const []);
  }

  /// Starts an `adb logcat` capture filtered to the app package of the
  /// project at [projectPath] (or the active session project), so startup
  /// crashes of an already-installed build (e.g. from the Play Store) show
  /// up in the console without reinstalling anything.
  ///
  /// Independent from the run session: it can capture while no FLRD session
  /// is active, which is exactly the store-build crash scenario.
  Future<bool> startLogcatCapture({String? projectPath}) async {
    if (kIsWeb) {
      _appendLog(
        'Logcat capture requires the FLRD Desktop app.',
        isError: true,
      );
      return false;
    }
    if (state.isLogcatActive) return true;

    final device = state.selectedDevice;
    if (device == null) {
      _appendLog(
        '❌ Logcat: no Android device selected. Scan for devices first.',
        isError: true,
      );
      return false;
    }

    final effectiveProjectPath = projectPath ?? state.projectPath;
    final packageId = effectiveProjectPath == null
        ? null
        : _service.resolveAndroidPackageId(effectiveProjectPath);
    if (packageId == null || packageId.isEmpty) {
      _appendLog(
        '❌ Logcat: could not resolve the Android applicationId from '
        '${effectiveProjectPath ?? 'the current project'} '
        '(android/app/build.gradle[.kts]). Capture not started.',
        isError: true,
      );
      return false;
    }

    try {
      await _service.clearLogcat(deviceId: device.id);
      final proc = await _service.startLogcatProcess(deviceId: device.id);
      if (!mounted) {
        await _service.killProcessTree(proc);
        return false;
      }

      final filter = LogcatCrashFilter(packageId: packageId);
      _logcatProcess = proc;
      _logcatSub = proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          if (!filter.accept(line)) return;
          _appendLog(
            '[logcat] ${line.trimRight()}',
            isError: LogcatCrashFilter.isErrorLine(line),
          );
          _inspectStreamedLineForDiagnostics(line);
        },
        onDone: () {
          if (_logcatProcess == proc) {
            _logcatProcess = null;
            _logcatSub = null;
            if (mounted && state.isLogcatActive) {
              state = state.copyWith(
                isLogcatActive: false,
                logcatPackageId: null,
              );
              _appendLog('⏹️ Logcat capture ended.', isSystem: true);
            }
          }
        },
        onError: (_) {},
      );
      unawaited(proc.stderr.drain<void>().catchError((_) {}));

      state = state.copyWith(isLogcatActive: true, logcatPackageId: packageId);
      _appendLog(
        '📋 Logcat capture started for $packageId on ${device.name}. '
        'Open the app on the device; crashes will appear here. '
        'Press Logcat again to stop.',
        isSystem: true,
      );
      return true;
    } catch (e) {
      _appendLog('❌ Logcat failed to start: $e', isError: true);
      return false;
    }
  }

  /// Stops the live logcat capture, if any.
  Future<void> stopLogcatCapture() async {
    final proc = _logcatProcess;
    _logcatProcess = null;
    await _logcatSub?.cancel();
    _logcatSub = null;
    if (proc != null) {
      await _service.killProcessTree(proc);
    }
    if (!mounted) return;
    if (state.isLogcatActive) {
      state = state.copyWith(isLogcatActive: false, logcatPackageId: null);
      _appendLog('⏹️ Logcat capture stopped.', isSystem: true);
    }
  }

  /// Toggles the logcat capture for [projectPath].
  Future<bool> toggleLogcatCapture({String? projectPath}) async {
    if (state.isLogcatActive) {
      await stopLogcatCapture();
      return false;
    }
    return startLogcatCapture(projectPath: projectPath);
  }

  /// Applies a discovered compatible JDK via `flutter config --jdk-dir` and
  /// automatically relaunches the current project on the selected Android device.
  Future<bool> applyCompatibleJdkAndRelaunch({String? jdkPath}) async {
    final targetPath =
        (jdkPath ?? state.buildDiagnostic?.compatibleJdk?.path)?.trim();
    if (targetPath == null || targetPath.isEmpty || state.isApplyingBuildFix) {
      return false;
    }

    state = state.copyWith(isApplyingBuildFix: true);
    _appendLog(
      tr(
        '🛠️ Configurando `flutter config --jdk-dir="$targetPath"`...',
        '🛠️ Configuring `flutter config --jdk-dir="$targetPath"`...',
        '🛠️ Configurando `flutter config --jdk-dir="$targetPath"`...',
      ),
      isSystem: true,
    );

    final ok = await _service.configureFlutterJdkDir(targetPath);
    if (!mounted) return false;

    if (!ok) {
      state = state.copyWith(isApplyingBuildFix: false);
      _appendLog(
        tr(
          '❌ Não foi possível aplicar `--jdk-dir`. Execute no terminal: flutter config --jdk-dir="$targetPath"',
          '❌ Could not apply `--jdk-dir`. Run in terminal: flutter config --jdk-dir="$targetPath"',
          '❌ No se pudo aplicar `--jdk-dir`. Ejecuta en la terminal: flutter config --jdk-dir="$targetPath"',
        ),
        isError: true,
      );
      return false;
    }

    _appendLog(
      tr(
        '✅ JDK compatível salvo no Flutter! Relançando app no dispositivo...',
        '✅ Compatible JDK saved in Flutter! Relaunching app on the device...',
        '✅ ¡JDK compatible guardado en Flutter! Relanzando la app en el dispositivo...',
      ),
      isSystem: true,
    );
    state = state.copyWith(
      isApplyingBuildFix: false,
      buildDiagnostic: null,
      errorMessage: null,
    );

    final projectPath = state.projectPath;
    if (projectPath != null && projectPath.trim().isNotEmpty) {
      await _service.stopProjectGradleDaemons(projectPath: projectPath);
      if (!mounted) return false;
      return launchProject(projectPath, device: state.selectedDevice);
    }
    return true;
  }

  /// Applies FLRD's Windows CMake host-toolchain fix (when requested), stops stale
  /// Gradle daemons so updated MSVC/PATH env takes effect, clears `android/app/.cxx`,
  /// and relaunches the app on the active device.
  Future<bool> applyCmakeFixAndRelaunch() async {
    final projectPath = state.projectPath?.trim();
    final diagnostic = state.buildDiagnostic;
    if (projectPath == null ||
        projectPath.isEmpty ||
        diagnostic == null ||
        !diagnostic.canAutoFixCmake ||
        state.isApplyingBuildFix) {
      return false;
    }

    state = state.copyWith(isApplyingBuildFix: true);

    if (diagnostic.canFixCmakeHostToolchain) {
      _appendLog(
        tr(
          '🛠️ Configurando HOST_C_COMPILER / glslc no CMakeLists.txt...',
          '🛠️ Configuring HOST_C_COMPILER / glslc in CMakeLists.txt...',
          '🛠️ Configurando HOST_C_COMPILER / glslc en CMakeLists.txt...',
        ),
        isSystem: true,
      );
      final patched = await _service.applyWindowsHostToolchainCmakeFix(
        projectPath,
        msvcCompilerPath: diagnostic.detectedToolPath,
      );
      if (!mounted) return false;
      if (!patched) {
        state = state.copyWith(isApplyingBuildFix: false);
        _appendLog(
          tr(
            '❌ Não foi possível atualizar android/app/src/main/cpp/CMakeLists.txt.',
            '❌ Could not update android/app/src/main/cpp/CMakeLists.txt.',
            '❌ No se pudo actualizar android/app/src/main/cpp/CMakeLists.txt.',
          ),
          isError: true,
        );
        return false;
      }
    }

    _appendLog(
      tr(
        '🛑 Encerrando Gradle Daemon antigo para carregar INCLUDE / LIB / PATH atualizados...',
        '🛑 Stopping old Gradle Daemon to load updated INCLUDE / LIB / PATH...',
        '🛑 Deteniendo el antiguo Gradle Daemon para cargar INCLUDE / LIB / PATH actualizados...',
      ),
      isSystem: true,
    );
    await _service.stopProjectGradleDaemons(projectPath: projectPath);
    if (!mounted) return false;

    if (diagnostic.canClearCxxCache) {
      _appendLog(
        tr(
          '🧹 Limpando cache android/app/.cxx...',
          '🧹 Clearing android/app/.cxx cache...',
          '🧹 Limpiando caché android/app/.cxx...',
        ),
        isSystem: true,
      );
      final cleared = await _service.clearAndroidCxxCache(projectPath);
      if (!mounted) return false;
      if (!cleared) {
        state = state.copyWith(isApplyingBuildFix: false);
        _appendLog(
          tr(
            '❌ Não foi possível limpar android/app/.cxx (verifique se nenhum processo trava a pasta).',
            '❌ Could not clear android/app/.cxx (make sure no process is locking the folder).',
            '❌ No se pudo limpiar android/app/.cxx (verifica que ningún proceso bloquee la carpeta).',
          ),
          isError: true,
        );
        return false;
      }
    }

    _appendLog(
      tr(
        '✅ Ambiente CMake atualizado! Relançando app com PATH/Ninja/MSVC atualizados...',
        '✅ CMake environment updated! Relaunching app with updated PATH/Ninja/MSVC...',
        '✅ ¡Entorno CMake actualizado! Relanzando la app con PATH/Ninja/MSVC actualizados...',
      ),
      isSystem: true,
    );
    state = state.copyWith(
      isApplyingBuildFix: false,
      buildDiagnostic: null,
      errorMessage: null,
    );

    return launchProject(projectPath, device: state.selectedDevice);
  }

  /// Re-scans connected ADB/Android devices and automatically relaunches the
  /// active project when a device becomes ready again.
  Future<bool> rescanAndRelaunch({String? projectPath}) async {
    final effectiveProject = (projectPath ?? state.projectPath)?.trim();
    final previousDeviceId = state.selectedDevice?.id;
    _appendLog(
      tr(
        '🔄 Re-detectando dispositivos Android conectados via ADB...',
        '🔄 Re-detecting Android devices connected via ADB...',
        '🔄 Redetectando dispositivos Android conectados vía ADB...',
      ),
      isSystem: true,
    );
    await scanDevices();
    if (!mounted) return false;
    if (state.devices.isEmpty) {
      _appendLog(
        tr(
          '⚠️ Nenhum aparelho Android pronto detectado ainda. Verifique o cabo USB e tente novamente.',
          '⚠️ No ready Android device detected yet. Check the USB cable and try again.',
          '⚠️ Aún no se detectó ningún dispositivo Android listo. Revisa el cable USB e inténtalo de nuevo.',
        ),
        isError: true,
      );
      return false;
    }

    final target = state.devices.firstWhere(
      (d) => d.id == previousDeviceId,
      orElse: () => state.selectedDevice ?? state.devices.first,
    );
    selectDevice(target);
    if (effectiveProject == null || effectiveProject.isEmpty) {
      return true;
    }
    return launchProject(effectiveProject, device: target);
  }

  /// Invokes [GeminiAiService.analyzeAndBuildAppFix] for the current
  /// diagnostic card, scanning local project files (including native submodules)
  /// and extracting verified code patches when applicable.
  Future<String?> generateAiDiagnosisForCurrentDiagnostic({
    String? projectPath,
    String? apiKey,
    http.Client? httpClient,
  }) async {
    final diagnostic = state.buildDiagnostic;
    if (diagnostic == null || diagnostic.isGeneratingAiFix) return null;

    final generation = _launchGeneration;
    final effectiveProjectPath =
        (projectPath ?? state.projectPath ?? '').trim();
    final effectiveLogs = diagnostic.relevantLogLines.isNotEmpty
        ? diagnostic.relevantLogLines
        : (_currentRunLines.isNotEmpty
            ? List<String>.from(_currentRunLines)
            : state.logs.map((e) => e.message).toList());

    state = state.copyWith(
      buildDiagnostic: diagnostic.copyWith(
        isGeneratingAiFix: true,
        aiFixError: null,
      ),
    );

    try {
      final result = await GeminiAiService.analyzeAndBuildAppFix(
        projectPath: effectiveProjectPath,
        issueTitle: diagnostic.title,
        crashLogs: effectiveLogs,
        affectedLocation: diagnostic.affectedLocation,
        apiKey: apiKey,
        httpClient: httpClient ?? _aiHttpClient,
      );
      if (!mounted || generation != _launchGeneration) return null;
      final current = state.buildDiagnostic;
      if (current == null) return null;

      final mergedPatches = DiagnosticCodeFixService.mergeValidatedPatches(
        projectPath: effectiveProjectPath,
        primary: result.patches,
        secondary: current.suggestedPatches,
      );

      final updatedDiag = current.copyWith(
        isGeneratingAiFix: false,
        aiFixSuggestion: result.explanationMarkdown,
        suggestedPatches: mergedPatches,
        aiFixError: null,
      );

      state = state.copyWith(buildDiagnostic: updatedDiag);
      final patchNote = mergedPatches.isNotEmpty
          ? tr(
              ' (${mergedPatches.length} patch(es) pronto(s))',
              ' (${mergedPatches.length} patch(es) ready)',
              ' (${mergedPatches.length} parche(s) listo(s))',
            )
          : '';
      _appendLog(
        tr(
          '🤖 Análise de IA concluída para: ${diagnostic.title}$patchNote',
          '🤖 AI analysis completed for: ${diagnostic.title}$patchNote',
          '🤖 Análisis de IA completado para: ${diagnostic.title}$patchNote',
        ),
        isSystem: true,
      );
      _appendResolutionBlock(
        updatedDiag,
        aiSummary: result.explanationMarkdown,
      );
      return result.explanationMarkdown;
    } catch (e) {
      if (!mounted || generation != _launchGeneration) return null;
      final current = state.buildDiagnostic;
      if (current != null) {
        state = state.copyWith(
          buildDiagnostic: current.copyWith(
            isGeneratingAiFix: false,
            aiFixError: tr(
              'Falha ao analisar erro com IA: $e',
              'Failed to analyze error with AI: $e',
              'Error al analizar el fallo con IA: $e',
            ),
          ),
        );
      }
      return null;
    }
  }

  /// Applies [selectedPatches] (or all [AndroidBuildDiagnostic.suggestedPatches])
  /// inside the active project with automatic backup and selective `.cxx` cleanup.
  Future<AppPatchApplyResult> applyDiagnosticPatches({
    String? projectPath,
    List<DiagnosticFilePatch>? selectedPatches,
    bool relaunchAfterApply = false,
  }) async {
    final diagnostic = state.buildDiagnostic;
    final effectiveProject = (projectPath ?? state.projectPath ?? '').trim();
    if (diagnostic == null || state.isApplyingBuildFix) {
      return AppPatchApplyResult(
        appliedCount: 0,
        errorMessage: tr(
          'Nenhum diagnóstico ativo ou aplicação em andamento.',
          'No active diagnostic or patch application already in progress.',
          'No hay ningún diagnóstico activo o ya hay una aplicación en curso.',
        ),
      );
    }

    final toApply = selectedPatches ?? diagnostic.suggestedPatches;
    if (toApply.isEmpty) {
      return AppPatchApplyResult(
        appliedCount: 0,
        errorMessage: tr(
          'Nenhum patch disponível para aplicar.',
          'No patches available to apply.',
          'No hay parches disponibles para aplicar.',
        ),
      );
    }

    state = state.copyWith(isApplyingBuildFix: true);
    _appendLog(
      tr(
        '🛠️ Aplicando ${toApply.length} correção(ões) no projeto...',
        '🛠️ Applying ${toApply.length} fix(es) to the project...',
        '🛠️ Aplicando ${toApply.length} corrección(es) en el proyecto...',
      ),
      isSystem: true,
    );

    final result = await DiagnosticCodeFixService.applyPatches(
      projectPath: effectiveProject,
      patches: toApply,
    );
    if (!mounted) return result;

    if (!result.isSuccess) {
      state = state.copyWith(isApplyingBuildFix: false);
      _appendLog(
        '❌ ${result.errorMessage ?? tr('Falha ao aplicar patches.', 'Failed to apply patches.', 'Error al aplicar los parches.')}',
        isError: true,
      );
      return result;
    }

    for (final file in result.modifiedFiles) {
      _appendLog(
        tr(
          '✅ Correção aplicada em: $file',
          '✅ Fix applied to: $file',
          '✅ Corrección aplicada en: $file',
        ),
        isSystem: true,
        isResolution: true,
      );
    }
    if (result.backupDir != null) {
      _appendLog(
        tr(
          '💾 Backup salvo em: ${result.backupDir}',
          '💾 Backup saved to: ${result.backupDir}',
          '💾 Copia de seguridad guardada en: ${result.backupDir}',
        ),
        isSystem: true,
        isResolution: true,
      );
    }
    if (result.clearedCxxCache) {
      _appendLog(
        tr(
          '🧹 Cache nativo .cxx limpo para garantir recompilação C++/Vulkan.',
          '🧹 Native .cxx cache cleared to ensure C++/Vulkan recompilation.',
          '🧹 Caché nativa .cxx limpiada para asegurar la recompilación C++/Vulkan.',
        ),
        isSystem: true,
        isResolution: true,
      );
    }

    final modifiedDartFiles = result.modifiedFiles
        .where((f) => f.toLowerCase().endsWith('.dart'))
        .toList(growable: false);
    if (modifiedDartFiles.isNotEmpty && _shouldRunPostPatchDartVerification) {
      final verify = await DartVerificationService.verifyDartFiles(
        projectPath: effectiveProject,
        targetFiles: modifiedDartFiles,
        processRunner: _verificationProcessRunner,
      );
      if (!mounted) return result;
      if (verify.passed) {
        _appendLog(
          tr(
            '✅ Verificação flutter analyze aprovada em ${modifiedDartFiles.length} arquivo(s) Dart.',
            '✅ flutter analyze check passed on ${modifiedDartFiles.length} Dart file(s).',
            '✅ Verificación de flutter analyze aprobada en ${modifiedDartFiles.length} archivo(s) Dart.',
          ),
          isSystem: true,
          isResolution: true,
        );
      } else if (!verify.skipped) {
        _appendLog(
          _formatPostPatchVerifyFailureLog(verify),
          isError: true,
          isSystem: true,
        );
      }
    }

    final remainingPatches = diagnostic.suggestedPatches
        .where((p) => !toApply.contains(p))
        .toList(growable: false);

    state = state.copyWith(
      isApplyingBuildFix: false,
      buildDiagnostic: diagnostic.copyWith(
        suggestedPatches: remainingPatches,
        lastAppliedBackupDir: result.backupDir,
        appliedFixSummary: tr(
          'Aplicado em: ${result.modifiedFiles.join(", ")}',
          'Applied to: ${result.modifiedFiles.join(", ")}',
          'Aplicado en: ${result.modifiedFiles.join(", ")}',
        ),
      ),
    );

    if (relaunchAfterApply &&
        effectiveProject.isNotEmpty &&
        state.selectedDevice != null) {
      _appendLog(
        tr(
          '🚀 Relançando projeto no aparelho após aplicar correções...',
          '🚀 Relaunching project on the device after applying fixes...',
          '🚀 Relanzando el proyecto en el dispositivo tras aplicar las correcciones...',
        ),
        isSystem: true,
      );
      await launchProject(effectiveProject, device: state.selectedDevice);
    }
    return result;
  }

  /// Restores the original file contents from the last patch backup directory.
  Future<bool> revertLastDiagnosticPatches({String? projectPath}) async {
    final diagnostic = state.buildDiagnostic;
    final backupDir = diagnostic?.lastAppliedBackupDir?.trim();
    final effectiveProject = (projectPath ?? state.projectPath ?? '').trim();
    if (diagnostic == null ||
        backupDir == null ||
        backupDir.isEmpty ||
        effectiveProject.isEmpty ||
        state.isApplyingBuildFix) {
      return false;
    }

    state = state.copyWith(isApplyingBuildFix: true);
    final restored = await DiagnosticCodeFixService.revertBackup(
      projectPath: effectiveProject,
      backupDir: backupDir,
    );
    if (!mounted) return false;

    if (restored.isEmpty) {
      state = state.copyWith(isApplyingBuildFix: false);
      _appendLog(
        tr(
          '⚠️ Não foi possível restaurar o backup de patches.',
          '⚠️ Could not restore the patch backup.',
          '⚠️ No se pudo restaurar la copia de seguridad de los parches.',
        ),
        isError: true,
      );
      return false;
    }

    _appendLog(
      tr(
        '↩️ Backup restaurado em: ${restored.join(", ")}',
        '↩️ Backup restored to: ${restored.join(", ")}',
        '↩️ Copia de seguridad restaurada en: ${restored.join(", ")}',
      ),
      isSystem: true,
      isResolution: true,
    );
    final reEnriched =
        DiagnosticCodeFixService.enrichDiagnosticWithLocalAnalysis(
      diagnostic.copyWith(
        lastAppliedBackupDir: null,
        appliedFixSummary: null,
      ),
      projectPath: effectiveProject,
      crashLogs: _currentRunLines,
    );
    state = state.copyWith(
      isApplyingBuildFix: false,
      buildDiagnostic: reEnriched,
    );
    return true;
  }

  void dismissBuildDiagnostic() {
    state = state.copyWith(buildDiagnostic: null);
  }

  /// Captures a screenshot from the currently connected Android device.
  Future<({String? filePath, String? errorMessage})> captureDeviceScreenshot({
    String? projectPath,
  }) async {
    final targetProject = projectPath ?? state.projectPath;
    final res = await _service.captureDeviceScreenshot(
      deviceId: state.selectedDevice?.id,
      projectPath: targetProject,
    );
    if (res.filePath != null) {
      _appendLog(
        tr(
          '📸 Captura de tela salva em: ${res.filePath}',
          '📸 Screenshot saved to: ${res.filePath}',
          '📸 Captura de pantalla guardada en: ${res.filePath}',
        ),
      );
    } else if (res.errorMessage != null) {
      _appendLog('⚠️ ${res.errorMessage}', isError: true);
    }
    return res;
  }

  void dismissError() {
    state = state.copyWith(
      status: DeviceRunStatus.idle,
      errorMessage: null,
      buildDiagnostic: null,
    );
  }

  /// Forces an immediate refresh of the active screen visible on the device.
  Future<void> refreshLiveDeviceScreen() async {
    await _liveScreenTracker?.refreshNow();
  }

  void _startLiveScreenTracking(String wsUri) {
    if (kIsWeb) return;
    if (_liveScreenTrackerFactory == null && _isFlutterTestEnvironment) {
      return;
    }

    _stopLiveScreenTracking();
    final tracker =
        _liveScreenTrackerFactory?.call() ?? LiveDeviceScreenTrackerService();
    _liveScreenTracker = tracker;
    _liveScreenSub = tracker.updates.listen((snapshot) {
      if (!mounted) return;
      if (!snapshot.sameScreenAs(state.liveDeviceScreen)) {
        state = state.copyWith(liveDeviceScreen: snapshot);
      }
    });
    unawaited(
      tracker.start(vmServiceUri: wsUri, projectPath: state.projectPath),
    );
  }

  void _stopLiveScreenTracking() {
    _liveScreenSub?.cancel();
    _liveScreenSub = null;
    final tracker = _liveScreenTracker;
    _liveScreenTracker = null;
    if (tracker != null) {
      unawaited(tracker.dispose());
    }
  }

  void _cleanupSubscriptions() {
    _stopBuildHeartbeat();
    _stopLiveScreenTracking();
    _runtimeCrashDebounceTimer?.cancel();
    _runtimeCrashDebounceTimer = null;
    _exitDrainTimer?.cancel();
    _exitDrainTimer = null;
    _stdoutSub?.cancel();
    _stdoutSub = null;
    _stderrSub?.cancel();
    _stderrSub = null;
  }

  @override
  void dispose() {
    _reloadDebounceTimer?.cancel();
    _cleanupSubscriptions();
    final proc = _process;
    _process = null;
    if (proc != null) {
      _service.killProcessTree(proc);
    }
    final logcatProc = _logcatProcess;
    _logcatProcess = null;
    _logcatSub?.cancel();
    _logcatSub = null;
    if (logcatProc != null) {
      _service.killProcessTree(logcatProc);
    }
    super.dispose();
  }
}

final androidDeviceRunnerServiceProvider = Provider<AndroidDeviceRunnerService>(
  (ref) {
    return AndroidDeviceRunnerService();
  },
);

final aiDiagnosticHttpClientProvider = Provider<http.Client?>((ref) => null);

final diagnosticVerificationProcessRunnerProvider =
    Provider<VerificationProcessRunner?>((ref) => null);

final liveScreenTrackerFactoryProvider = Provider<LiveScreenTrackerFactory?>(
  (ref) => null,
);

final androidDebugProvider =
    StateNotifierProvider<AndroidDebugNotifier, AndroidDebugState>((ref) {
  final service = ref.watch(androidDeviceRunnerServiceProvider);
  final httpClient = ref.watch(aiDiagnosticHttpClientProvider);
  final verificationRunner = ref.watch(
    diagnosticVerificationProcessRunnerProvider,
  );
  final liveScreenTrackerFactory = ref.watch(
    liveScreenTrackerFactoryProvider,
  );
  return AndroidDebugNotifier(
    service,
    aiHttpClient: httpClient,
    verificationProcessRunner: verificationRunner,
    liveScreenTrackerFactory: liveScreenTrackerFactory,
  );
});
