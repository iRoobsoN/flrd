import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../wizard/models/project_config.dart';

/// Result metadata returned by [NativeGradleAndIosInjector.inject].
class NativeConfigInjectionResult {
  final bool androidGradleUpdated;
  final int? appliedCompileSdk;
  final int appliedMinSdk;
  final bool appliedMultiDex;
  final bool iosUpdated;

  const NativeConfigInjectionResult({
    this.androidGradleUpdated = false,
    this.appliedCompileSdk,
    this.appliedMinSdk = 24,
    this.appliedMultiDex = false,
    this.iosUpdated = false,
  });
}

/// Applies real Android Gradle (`minSdk`, `multiDexEnabled`, and automatic
/// plugin-driven `compileSdk` detection) and iOS deployment target (`Podfile`
/// & `project.pbxproj`) settings selected in Step 6 (`NativeConfigTab`).
class NativeGradleAndIosInjector {
  NativeGradleAndIosInjector._();

  static const int _minSupportedCompileSdkFloor = 34;

  static Future<NativeConfigInjectionResult> inject({
    required String projectRoot,
    required ProjectConfig config,
  }) async {
    final normalizedRoot =
        projectRoot.isEmpty ? '.' : projectRoot.replaceAll('\\', p.separator);

    final detectedCompileSdk = await detectMaxPluginCompileSdk(normalizedRoot);
    final androidUpdated = await _patchAndroidGradle(
      projectRoot: normalizedRoot,
      minSdk: config.androidMinSdk,
      enableMultiDex: config.enableMultiDex,
      compileSdk: detectedCompileSdk,
    );
    final iosUpdated = await _patchIosDeploymentTarget(
      projectRoot: normalizedRoot,
      iosTarget: config.iosTarget,
    );

    return NativeConfigInjectionResult(
      androidGradleUpdated: androidUpdated,
      appliedCompileSdk: detectedCompileSdk,
      appliedMinSdk: config.androidMinSdk,
      appliedMultiDex: config.enableMultiDex,
      iosUpdated: iosUpdated,
    );
  }

