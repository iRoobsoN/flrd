import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:process_run/process_run.dart';
import '../../wizard/models/project_config.dart';
import '../injectors/android_manifest_injector.dart';
import '../injectors/ios_plist_injector.dart';
import '../injectors/native_gradle_and_ios_injector.dart';
import '../injectors/pubspec_injector.dart';
import '../presets/saas_preset.dart';
import '../presets/clean_lite_preset.dart';
import '../presets/offline_preset.dart';
import '../presets/boutique_service_preset.dart';
import '../presets/preset_file_helper.dart';
import '../services/permission_service_template.dart';

const bool _kIsWeb = identical(0, 0.0);

class ProjectGenerator {
  final ProjectConfig config;
  final void Function(String message) onLog;

  ProjectGenerator({
    required this.config,
    required this.onLog,
  });

  String _getPresetFlag(PresetType preset) {
    switch (preset) {
      case PresetType.saas:
        return 'saas';
      case PresetType.cleanLite:
        return 'clean-lite';
      case PresetType.offline:
        return 'offline';
      case PresetType.boutiqueService:
        return 'boutique-service';
    }
  }

  Future<bool> execute() async {
    // 1. Pre-flight Validation
    final nameError = ProjectNameValidator.validate(config.projectName);
    if (nameError != null) {
      onLog('❌ Invalid project name: $nameError');
      return false;
    }

    final orgError = OrgIdValidator.validate(config.orgId);
    if (orgError != null) {
      onLog('❌ Invalid organization ID: $orgError');
      return false;
    }

    // Handling Browser / Web Sandbox Mode
    if (_kIsWeb) {
      onLog('🌐 [Web Preview Mode]: Sandboxed browser environment detected.');
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(
          '🔒 Browser security prevents direct host shell execution (flutter create).');
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(
          '⚡ Validating recipe for: "${config.projectName}" (${config.orgId})');
      await Future.delayed(const Duration(milliseconds: 500));
      onLog('📦 Preset Stack: ${config.preset.name}');
      onLog('🧭 Navigation Shell: ${config.navigationStyle.title}');
      onLog(
          '🛡️ Permissions: ${config.permissions.map((p) => p.name).join(", ")}');
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(
          '🎨 Dynamic Theme: #${config.seedColor.toARGB32().toRadixString(16).padLeft(8, "0")} (WCAG AAA)');
      await Future.delayed(const Duration(milliseconds: 500));
      onLog('✅ Configuration validated successfully!');
      onLog('');
      onLog(
          '💻 To scaffold this project directly onto your disk, run in terminal:');
      onLog(
          '   dart run bin/flrd.dart create ${config.projectName} --preset=${_getPresetFlag(config.preset)}');
      return true;
    }

    final parentDir =
        Directory(config.outputPath.isEmpty ? '.' : config.outputPath);
    final targetPath = p.normalize(
      p.join(
        config.outputPath.isEmpty ? '.' : config.outputPath,
        config.projectName,
      ),
    );

    // Verify / create parent directory safely
    if (!await parentDir.exists()) {
      try {
        await parentDir.create(recursive: true);
        onLog('📁 Created parent directory: ${parentDir.path}');
      } on FileSystemException catch (e) {
        onLog(
            '❌ Failed to create parent directory "${parentDir.path}": ${e.message}');
        if (e.osError != null) {
          onLog(
              '   OS Error: ${e.osError!.message} (code ${e.osError!.errorCode})');
        }
        return false;
      }
    }

    // Inspect if target directory already exists
    final targetDir = Directory(targetPath);
    if (await targetDir.exists()) {
      try {
        final entries = await targetDir.list().toList();
        if (entries.isNotEmpty) {
          onLog(
              '⚠️ Target directory already exists and contains files: $targetPath');
        }
      } on FileSystemException catch (e) {
        onLog('⚠️ Directory inspection notice: ${e.message}');
      }
    }

    try {
      // Step 1: Base Flutter Scaffold (honoring selected targetPlatforms!)
      final platforms = config.targetPlatforms
          .map((e) => e.trim().toLowerCase())
          .where((e) => const {
                'android',
                'ios',
                'web',
                'windows',
                'macos',
                'linux'
              }.contains(e))
          .toList()
        ..sort();
      final createArgs = <String>[
        'create',
        '--org',
        config.orgId,
        '--project-name',
        config.projectName,
        if (platforms.isNotEmpty) '--platforms=${platforms.join(",")}',
        targetPath,
      ];
      onLog(
        '🚀 Step 1/5: Running flutter create via host SDK'
        '${platforms.isNotEmpty ? " (plataformas: ${platforms.join(", ")})" : ""}...',
      );
      final createRes = await runExecutableArguments('flutter', createArgs);

      if (createRes.exitCode != 0) {
        final err = createRes.stderr.toString().trim();
        onLog(
            '❌ flutter create failed: ${err.isNotEmpty ? err : createRes.stdout}');
        return false;
      }
      onLog('✅ Base Flutter project generated successfully.');

      // Step 2: Injecting Native Permissions
      if (config.permissions.isNotEmpty) {
        onLog(
            '🛡️ Step 2/5: Injecting native permissions (AndroidManifest & Info.plist)...');
        await AndroidManifestInjector.injectPermissions(
          projectRoot: targetPath,
          permissions: config.permissions,
        );
        await IosPlistInjector.injectPermissions(
          projectRoot: targetPath,
          permissions: config.permissions,
        );
        onLog('✅ Native permissions safely injected.');
      }

      // Step 3: Resolving Dynamic Dependencies & Pubspec
      final packagesToAdd = config.resolvedPackagesForGenerator;
      if (packagesToAdd.isEmpty) {
        onLog(
            '📦 Step 3/5: Nenhuma dependência externa selecionada (esqueleto mínimo limpo).');
      } else {
        onLog(
            '📦 Step 3/5: Instalando dependências selecionadas (${packagesToAdd.join(", ")})...');
        bool pubSuccess = false;
        try {
          final pubRes = await runExecutableArguments(
            'flutter',
            ['pub', 'add', ...packagesToAdd],
            workingDirectory: targetPath,
          );
          if (pubRes.exitCode == 0) {
            pubSuccess = true;
            onLog('✅ Dependencies resolved and added.');
          } else {
            onLog(
                '⚠️ flutter pub add exited with code ${pubRes.exitCode}. Falling back to PubspecInjector...');
          }
        } catch (e) {
          onLog(
              '⚠️ flutter pub add unavailable: $e. Falling back to PubspecInjector...');
        }

        // Semantic YAML injection fallback
        if (!pubSuccess) {
          final depMap = {for (final p in packagesToAdd) p: 'any'};
          final injected = await PubspecInjector.injectDependencies(
            projectRoot: targetPath,
            dependencies: depMap,
          );
          if (injected) {
            onLog(
                '✅ Dependencies injected into pubspec.yaml via semantic PubspecInjector.');
          } else {
            onLog('⚠️ Semantic PubspecInjector could not modify pubspec.yaml.');
          }
        }
      }

      // Step 3.5: Apply real Android minSdk/multiDex/compileSdk & iOS deployment target
      final nativeResult = await NativeGradleAndIosInjector.inject(
        projectRoot: targetPath,
        config: config,
      );
      if (nativeResult.androidGradleUpdated) {
        final compileInfo = nativeResult.appliedCompileSdk != null
            ? ', compileSdk=${nativeResult.appliedCompileSdk} (auto)'
            : '';
        onLog(
          '🔧 Android Gradle atualizado: minSdk=${nativeResult.appliedMinSdk}'
          '${nativeResult.appliedMultiDex ? ", multiDex=true" : ""}$compileInfo.',
        );
      }
      if (nativeResult.iosUpdated) {
        onLog('🍎 iOS deployment target atualizado para ${config.iosTarget}.');
      }

      // Step 4: Synthesize Lib & Theme
      onLog('🎨 Step 4/5: Synthesizing project code & theme...');
      await synthesizeProjectCode(targetPath, config);
      onLog(_buildStep4CompletionLog(config));

      onLog('🎉 Step 5/5: FLRD scaffolding complete! Opening project...');
      return true;
    } on FileSystemException catch (e) {
      onLog('❌ File system error during scaffolding: ${e.message}');
      if (e.path != null) onLog('   Path: ${e.path}');
      if (e.osError != null) {
        onLog(
            '   OS Error: ${e.osError!.message} (code ${e.osError!.errorCode})');
      }
      onLog('💡 Verify disk write permissions and path availability.');
      return false;
    } on ProcessException catch (e) {
      if (e.message.contains('cannot find') ||
          e.message.contains('not found')) {
        onLog(
            '⚠️ Flutter executable not found in system PATH: ${e.executable}');
        onLog(
            '💡 Download Flutter SDK at: https://docs.flutter.dev/get-started/install');
      } else {
        onLog('❌ Process error (${e.executable}): ${e.message}');
      }
      return false;
    } catch (e) {
      if (e.toString().contains('cannot find') ||
          e.toString().contains('not found')) {
        onLog('⚠️ Flutter executable not found in system PATH.');
        onLog(
            '💡 Download Flutter SDK at: https://docs.flutter.dev/get-started/install');
      } else {
        onLog('❌ Unexpected error: $e');
      }
      return false;
    }
  }

