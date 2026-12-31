import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../controllers/wizard_controller.dart';
import 'dependencies_review_panel.dart';

class BottomActionBar extends ConsumerWidget {
  final VoidCallback onGenerate;

  const BottomActionBar({
    super.key,
    required this.onGenerate,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    final state = ref.watch(wizardProvider);
    final notifier = ref.read(wizardProvider.notifier);
    final isFirstStep = state.currentStep.index == 0;
    final isLastStep = state.currentStep.index == WizardStep.values.length - 1;
    final canGenerate = state.canGenerateProject;

    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.backgroundSecondary,
        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          // Live Config Tag Preview (horizontally scrollable to avoid overflow on narrower screens)
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _Badge(
                    label: tr('Etapa', 'Step', 'Paso'),
                    value:
                        '${state.currentStep.index + 1}/${WizardStep.values.length}',
                    icon: canGenerate
                        ? Icons.verified_rounded
                        : Icons.route_rounded,
                  ),
                  const SizedBox(width: 8),
                  _Badge(
                    label: tr('Projeto', 'Project', 'Proyecto'),
                    value: state.config.projectName.isEmpty
                        ? tr('sem_nome', 'unnamed', 'sin_nombre')
                        : state.config.projectName,
                    icon: Icons.folder_zip_rounded,
                  ),
                  const SizedBox(width: 8),
                  _Badge(
                    label: tr('Preset', 'Preset', 'Plantilla'),
                    value: state.config.preset.name,
                    icon: state.config.preset.icon,
                  ),
                  const SizedBox(width: 8),
                  _Badge(
                    label: tr('Navegação', 'Navigation', 'Navegación'),
                    value: state.config.navigationStyle.localizedLabel,
                    icon: state.config.navigationStyle.icon,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Optional quick access to review/edit planned pubspec.yaml dependencies
          if (state.config.shouldSynthesizeMinimalApp) ...[
            Tooltip(
              message: tr(
                'ATENÇÃO: Esqueleto Mínimo ativo — as telas do preset NÃO serão geradas. Clique para revisar.',
                'WARNING: Minimal Skeleton active — the preset screens will NOT be generated. Click to review.',
                'ATENCIÓN: Esqueleto Mínimo activo — las pantallas de la plantilla NO se generarán. Haz clic para revisar.',
              ),
              child: InkWell(
                key: const ValueKey('bottom_bar_minimal_warning_badge'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => DependenciesReviewDialog.show(context),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 13,
                        color: AppColors.danger,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        tr('ESQUELETO MÍNIMO', 'MINIMAL SKELETON',
                            'ESQUELETO MÍNIMO'),
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Tooltip(
            message: tr(
              'Opções Avançadas (Opcional): revisar dependências antes de criar',
              'Advanced Options (Optional): review dependencies before creating',
              'Opciones Avanzadas (Opcional): revisar dependencias antes de crear',
            ),
            child: InkWell(
              key: const ValueKey('bottom_bar_deps_review_badge'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => DependenciesReviewDialog.show(context),
              child: _Badge(
                label: tr('Dependências', 'Dependencies', 'Dependencias'),
                value:
                    '${state.config.resolvedPackagesForGenerator.length}${state.config.hasCustomDependencies ? "*" : ""}',
                icon: Icons.tune_rounded,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Navigation Controls
          if (!isFirstStep) ...[
            TextButton.icon(
              key: const ValueKey('wizard_back_button'),
              onPressed: () => notifier.previousStep(),
              icon: const Icon(Icons.arrow_back_rounded, size: 15),
              label: Text(tr('Voltar', 'Back', 'Atrás')),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 6),
          ],

          if (!isLastStep) ...[
            ElevatedButton.icon(
              key: const ValueKey('wizard_next_button'),
              onPressed: () {
                final err = notifier.nextStep();
                if (err != null) {
                  AppToast.error(context, err);
                }
              },
              icon: const Icon(Icons.arrow_forward_rounded, size: 15),
              label: Text(tr('Continuar', 'Continue', 'Continuar')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.surfaceHover,
                foregroundColor: AppColors.textPrimary,
                elevation: 0,
                side: const BorderSide(color: AppColors.border),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],

          // Primary Launch / Generate Button (Fast-Track: unlocked as soon as Step 1 is valid)
          _GenerateHeroButton(
            enabled: canGenerate,
            onPressed: () {
              if (!canGenerate) {
                final err = state.validateStep(WizardStep.project) ??
                    tr(
                      'Defina nome, org e pasta de destino na Etapa 1 antes de criar.',
                      'Set the name, org and destination folder in Step 1 before creating.',
                      'Define el nombre, la org y la carpeta de destino en el Paso 1 antes de crear.',
                    );
                AppToast.info(context, err);
                return;
              }
              onGenerate();
            },
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _Badge({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.secondary),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _GenerateHeroButton extends StatefulWidget {
  final bool enabled;
  final VoidCallback onPressed;

  const _GenerateHeroButton({
    required this.enabled,
    required this.onPressed,
  });

  @override
  State<_GenerateHeroButton> createState() => _GenerateHeroButtonState();
}

class _GenerateHeroButtonState extends State<_GenerateHeroButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final label = widget.enabled
        ? tr('Criar Projeto Flutter', 'Create Flutter Project',
            'Crear Proyecto Flutter')
        : tr('Defina nome e pasta', 'Set name and folder',
            'Define nombre y carpeta');

    return Tooltip(
      message: widget.enabled
          ? tr(
              'Fast-Track pronto! Clique para gerar agora ou personalize as demais etapas.',
              'Fast-Track ready! Click to generate now or customize the other steps.',
              '¡Fast-Track listo! Haz clic para generar ahora o personaliza los demás pasos.',
            )
          : tr(
              'Preencha nome, org ID e pasta de destino na Etapa 1 para liberar.',
              'Fill in the name, org ID and destination folder in Step 1 to unlock.',
              'Completa el nombre, el ID de organización y la carpeta de destino en el Paso 1 para desbloquear.',
            ),
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          key: const ValueKey('wizard_generate_button'),
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: widget.enabled ? AppColors.primaryGradient : null,
              color: widget.enabled ? null : AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(8),
              border:
                  widget.enabled ? null : Border.all(color: AppColors.border),
              boxShadow: widget.enabled
                  ? [
                      BoxShadow(
                        color: _isHovered
                            ? AppColors.primaryGlow
                            : AppColors.primary.withValues(alpha: 0.2),
                        blurRadius: _isHovered ? 16 : 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : const [],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.enabled
                      ? Icons.rocket_launch_rounded
                      : Icons.lock_outline_rounded,
                  size: 16,
                  color: widget.enabled ? Colors.white : AppColors.textMuted,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: widget.enabled ? Colors.white : AppColors.textMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
