import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:process_run/process_run.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/language_provider.dart';
import '../../../core/services/flutter_sdk_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/flutter_sdk_dialog.dart';
import '../../../core/window/custom_titlebar.dart';
import '../../projects/models/registered_project.dart';
import '../../projects/providers/projects_provider.dart';
import '../../projects/services/project_analyzer_service.dart';
import '../../projects/services/workspace_projects_service.dart';
import '../../studio/presentation/app_studio_screen.dart';
import '../../studio/providers/studio_provider.dart';
import 'controllers/wizard_controller.dart';
import '../models/project_name_validator.dart';
import 'widgets/wizard_sidebar.dart';
import 'widgets/bottom_action_bar.dart';
import 'tabs/project_info_tab.dart';
import 'tabs/preset_tab.dart';
import 'tabs/navigation_tab.dart';
import 'tabs/theme_tab.dart';
import 'tabs/permissions_tab.dart';
import 'tabs/native_config_tab.dart';
import '../../generator/pipeline/project_generator.dart';

class WizardScreen extends ConsumerWidget {
  const WizardScreen({super.key});

  Widget _buildTab(WizardStep step) {
    switch (step) {
      case WizardStep.project:
        return const ProjectInfoTab();
      case WizardStep.preset:
        return const PresetTab();
      case WizardStep.navigation:
        return const NavigationTab();
      case WizardStep.theme:
        return const ThemeTab();
      case WizardStep.permissions:
        return const PermissionsTab();
      case WizardStep.native:
        return const NativeConfigTab();
    }
  }

