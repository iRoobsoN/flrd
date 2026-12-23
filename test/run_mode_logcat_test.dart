import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flrd/features/studio/models/connected_device.dart';
import 'package:flrd/features/studio/models/flutter_run_mode.dart';
import 'package:flrd/features/studio/providers/android_debug_provider.dart';
import 'package:flrd/features/studio/services/android_device_runner_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeStdin implements IOSink {
  final List<String> written = [];
  final Completer<void> _done = Completer<void>();

  @override
  Encoding encoding = utf8;

  @override
  void add(List<int> data) => write(encoding.decode(data));

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  Future<void> close() async {
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> flush() async {}

  @override
  void write(Object? object) => written.add(object.toString());

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) {
    write(objects.join(separator));
  }

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void writeln([Object? object = '']) => write('$object\n');
}

class _FakeProcess implements Process {
  final StreamController<List<int>> _stdout =
      StreamController<List<int>>.broadcast();
  final StreamController<List<int>> _stderr =
      StreamController<List<int>>.broadcast();
  final _FakeStdin fakeStdin = _FakeStdin();
  final Completer<int> _exit = Completer<int>();
  bool killed = false;

  @override
  int get pid => 31337;

  void emit(String line) {
    if (!_stdout.isClosed) _stdout.add(utf8.encode('$line\n'));
  }

  @override
  Future<int> get exitCode => _exit.future;

  @override
  Stream<List<int>> get stdout => _stdout.stream;

  @override
  Stream<List<int>> get stderr => _stderr.stream;

  @override
  IOSink get stdin => fakeStdin;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    if (!_exit.isCompleted) _exit.complete(0);
    return true;
  }

  Future<void> dispose() async {
    await _stdout.close();
    await _stderr.close();
  }
}

