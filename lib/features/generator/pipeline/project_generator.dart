import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:process_run/process_run.dart';
import '../../../core/localization/app_strings.dart';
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
      onLog(tr(
        '❌ Nome do projeto inválido: $nameError',
        '❌ Invalid project name: $nameError',
        '❌ Nombre del proyecto inválido: $nameError',
      ));
      return false;
    }

    final orgError = OrgIdValidator.validate(config.orgId);
    if (orgError != null) {
      onLog(tr(
        '❌ Organization ID inválido: $orgError',
        '❌ Invalid organization ID: $orgError',
        '❌ ID de organización inválido: $orgError',
      ));
      return false;
    }

    // Handling Browser / Web Sandbox Mode
    if (_kIsWeb) {
      onLog(tr(
        '🌐 [Modo Prévia Web]: Ambiente sandbox de navegador detectado.',
        '🌐 [Web Preview Mode]: Sandboxed browser environment detected.',
        '🌐 [Modo Vista Previa Web]: Entorno sandbox de navegador detectado.',
      ));
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(tr(
        '🔒 A segurança do navegador impede a execução direta do shell local (flutter create).',
        '🔒 Browser security prevents direct host shell execution (flutter create).',
        '🔒 La seguridad del navegador impide ejecutar comandos de shell locales (flutter create).',
      ));
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(tr(
        '⚡ Validando receita para: "${config.projectName}" (${config.orgId})',
        '⚡ Validating recipe for: "${config.projectName}" (${config.orgId})',
        '⚡ Validando configuración para: "${config.projectName}" (${config.orgId})',
      ));
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(tr(
        '📦 Stack do Preset: ${config.preset.name}',
        '📦 Preset Stack: ${config.preset.name}',
        '📦 Stack de Plantilla: ${config.preset.name}',
      ));
      onLog(tr(
        '🧭 Shell de Navegação: ${config.navigationStyle.localizedLabel}',
        '🧭 Navigation Shell: ${config.navigationStyle.localizedLabel}',
        '🧭 Navegación: ${config.navigationStyle.localizedLabel}',
      ));
      onLog(tr(
        '🛡️ Permissões: ${config.permissions.map((p) => p.localizedName).join(", ")}',
        '🛡️ Permissions: ${config.permissions.map((p) => p.localizedName).join(", ")}',
        '🛡️ Permisos: ${config.permissions.map((p) => p.localizedName).join(", ")}',
      ));
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(tr(
        '🎨 Tema Dinâmico: #${config.seedColor.toARGB32().toRadixString(16).padLeft(8, "0")} (WCAG AAA)',
        '🎨 Dynamic Theme: #${config.seedColor.toARGB32().toRadixString(16).padLeft(8, "0")} (WCAG AAA)',
        '🎨 Tema Dinámico: #${config.seedColor.toARGB32().toRadixString(16).padLeft(8, "0")} (WCAG AAA)',
      ));
      await Future.delayed(const Duration(milliseconds: 500));
      onLog(tr(
        '✅ Configuração validada com sucesso!',
        '✅ Configuration validated successfully!',
        '✅ ¡Configuración validada con éxito!',
      ));
      onLog('');
      onLog(tr(
        '💻 Para gerar este projeto direto no disco, execute no terminal:',
        '💻 To scaffold this project directly onto your disk, run in terminal:',
        '💻 Para crear este proyecto directamente en tu disco, ejecuta en la terminal:',
      ));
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
        onLog(tr(
          '📁 Pasta pai criada: ${parentDir.path}',
          '📁 Created parent directory: ${parentDir.path}',
          '📁 Carpeta principal creada: ${parentDir.path}',
        ));
      } on FileSystemException catch (e) {
        onLog(tr(
          '❌ Falha ao criar pasta pai "${parentDir.path}": ${e.message}',
          '❌ Failed to create parent directory "${parentDir.path}": ${e.message}',
          '❌ No se pudo crear la carpeta principal "${parentDir.path}": ${e.message}',
        ));
        if (e.osError != null) {
          onLog(tr(
            '   Erro do sistema: ${e.osError!.message} (código ${e.osError!.errorCode})',
            '   OS Error: ${e.osError!.message} (code ${e.osError!.errorCode})',
            '   Error del sistema: ${e.osError!.message} (código ${e.osError!.errorCode})',
          ));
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
          onLog(tr(
            '⚠️ A pasta de destino já existe e contém arquivos: $targetPath',
            '⚠️ Target directory already exists and contains files: $targetPath',
            '⚠️ La carpeta de destino ya existe y contiene archivos: $targetPath',
          ));
        }
      } on FileSystemException catch (e) {
        onLog(tr(
          '⚠️ Aviso ao inspecionar pasta: ${e.message}',
          '⚠️ Directory inspection notice: ${e.message}',
          '⚠️ Aviso al inspeccionar la carpeta: ${e.message}',
        ));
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
      final joinedPlatforms = platforms.join(', ');
      onLog(tr(
        '🚀 Etapa 1/5: Executando flutter create via SDK local${platforms.isNotEmpty ? " (plataformas: $joinedPlatforms)" : ""}...',
        '🚀 Step 1/5: Running flutter create via host SDK${platforms.isNotEmpty ? " (platforms: $joinedPlatforms)" : ""}...',
        '🚀 Paso 1/5: Ejecutando flutter create mediante el SDK local${platforms.isNotEmpty ? " (plataformas: $joinedPlatforms)" : ""}...',
      ));
      final createRes = await runExecutableArguments('flutter', createArgs);

      if (createRes.exitCode != 0) {
        final err = createRes.stderr.toString().trim();
        final detail = err.isNotEmpty ? err : '${createRes.stdout}';
        onLog(tr(
          '❌ Falha no flutter create: $detail',
          '❌ flutter create failed: $detail',
          '❌ Error en flutter create: $detail',
        ));
        return false;
      }
      onLog(tr(
        '✅ Projeto Flutter base gerado com sucesso.',
        '✅ Base Flutter project generated successfully.',
        '✅ Proyecto Flutter base generado con éxito.',
      ));

      // Step 2: Injecting Native Permissions
      if (config.permissions.isNotEmpty) {
        onLog(tr(
          '🛡️ Etapa 2/5: Injetando permissões nativas (AndroidManifest & Info.plist)...',
          '🛡️ Step 2/5: Injecting native permissions (AndroidManifest & Info.plist)...',
          '🛡️ Paso 2/5: Inyectando permisos nativos (AndroidManifest e Info.plist)...',
        ));
        await AndroidManifestInjector.injectPermissions(
          projectRoot: targetPath,
          permissions: config.permissions,
        );
        await IosPlistInjector.injectPermissions(
          projectRoot: targetPath,
          permissions: config.permissions,
        );
        onLog(tr(
          '✅ Permissões nativas injetadas com segurança.',
          '✅ Native permissions safely injected.',
          '✅ Permisos nativos inyectados de forma segura.',
        ));
      }

      // Step 3: Resolving Dynamic Dependencies & Pubspec
      final packagesToAdd = config.resolvedPackagesForGenerator;
      if (packagesToAdd.isEmpty) {
        onLog(tr(
          '📦 Etapa 3/5: Nenhuma dependência externa selecionada (esqueleto mínimo limpo).',
          '📦 Step 3/5: No external dependencies selected (clean minimal skeleton).',
          '📦 Paso 3/5: Sin dependencias externas seleccionadas (esqueleto mínimo limpio).',
        ));
      } else {
        final joinedPkgs = packagesToAdd.join(', ');
        onLog(tr(
          '📦 Etapa 3/5: Instalando dependências selecionadas ($joinedPkgs)...',
          '📦 Step 3/5: Installing selected dependencies ($joinedPkgs)...',
          '📦 Paso 3/5: Instalando dependencias seleccionadas ($joinedPkgs)...',
        ));
        bool pubSuccess = false;
        try {
          final pubRes = await runExecutableArguments(
            'flutter',
            ['pub', 'add', ...packagesToAdd],
            workingDirectory: targetPath,
          );
          if (pubRes.exitCode == 0) {
            pubSuccess = true;
            onLog(tr(
              '✅ Dependências resolvidas e adicionadas.',
              '✅ Dependencies resolved and added.',
              '✅ Dependencias resueltas y agregadas.',
            ));
          } else {
            onLog(tr(
              '⚠️ flutter pub add retornou código ${pubRes.exitCode}. Usando PubspecInjector como fallback...',
              '⚠️ flutter pub add exited with code ${pubRes.exitCode}. Falling back to PubspecInjector...',
              '⚠️ flutter pub add finalizó con código ${pubRes.exitCode}. Usando PubspecInjector como respaldo...',
            ));
          }
        } catch (e) {
          onLog(tr(
            '⚠️ flutter pub add indisponível: $e. Usando PubspecInjector como fallback...',
            '⚠️ flutter pub add unavailable: $e. Falling back to PubspecInjector...',
            '⚠️ flutter pub add no disponible: $e. Usando PubspecInjector como respaldo...',
          ));
        }

        // Semantic YAML injection fallback
        if (!pubSuccess) {
          final depMap = {for (final p in packagesToAdd) p: 'any'};
          final injected = await PubspecInjector.injectDependencies(
            projectRoot: targetPath,
            dependencies: depMap,
          );
          if (injected) {
            onLog(tr(
              '✅ Dependências injetadas no pubspec.yaml via PubspecInjector semântico.',
              '✅ Dependencies injected into pubspec.yaml via semantic PubspecInjector.',
              '✅ Dependencias inyectadas en pubspec.yaml mediante PubspecInjector semántico.',
            ));
          } else {
            onLog(tr(
              '⚠️ O PubspecInjector semântico não conseguiu modificar o pubspec.yaml.',
              '⚠️ Semantic PubspecInjector could not modify pubspec.yaml.',
              '⚠️ PubspecInjector semántico no pudo modificar pubspec.yaml.',
            ));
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
        onLog(tr(
          '🔧 Android Gradle atualizado: minSdk=${nativeResult.appliedMinSdk}${nativeResult.appliedMultiDex ? ", multiDex=true" : ""}$compileInfo.',
          '🔧 Android Gradle updated: minSdk=${nativeResult.appliedMinSdk}${nativeResult.appliedMultiDex ? ", multiDex=true" : ""}$compileInfo.',
          '🔧 Android Gradle actualizado: minSdk=${nativeResult.appliedMinSdk}${nativeResult.appliedMultiDex ? ", multiDex=true" : ""}$compileInfo.',
        ));
      }
      if (nativeResult.iosUpdated) {
        onLog(tr(
          '🍎 Alvo de implantação iOS atualizado para ${config.iosTarget}.',
          '🍎 iOS deployment target updated to ${config.iosTarget}.',
          '🍎 Objetivo de despliegue iOS actualizado a ${config.iosTarget}.',
        ));
      }

      // Step 4: Synthesize Lib & Theme
      onLog(tr(
        '🎨 Etapa 4/5: Sintetizando código do projeto e tema...',
        '🎨 Step 4/5: Synthesizing project code & theme...',
        '🎨 Paso 4/5: Sintetizando código del proyecto y tema...',
      ));
      await synthesizeProjectCode(targetPath, config);
      onLog(_buildStep4CompletionLog(config));

      onLog(tr(
        '🎉 Etapa 5/5: Scaffolding do FLRD concluído! Abrindo projeto...',
        '🎉 Step 5/5: FLRD scaffolding complete! Opening project...',
        '🎉 Paso 5/5: ¡Creación con FLRD completada! Abriendo proyecto...',
      ));
      return true;
    } on FileSystemException catch (e) {
      onLog(tr(
        '❌ Erro de sistema de arquivos durante a geração: ${e.message}',
        '❌ File system error during scaffolding: ${e.message}',
        '❌ Error del sistema de archivos durante la generación: ${e.message}',
      ));
      if (e.path != null) {
        onLog(tr('   Caminho: ${e.path}', '   Path: ${e.path}',
            '   Ruta: ${e.path}'));
      }
      if (e.osError != null) {
        onLog(tr(
          '   Erro do sistema: ${e.osError!.message} (código ${e.osError!.errorCode})',
          '   OS Error: ${e.osError!.message} (code ${e.osError!.errorCode})',
          '   Error del sistema: ${e.osError!.message} (código ${e.osError!.errorCode})',
        ));
      }
      onLog(tr(
        '💡 Verifique permissões de escrita em disco e disponibilidade do caminho.',
        '💡 Verify disk write permissions and path availability.',
        '💡 Verifica los permisos de escritura en disco y la disponibilidad de la ruta.',
      ));
      return false;
    } on ProcessException catch (e) {
      if (e.message.contains('cannot find') ||
          e.message.contains('not found')) {
        onLog(tr(
          '⚠️ Executável Flutter não encontrado no PATH do sistema: ${e.executable}',
          '⚠️ Flutter executable not found in system PATH: ${e.executable}',
          '⚠️ No se encontró el ejecutable de Flutter en el PATH del sistema: ${e.executable}',
        ));
        onLog(tr(
          '💡 Baixe o Flutter SDK em: https://docs.flutter.dev/get-started/install',
          '💡 Download Flutter SDK at: https://docs.flutter.dev/get-started/install',
          '💡 Descarga el Flutter SDK en: https://docs.flutter.dev/get-started/install',
        ));
      } else {
        onLog(tr(
          '❌ Erro de processo (${e.executable}): ${e.message}',
          '❌ Process error (${e.executable}): ${e.message}',
          '❌ Error de proceso (${e.executable}): ${e.message}',
        ));
      }
      return false;
    } catch (e) {
      if (e.toString().contains('cannot find') ||
          e.toString().contains('not found')) {
        onLog(tr(
          '⚠️ Executável Flutter não encontrado no PATH do sistema.',
          '⚠️ Flutter executable not found in system PATH.',
          '⚠️ No se encontró el ejecutable de Flutter en el PATH del sistema.',
        ));
        onLog(tr(
          '💡 Baixe o Flutter SDK em: https://docs.flutter.dev/get-started/install',
          '💡 Download Flutter SDK at: https://docs.flutter.dev/get-started/install',
          '💡 Descarga el Flutter SDK en: https://docs.flutter.dev/get-started/install',
        ));
      } else {
        onLog(tr(
          '❌ Erro inesperado: $e',
          '❌ Unexpected error: $e',
          '❌ Error inesperado: $e',
        ));
      }
      return false;
    }
  }

  static String _buildStep4CompletionLog(ProjectConfig config) {
    if (config.shouldSynthesizeMinimalApp) {
      return tr(
        '✅ Esqueleto mínimo gerado com navegação (${config.navigationStyle.localizedLabel}) e tema configurado.',
        '✅ Minimal skeleton generated with navigation (${config.navigationStyle.localizedLabel}) and configured theme.',
        '✅ Esqueleto mínimo generado con navegación (${config.navigationStyle.localizedLabel}) y tema configurado.',
      );
    }
    switch (config.preset) {
      case PresetType.saas:
        return tr(
          '✅ Preset SaaS gerado (Riverpod + GoRouter + Auth Guards).',
          '✅ SaaS preset generated (Riverpod + GoRouter + Auth Guards).',
          '✅ Plantilla SaaS generada (Riverpod + GoRouter + Auth Guards).',
        );
      case PresetType.cleanLite:
        return tr(
          '✅ Preset Clean-Lite gerado (BLoC + Dio + GetIt).',
          '✅ Clean-Lite preset generated (BLoC + Dio + GetIt).',
          '✅ Plantilla Clean-Lite generada (BLoC + Dio + GetIt).',
        );
      case PresetType.offline:
        return tr(
          '✅ Preset Offline-First gerado (SQLite + Provider + SharedPreferences).',
          '✅ Offline-First preset generated (SQLite + Provider + SharedPreferences).',
          '✅ Plantilla Offline-First generada (SQLite + Provider + SharedPreferences).',
        );
      case PresetType.boutiqueService:
        return tr(
          '✅ Boutique Service OS gerado (${config.effectiveNichePack.localizedNicheLabel} • ${config.firebaseConfig.tenancyModel.shortLabel} • dados: ${config.seedMode.label} • nav: ${config.navigationStyle.localizedLabel}).',
          '✅ Boutique Service OS generated (${config.effectiveNichePack.localizedNicheLabel} • ${config.firebaseConfig.tenancyModel.shortLabel} • data: ${config.seedMode.label} • nav: ${config.navigationStyle.localizedLabel}).',
          '✅ Boutique Service OS generado (${config.effectiveNichePack.localizedNicheLabel} • ${config.firebaseConfig.tenancyModel.shortLabel} • datos: ${config.seedMode.label} • nav: ${config.navigationStyle.localizedLabel}).',
        );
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