  void _showGenerationDialog(BuildContext context, WidgetRef ref) {
    final wizardState = ref.read(wizardProvider);
    final config = wizardState.config;

    if (!wizardState.canGenerateProject) {
      final firstPending = wizardState.firstIncompleteStep;
      final validationErr = wizardState.validateStep(firstPending);
      ref.read(wizardProvider.notifier).setStep(firstPending);
      AppToast.error(
        context,
        validationErr ??
            tr(
              'Conclua todas as etapas (pendente: ${firstPending.localizedTitle}) antes de criar o projeto.',
              'Complete all steps (pending: ${firstPending.localizedTitle}) before creating the project.',
              'Completa todos los pasos (pendiente: ${firstPending.localizedTitle}) antes de crear el proyecto.',
            ),
      );
      return;
    }

    final nameError = ProjectNameValidator.validate(config.projectName);
    if (nameError != null) {
      ref.read(wizardProvider.notifier).setStep(WizardStep.project);
      AppToast.error(
        context,
        tr(
          'Nome inválido: $nameError',
          'Invalid name: $nameError',
          'Nombre inválido: $nameError',
        ),
      );
      return;
    }

    final orgError = OrgIdValidator.validate(config.orgId);
    if (orgError != null) {
      ref.read(wizardProvider.notifier).setStep(WizardStep.project);
      AppToast.error(
        context,
        tr(
          'Organization ID inválido: $orgError',
          'Invalid Organization ID: $orgError',
          'ID de organización inválido: $orgError',
        ),
      );
      return;
    }

    final sdk = ref.read(flutterSdkProvider);

    if (!kIsWeb && !sdk.isInstalled) {
      FlutterSdkDialog.show(
        context,
        requiredForGeneration: true,
        onProceedDryRun: () {
          Navigator.of(context).pop();
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => _GenerationProgressDialog(),
          );
        },
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _GenerationProgressDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    final state = ref.watch(wizardProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Frameless Desktop Titlebar with Navigation
            CustomTitleBar(
              showBackButton: true,
              onBack: () => Navigator.of(context).maybePop(),
            ),

            // Main Workspace (Sidebar + Dynamic Tab Canvas)
            Expanded(
              child: Row(
                children: [
                  const WizardSidebar(),
                  Expanded(
                    child: Container(
                      color: AppColors.background,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0.02, 0),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey(state.currentStep),
                          child: _buildTab(state.currentStep),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      // Placed in Scaffold.bottomNavigationBar so floating SnackBars/AppToast
      // render cleanly above the bar and never obscure Continuar / Criar buttons.
      bottomNavigationBar: SafeArea(
        top: false,
        child: BottomActionBar(
          onGenerate: () => _showGenerationDialog(context, ref),
        ),
      ),
    );
  }
}

class _GenerationProgressDialog extends ConsumerStatefulWidget {
  @override
  ConsumerState<_GenerationProgressDialog> createState() =>
      _GenerationProgressDialogState();
}

class _GenerationProgressDialogState
    extends ConsumerState<_GenerationProgressDialog> {
  final List<String> _logs = [];
  bool _isComplete = false;
  bool _isSuccess = true;
  RegisteredProject? _generatedProject;

  @override
  void initState() {
    super.initState();
    _startGeneration();
  }

  Future<void> _startGeneration() async {
    final config = ref.read(wizardProvider).config;

    // If no path was selected, provide a friendly dry-run simulation
    if (config.outputPath.isEmpty) {
      final simSteps = [
        tr(
          '⚡ [MODO DRY-RUN] Validando configuração...',
          '⚡ [DRY-RUN MODE] Validating configuration...',
          '⚡ [MODO DRY-RUN] Validando configuración...',
        ),
        tr(
          '📦 Simulando flutter create para "${config.projectName}" (${config.orgId})...',
          '📦 Simulating flutter create for "${config.projectName}" (${config.orgId})...',
          '📦 Simulando flutter create para "${config.projectName}" (${config.orgId})...',
        ),
        tr(
          '🛡️ Permissões injetadas: ${config.permissions.map((p) => p.localizedName).join(", ")}',
          '🛡️ Injected permissions: ${config.permissions.map((p) => p.localizedName).join(", ")}',
          '🛡️ Permisos inyectados: ${config.permissions.map((p) => p.localizedName).join(", ")}',
        ),
        tr(
          '🎨 Cor principal configurada: #${config.seedColor.toARGB32().toRadixString(16).substring(2)} (Contraste AAA)',
          '🎨 Seed Color configured: #${config.seedColor.toARGB32().toRadixString(16).substring(2)} (AAA Contrast)',
          '🎨 Color principal configurado: #${config.seedColor.toARGB32().toRadixString(16).substring(2)} (Contraste AAA)',
        ),
        tr(
          '🧭 Layout de navegação: ${config.navigationStyle.localizedLabel}',
          '🧭 Navigation layout: ${config.navigationStyle.localizedLabel}',
          '🧭 Diseño de navegación: ${config.navigationStyle.localizedLabel}',
        ),
        tr(
          '🚀 Geração validada! Selecione uma pasta de destino para gravar os arquivos no disco.',
          '🚀 Generation validated! Select a target folder to write files to disk.',
          '🚀 ¡Generación validada! Selecciona una carpeta de destino para escribir los archivos en el disco.',
        ),
      ];

      for (final step in simSteps) {
        await Future.delayed(const Duration(milliseconds: 600));
        if (mounted) {
          setState(() => _logs.add(step));
        }
      }

      if (mounted) {
        setState(() {
          _isComplete = true;
          _isSuccess = true;
        });
      }
      return;
    }

    final generator = ProjectGenerator(
      config: config,
      onLog: (msg) {
        if (mounted) {
          setState(() => _logs.add(msg));
        }
      },
    );

    final result = await generator.execute();
    RegisteredProject? generatedProject;
    if (result && !kIsWeb && config.outputPath.trim().isNotEmpty) {
      final targetPath = p.normalize(
        p.join(config.outputPath.trim(), config.projectName),
      );
      if (WorkspaceProjectsService.isValidFlutterProjectDir(targetPath)) {
        try {
          final analyzed =
              await ProjectAnalyzerService.analyzeProject(targetPath);
          generatedProject = analyzed.project;
          if (mounted) {
            ref
                .read(projectsProvider.notifier)
                .registerProject(analyzed.project);
            ref.read(studioProvider.notifier).setNodes(analyzed.routeNodes);
          }
        } catch (_) {}
      }
    }
    if (mounted) {
      setState(() {
        _isComplete = true;
        _isSuccess = result;
        _generatedProject = generatedProject;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: AppColors.borderActive.withValues(alpha: 0.4)),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.2),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _isComplete
                        ? (_isSuccess
                            ? AppColors.success.withValues(alpha: 0.15)
                            : AppColors.danger.withValues(alpha: 0.15))
                        : AppColors.primary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isComplete
                        ? (_isSuccess
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded)
                        : Icons.bolt_rounded,
                    color: _isComplete
                        ? (_isSuccess ? AppColors.success : AppColors.danger)
                        : AppColors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isComplete
                            ? (_isSuccess
                                ? tr(
                                    'Projeto Gerado com Sucesso!',
                                    'Project Successfully Generated!',
                                    '¡Proyecto Generado con Éxito!',
                                  )
                                : tr(
                                    'A Geração Encontrou Erros',
                                    'Generation Encountered Errors',
                                    'La Generación Encontró Errores',
                                  ))
                            : tr(
                                'Gerando Projeto Flutter...',
                                'Generating Flutter Project...',
                                'Generando Proyecto Flutter...',
                              ),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isComplete
                            ? (_isSuccess
                                ? tr(
                                    'Todos os templates, permissões e configurações foram aplicados.',
                                    'All templates, permissions and configs have been applied.',
                                    'Se aplicaron todas las plantillas, permisos y configuraciones.',
                                  )
                                : tr(
                                    'Revise os logs de erro abaixo.',
                                    'Please review the error logs below.',
                                    'Revisa los registros de error a continuación.',
                                  ))
                            : tr(
                                'Aguarde enquanto o FLRD cria a estrutura do seu aplicativo.',
                                'Please wait while FLRD scaffolds your application.',
                                'Espera mientras FLRD crea la estructura de tu aplicación.',
                              ),
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Progress Logs Console
            Container(
              height: 180,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: _logs.isEmpty
                  ? Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: AppColors.primary),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            tr(
                              'Preparando pipeline de criação...',
                              'Preparing scaffolding pipeline...',
                              'Preparando pipeline de creación...',
                            ),
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: _logs.length,
                      itemBuilder: (ctx, idx) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.5),
                          child: Text(
                            _logs[idx],
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 24),

            // Dialog Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (_isComplete) ...[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary),
                    child: Text(tr('Fechar', 'Close', 'Cerrar')),
                  ),
                  if (_isSuccess && _generatedProject != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () {
                        final project = _generatedProject!;
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        navigator.push(
                          MaterialPageRoute(
                            builder: (_) => AppStudioScreen(project: project),
                          ),
                        );
                      },
                      icon: const Icon(Icons.alt_route_rounded, size: 16),
                      label: Text(tr('Abrir no Studio', 'Open in Studio',
                          'Abrir en Studio')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.secondary,
                        side: const BorderSide(color: AppColors.secondary),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      final config = ref.read(wizardProvider).config;
                      final targetPath = p.normalize(
                        p.join(
                          config.outputPath.isEmpty ? '.' : config.outputPath,
                          config.projectName,
                        ),
                      );
                      if (!kIsWeb) {
                        runExecutableArguments('code', [targetPath]);
                      } else {
                        AppToast.info(
                          context,
                          tr(
                            'Abrir projeto no terminal: code $targetPath',
                            'Open project in terminal: code $targetPath',
                            'Abrir proyecto en la terminal: code $targetPath',
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.code_rounded, size: 16),
                    label: Text(tr('Abrir no VS Code', 'Open in VS Code',
                        'Abrir en VS Code')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