  /// Inspects `.flutter-plugins-dependencies` written by `flutter pub add`/`get`
  /// and extracts the highest numeric `compileSdk` declared across resolved Android
  /// plugins (preventing first-run Gradle `compileSdk` mismatch errors without
  /// hardcoding transient SDK numbers).
  static Future<int?> detectMaxPluginCompileSdk(String projectRoot) async {
    final depsFile = File(
      p.normalize(p.join(projectRoot, '.flutter-plugins-dependencies')),
    );
    if (!await depsFile.exists()) return null;

    try {
      final raw = await depsFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final plugins = decoded['plugins'];
      if (plugins is! Map) return null;
      final androidPlugins = plugins['android'];
      if (androidPlugins is! List) return null;

      int? maxSdk;
      final sdkPatterns = [
        RegExp(r'\bcompileSdk\s*=\s*(\d{2})\b'),
        RegExp(r'\bcompileSdkVersion\s*\(?\s*(\d{2})\s*\)?'),
        RegExp(r'\bcompileSdk\s+(\d{2})\b'),
        RegExp(r'android-(\d{2})\b'),
      ];

      for (final entry in androidPlugins) {
        if (entry is! Map) continue;
        final pluginPath = entry['path']?.toString().trim();
        if (pluginPath == null || pluginPath.isEmpty) continue;

        for (final gradleName in const ['build.gradle.kts', 'build.gradle']) {
          final gradleFile = File(
            p.normalize(p.join(pluginPath, 'android', gradleName)),
          );
          if (!await gradleFile.exists()) continue;
          final content = await gradleFile.readAsString();
          for (final pattern in sdkPatterns) {
            for (final match in pattern.allMatches(content)) {
              final parsed = int.tryParse(match.group(1) ?? '');
              if (parsed != null &&
                  parsed >= _minSupportedCompileSdkFloor &&
                  parsed <= 45) {
                if (maxSdk == null || parsed > maxSdk) {
                  maxSdk = parsed;
                }
              }
            }
          }
        }
      }
      return maxSdk;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _patchAndroidGradle({
    required String projectRoot,
    required int minSdk,
    required bool enableMultiDex,
    required int? compileSdk,
  }) async {
    final ktsFile = File(
      p.normalize(p.join(projectRoot, 'android', 'app', 'build.gradle.kts')),
    );
    final groovyFile = File(
      p.normalize(p.join(projectRoot, 'android', 'app', 'build.gradle')),
    );

    if (await ktsFile.exists()) {
      return _patchKotlinGradle(
        file: ktsFile,
        minSdk: minSdk,
        enableMultiDex: enableMultiDex,
        compileSdk: compileSdk,
      );
    }
    if (await groovyFile.exists()) {
      return _patchGroovyGradle(
        file: groovyFile,
        minSdk: minSdk,
        enableMultiDex: enableMultiDex,
        compileSdk: compileSdk,
      );
    }
    return false;
  }

  static Future<bool> _patchKotlinGradle({
    required File file,
    required int minSdk,
    required bool enableMultiDex,
    required int? compileSdk,
  }) async {
    try {
      var content = await file.readAsString();
      var changed = false;

      if (compileSdk != null) {
        final compilePattern =
            RegExp(r'(\bcompileSdk\s*=\s*)(flutter\.compileSdkVersion|\d+)');
        final match = compilePattern.firstMatch(content);
        if (match != null) {
          final existingNum = int.tryParse(match.group(2) ?? '');
          if (existingNum == null || existingNum < compileSdk) {
            content = content.replaceFirst(
              compilePattern,
              '${match.group(1)}$compileSdk',
            );
            changed = true;
          }
        }
      }

      final minSdkPattern =
          RegExp(r'(\bminSdk\s*=\s*)(flutter\.minSdkVersion|\d+)');
      final minMatch = minSdkPattern.firstMatch(content);
      if (minMatch != null) {
        content =
            content.replaceFirst(minSdkPattern, '${minMatch.group(1)}$minSdk');
        changed = true;
      }

      final multiDexPattern = RegExp(r'\bmultiDexEnabled\s*=\s*(true|false)');
      if (multiDexPattern.hasMatch(content)) {
        content = content.replaceFirst(
          multiDexPattern,
          'multiDexEnabled = $enableMultiDex',
        );
        changed = true;
      } else if (enableMultiDex) {
        final anchor = RegExp(r'([ \t]*minSdk\s*=\s*\d+[^\r\n]*)');
        final anchorMatch = anchor.firstMatch(content);
        if (anchorMatch != null) {
          final line = anchorMatch.group(1)!;
          final indent = RegExp(r'^[ \t]*').stringMatch(line) ?? '        ';
          content = content.replaceFirst(
            anchor,
            '$line\n${indent}multiDexEnabled = true',
          );
          changed = true;
        }
      }

      if (changed) {
        await file.writeAsString(content);
      }
      return changed;
    } on FileSystemException {
      return false;
    }
  }

  static Future<bool> _patchGroovyGradle({
    required File file,
    required int minSdk,
    required bool enableMultiDex,
    required int? compileSdk,
  }) async {
    try {
      var content = await file.readAsString();
      var changed = false;

      if (compileSdk != null) {
        final compilePattern = RegExp(
          r'(\bcompileSdk(?:Version)?\s*=?\s*)(flutter\.compileSdkVersion|\d+)',
        );
        final match = compilePattern.firstMatch(content);
        if (match != null) {
          final existingNum = int.tryParse(match.group(2) ?? '');
          if (existingNum == null || existingNum < compileSdk) {
            content = content.replaceFirst(
              compilePattern,
              '${match.group(1)}$compileSdk',
            );
            changed = true;
          }
        }
      }

      final minPattern = RegExp(
        r'(\bminSdk(?:Version)?\s*=?\s*)(flutter\.minSdkVersion|\d+)',
      );
      final minMatch = minPattern.firstMatch(content);
      if (minMatch != null) {
        content =
            content.replaceFirst(minPattern, '${minMatch.group(1)}$minSdk');
        changed = true;
      }

      final multiDexPattern = RegExp(r'\bmultiDexEnabled\s*=?\s*(true|false)');
      if (multiDexPattern.hasMatch(content)) {
        content = content.replaceFirst(
          multiDexPattern,
          'multiDexEnabled $enableMultiDex',
        );
        changed = true;
      } else if (enableMultiDex) {
        final anchor = RegExp(r'([ \t]*minSdk(?:Version)?\s*=?\s*\d+[^\r\n]*)');
        final anchorMatch = anchor.firstMatch(content);
        if (anchorMatch != null) {
          final line = anchorMatch.group(1)!;
          final indent = RegExp(r'^[ \t]*').stringMatch(line) ?? '        ';
          content = content.replaceFirst(
            anchor,
            '$line\n${indent}multiDexEnabled true',
          );
          changed = true;
        }
      }

      if (changed) {
        await file.writeAsString(content);
      }
      return changed;
    } on FileSystemException {
      return false;
    }
  }

  static Future<bool> _patchIosDeploymentTarget({
    required String projectRoot,
    required String iosTarget,
  }) async {
    final cleanTarget = iosTarget.trim();
    if (!RegExp(r'^\d{2}\.\d$').hasMatch(cleanTarget)) return false;

    var updatedAny = false;

    final podfile = File(p.normalize(p.join(projectRoot, 'ios', 'Podfile')));
    if (await podfile.exists()) {
      try {
        var content = await podfile.readAsString();
        final podPattern =
            RegExp(r"^\s*#?\s*platform\s+:ios,\s*'[^']+'", multiLine: true);
        if (podPattern.hasMatch(content)) {
          content =
              content.replaceFirst(podPattern, "platform :ios, '$cleanTarget'");
          await podfile.writeAsString(content);
          updatedAny = true;
        }
      } on FileSystemException {
        // Non-fatal
      }
    }

    final pbxproj = File(
      p.normalize(
        p.join(projectRoot, 'ios', 'Runner.xcodeproj', 'project.pbxproj'),
      ),
    );
    if (await pbxproj.exists()) {
      try {
        var content = await pbxproj.readAsString();
        final pbxPattern =
            RegExp(r'IPHONEOS_DEPLOYMENT_TARGET\s*=\s*\d+\.\d+;');
        if (pbxPattern.hasMatch(content)) {
          content = content.replaceAll(
            pbxPattern,
            'IPHONEOS_DEPLOYMENT_TARGET = $cleanTarget;',
          );
          await pbxproj.writeAsString(content);
          updatedAny = true;
        }
      } on FileSystemException {
        // Non-fatal
      }
    }

    return updatedAny;
  }
}