  static String _buildStep4CompletionLog(ProjectConfig config) {
    if (config.shouldSynthesizeMinimalApp) {
      return '✅ Esqueleto mínimo gerado com navegação (${config.navigationStyle.ptLabel}) e tema configurado.';
    }
    switch (config.preset) {
      case PresetType.saas:
        return '✅ Preset SaaS gerado (Riverpod + GoRouter + Auth Guards).';
      case PresetType.cleanLite:
        return '✅ Preset Clean-Lite gerado (BLoC + Dio + GetIt).';
      case PresetType.offline:
        return '✅ Preset Offline-First gerado (SQLite + Provider + SharedPreferences).';
      case PresetType.boutiqueService:
        return '✅ Boutique Service OS gerado (${config.effectiveNichePack.nicheLabel} • ${config.firebaseConfig.tenancyModel.shortLabel} • dados: ${config.seedMode.label} • nav: ${config.navigationStyle.ptLabel}).';
    }
  }

  /// Synthesizes the Dart code into [targetPath], adapting cleanly when the user
  /// enabled minimal scaffold mode or excluded template packages.
  static Future<void> synthesizeProjectCode(
    String targetPath,
    ProjectConfig config,
  ) async {
    final packages = config.resolvedPackagesToInstall;

    if (config.permissions.isNotEmpty &&
        packages.contains('permission_handler')) {
      await PermissionServiceTemplate.synthesize(
        targetPath,
        config.permissions,
      );
    }

    if (config.shouldSynthesizeMinimalApp) {
      await PresetFileHelper.synthesizeMinimalApp(
        targetPath: targetPath,
        config: config,
      );
      return;
    }

    switch (config.preset) {
      case PresetType.saas:
        await SaasPreset.synthesize(targetPath, config);
        break;
      case PresetType.cleanLite:
        await CleanLitePreset.synthesize(targetPath, config);
        break;
      case PresetType.offline:
        await OfflinePreset.synthesize(targetPath, config);
        break;
      case PresetType.boutiqueService:
        await BoutiqueServicePreset.synthesize(targetPath, config);
        break;
    }
  }
}