void main() {
  group('FlutterRunMode', () {
    test('only debug supports hot reload; release has no VM service', () {
      expect(FlutterRunMode.debug.supportsHotReload, isTrue);
      expect(FlutterRunMode.profile.supportsHotReload, isFalse);
      expect(FlutterRunMode.release.supportsHotReload, isFalse);
      expect(FlutterRunMode.debug.supportsVmService, isTrue);
      expect(FlutterRunMode.profile.supportsVmService, isTrue);
      expect(FlutterRunMode.release.supportsVmService, isFalse);
    });

    test('run arguments add the mode flag only outside debug', () {
      expect(
        AndroidDeviceRunnerService.buildRunArguments(deviceId: 'PIX1'),
        ['run', '--machine', '-d', 'PIX1'],
      );
      expect(
        AndroidDeviceRunnerService.buildRunArguments(
          deviceId: 'PIX1',
          runMode: FlutterRunMode.profile,
        ),
        ['run', '--machine', '--profile', '-d', 'PIX1'],
      );
      expect(
        AndroidDeviceRunnerService.buildRunArguments(
          deviceId: 'PIX1',
          runMode: FlutterRunMode.release,
        ),
        ['run', '--machine', '--release', '-d', 'PIX1'],
      );
    });
  });

  group('package id resolution', () {
    test('parses applicationId from Groovy and Kotlin DSL gradle', () {
      expect(
        AndroidDeviceRunnerService.parseApplicationIdFromGradle(
          'android { defaultConfig { applicationId "com.habits.hero" } }',
        ),
        'com.habits.hero',
      );
      expect(
        AndroidDeviceRunnerService.parseApplicationIdFromGradle(
          'defaultConfig { applicationId = "com.habits.hero" }',
        ),
        'com.habits.hero',
      );
      expect(
        AndroidDeviceRunnerService.parseApplicationIdFromGradle(
          'namespace = "com.habits.hero"',
        ),
        isNull,
      );
    });

    test('parses manifest package as fallback', () {
      expect(
        AndroidDeviceRunnerService.parsePackageFromManifest(
          '<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.habits.hero">',
        ),
        'com.habits.hero',
      );
    });

    test('resolveAndroidPackageId reads the project gradle file', () {
      final dir = Directory.systemTemp.createTempSync('flrd_pkg_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final gradle = File(
        p.join(dir.path, 'android', 'app', 'build.gradle.kts'),
      )..createSync(recursive: true);
      gradle.writeAsStringSync(
        'android { defaultConfig { applicationId = "com.habits.hero" } }',
      );

      final service = AndroidDeviceRunnerService();
      expect(service.resolveAndroidPackageId(dir.path), 'com.habits.hero');
      expect(service.resolveAndroidPackageId('/nonexistent/path'), isNull);
    });
  });

  group('LogcatCrashFilter', () {
    test('keeps package, flutter and crash lines; drops noise', () {
      final filter = LogcatCrashFilter(
        packageId: 'com.habits.hero',
        crashContextLines: 2,
      );
      expect(
        filter.accept(
          '12-23 10:00:00.000  1000  1000 I ActivityManager: Start proc com.habits.hero',
        ),
        isTrue,
      );
      expect(
        filter.accept(
          '12-23 10:00:01.000  2000  2000 D SomeOtherApp: unrelated noise',
        ),
        isFalse,
      );
      expect(
        filter.accept(
          '12-23 10:00:02.000  1234  1234 E AndroidRuntime: FATAL EXCEPTION: main',
        ),
        isTrue,
      );
      // Stack frames without the package survive inside the context window.
      expect(
        filter.accept(
          '12-23 10:00:02.001  1234  1234 E AndroidRuntime: \tat android.app.ActivityThread.main(ActivityThread.java:1)',
        ),
        isTrue,
      );
      expect(
        filter.accept('12-23 10:00:02.002  1234  1234 E DEBUG: backtrace:'),
        isTrue,
      );
      // Context window exhausted: noise is dropped again.
      expect(
        filter.accept(
          '12-23 10:00:03.000  2000  2000 D SomeOtherApp: more noise',
        ),
        isFalse,
      );
    });

    test('logcat arguments target the selected device', () {
      expect(
        AndroidDeviceRunnerService.buildLogcatArguments(deviceId: 'PIX1'),
        ['-s', 'PIX1', 'logcat', '-v', 'threadtime'],
      );
    });
  });

  group('AndroidDebugNotifier run mode + logcat', () {
    late Directory projectDir;
    late _FakeProcess runProcess;
    late _FakeProcess logcatProcess;
    late List<List<String>> startedCommands;

    setUp(() {
      projectDir = Directory.systemTemp.createTempSync('flrd_run_mode_test_');
      File(p.join(projectDir.path, 'pubspec.yaml'))
          .writeAsStringSync('name: hero\nversion: 1.1.1\n');
      final gradle = File(
        p.join(projectDir.path, 'android', 'app', 'build.gradle.kts'),
      )..createSync(recursive: true);
      gradle.writeAsStringSync(
        'android { defaultConfig { applicationId = "com.habits.hero" } }',
      );
      runProcess = _FakeProcess();
      logcatProcess = _FakeProcess();
      startedCommands = [];
    });

    tearDown(() async {
      await runProcess.dispose();
      await logcatProcess.dispose();
      if (projectDir.existsSync()) projectDir.deleteSync(recursive: true);
    });

    AndroidDebugNotifier buildNotifier() {
      final service = AndroidDeviceRunnerService(
        environmentProvider: () => const {},
        fileExists: (_) => false,
        dirExists: (_) => false,
        isWindowsOverride: false,
        processRunner: (executable, arguments,
            {workingDirectory, runInShell = true}) async {
          if (executable == 'flutter' && arguments.first == 'devices') {
            return ProcessResult(
              1,
              0,
              jsonEncode([
                {
                  'name': 'Galaxy S25 Ultra',
                  'id': 'S25ULTRA',
                  'isSupported': true,
                  'targetPlatform': 'android-arm64',
                  'emulator': false,
                  'sdk': 'Android 16',
                },
              ]),
              '',
            );
          }
          if (executable == 'which') {
            return ProcessResult(2, 0, '/fake/platform-tools/adb\n', '');
          }
          if (executable.endsWith('adb')) {
            return ProcessResult(3, 0, '', '');
          }
          return ProcessResult(4, 1, '', 'unexpected: $executable');
        },
        processStarter: (executable, arguments,
            {workingDirectory, runInShell = true}) async {
          startedCommands.add([executable, ...arguments]);
          if (arguments.contains('logcat')) return logcatProcess;
          return runProcess;
        },
      );
      return AndroidDebugNotifier(service);
    }

    test('release launch passes --release and blocks hot reload', () async {
      final notifier = buildNotifier();
      addTearDown(notifier.dispose);

      await notifier.scanDevices();
      notifier.selectRunMode(FlutterRunMode.release);
      expect(notifier.state.runMode, FlutterRunMode.release);

      final launched = await notifier.launchProject(projectDir.path);
      expect(launched, isTrue);
      expect(
        startedCommands.single,
        containsAllInOrder(['run', '--machine', '--release', '-d']),
      );

      runProcess.emit(
        '[{"event":"app.start","params":{"appId":"app-rel"}}]',
      );
      runProcess.emit(
        '[{"event":"app.started","params":{"appId":"app-rel"}}]',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifier.state.status, DeviceRunStatus.running);
      expect(notifier.state.supportsHotReload, isFalse);

      // Mode is locked while the session is active.
      notifier.selectRunMode(FlutterRunMode.debug);
      expect(notifier.state.runMode, FlutterRunMode.release);

      // Manual reload and save-reload are no-ops outside debug.
      await notifier.hotReload();
      await notifier.hotRestart();
      notifier.onCodeSaved(projectDir.path);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(runProcess.fakeStdin.written, isEmpty);
      expect(notifier.state.status, DeviceRunStatus.running);
      expect(
        notifier.state.logs.any(
          (l) => l.message.contains('Hot Reload is only available in Debug'),
        ),
        isTrue,
      );

      await notifier.stopSession();
    });

    test('logcat capture filters by package and stops cleanly', () async {
      final notifier = buildNotifier();
      addTearDown(notifier.dispose);

      await notifier.scanDevices();
      final started =
          await notifier.startLogcatCapture(projectPath: projectDir.path);
      expect(started, isTrue);
      expect(notifier.state.isLogcatActive, isTrue);
      expect(notifier.state.logcatPackageId, 'com.habits.hero');
      expect(
        startedCommands.last,
        containsAllInOrder(['-s', 'S25ULTRA', 'logcat']),
      );

      logcatProcess.emit(
        '12-23 10:00:00.000  1234  1234 E AndroidRuntime: FATAL EXCEPTION: main',
      );
      logcatProcess.emit(
        '12-23 10:00:00.001  1234  1234 E AndroidRuntime: Process: com.habits.hero, PID: 1234',
      );
      // Exhaust the crash context window, then noise must be dropped.
      for (var i = 0; i < 70; i++) {
        logcatProcess.emit(
          '12-23 10:00:01.000  1234  1234 E AndroidRuntime: \tat frame.$i(Frame.java:$i)',
        );
      }
      logcatProcess.emit(
        '12-23 10:00:02.000  9999  9999 D Unrelated: filtered noise marker',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final logcatLines = notifier.state.logs
          .where((l) => l.message.startsWith('[logcat]'))
          .map((l) => l.message)
          .toList();
      expect(logcatLines.first, contains('FATAL EXCEPTION'));
      expect(
        logcatLines.any((l) => l.contains('filtered noise marker')),
        isFalse,
      );
      expect(
        notifier.state.logs
            .firstWhere((l) => l.message.contains('FATAL EXCEPTION'))
            .isError,
        isTrue,
      );

      await notifier.stopLogcatCapture();
      expect(notifier.state.isLogcatActive, isFalse);
      expect(notifier.state.logcatPackageId, isNull);
    });

    test('logcat refuses to start without a resolvable package id', () async {
      final notifier = buildNotifier();
      addTearDown(notifier.dispose);

      await notifier.scanDevices();
      final emptyDir = Directory.systemTemp.createTempSync('flrd_no_pkg_test_');
      addTearDown(() => emptyDir.deleteSync(recursive: true));

      final started =
          await notifier.startLogcatCapture(projectPath: emptyDir.path);
      expect(started, isFalse);
      expect(notifier.state.isLogcatActive, isFalse);
      expect(
        notifier.state.logs.any(
          (l) => l.message.contains('could not resolve'),
        ),
        isTrue,
      );
    });
  });
}
