import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../models/project_config.dart';
import '../controllers/wizard_controller.dart';

/// Regex validating standard Dart/Flutter package names (`snake_case`).
final RegExp _validExtraPackageRegex = RegExp(r'^[a-z][a-z0-9_]*$');

/// Optional collapsible panel placed at the end of Step 6 (`NativeConfigTab`)
/// allowing advanced Flutter developers to inspect, exclude, or add dependencies
/// before creating the project without slowing down beginners.
class AdvancedDependenciesSection extends ConsumerStatefulWidget {
  const AdvancedDependenciesSection({super.key});

  @override
  ConsumerState<AdvancedDependenciesSection> createState() =>
      _AdvancedDependenciesSectionState();
}

class _AdvancedDependenciesSectionState
    extends ConsumerState<AdvancedDependenciesSection> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final config = ref.watch(wizardProvider).config;
    final selectedCount = config.resolvedPackagesToInstall.length;
    final totalPlanned = config.plannedDependencies.length;
    final isCustomized = config.hasCustomDependencies;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCustomized
              ? AppColors.secondary.withValues(alpha: 0.5)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('toggle_advanced_options_button'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              tr(
                                'Opções Avançadas (Opcional) • Revisão de Dependências',
                                'Advanced Options (Optional) • Dependency Review',
                                'Opciones Avanzadas (Opcional) • Revisión de Dependencias',
                              ),
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isCustomized
                                    ? AppColors.secondary
                                        .withValues(alpha: 0.16)
                                    : AppColors.surface,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: isCustomized
                                      ? AppColors.secondary
                                          .withValues(alpha: 0.45)
                                      : AppColors.borderSubtle,
                                ),
                              ),
                              child: Text(
                                isCustomized
                                    ? tr(
                                        'Personalizado ($selectedCount/$totalPlanned)',
                                        'Customized ($selectedCount/$totalPlanned)',
                                        'Personalizado ($selectedCount/$totalPlanned)',
                                      )
                                    : tr(
                                        '$selectedCount pacotes incluídos',
                                        '$selectedCount packages included',
                                        '$selectedCount paquetes incluidos',
                                      ),
                                style: TextStyle(
                                  color: isCustomized
                                      ? AppColors.secondary
                                      : AppColors.textSecondary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tr(
                            'Para devs avançados: revise o que será importado no pubspec.yaml, desmarque pacotes indesejados ou inclua extras antes de gerar.',
                            'For advanced devs: review what will be imported into pubspec.yaml, uncheck unwanted packages or add extras before generating.',
                            'Para desarrolladores avanzados: revisa lo que se importará en pubspec.yaml, desmarca paquetes no deseados o agrega extras antes de generar.',
                          ),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const ValueKey(
                        'open_dependencies_review_dialog_button'),
                    onPressed: () => DependenciesReviewDialog.show(context),
                    icon: const Icon(Icons.fact_check_outlined, size: 14),
                    label: Text(
                      tr('Abrir Revisão', 'Open Review', 'Abrir Revisión'),
                      style: const TextStyle(fontSize: 11),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.secondary,
                      side: BorderSide(
                        color: AppColors.secondary.withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _isExpanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_isExpanded) ...[
            const Divider(height: 1, color: AppColors.borderSubtle),
            const Padding(
              padding: EdgeInsets.all(18),
              child: DependenciesReviewBody(),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dedicated modal screen for reviewing and customizing planned `pubspec.yaml`
/// dependencies right before triggering project generation.
class DependenciesReviewDialog extends ConsumerWidget {
  const DependenciesReviewDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const DependenciesReviewDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    final config = ref.watch(wizardProvider).config;
    final selectedCount = config.resolvedPackagesToInstall.length;

    return Dialog(
      backgroundColor: AppColors.backgroundSecondary,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.inventory_2_rounded,
                      size: 18,
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(
                            'Revisão de Dependências — ${config.projectName}',
                            'Dependency Review — ${config.projectName}',
                            'Revisión de Dependencias — ${config.projectName}',
                          ),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          tr(
                            'Preset ativo: ${config.preset.name} • $selectedCount pacote(s) serão adicionados ao pubspec.yaml',
                            'Active preset: ${config.preset.name} • $selectedCount package(s) will be added to pubspec.yaml',
                            'Plantilla activa: ${config.preset.name} • $selectedCount paquete(s) se agregarán a pubspec.yaml',
                          ),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Fechar', 'Close', 'Cerrar'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: AppColors.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: AppColors.borderSubtle),
              const SizedBox(height: 16),
              const Expanded(
                child: SingleChildScrollView(
                  child: DependenciesReviewBody(),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: AppColors.borderSubtle),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ElevatedButton.icon(
                    key: const ValueKey(
                        'close_dependencies_review_dialog_button'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: Text(tr('Concluir Revisão', 'Finish Review',
                        'Finalizar Revisión')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared dependency review editor used both inline in [AdvancedDependenciesSection]
/// and inside [DependenciesReviewDialog].
class DependenciesReviewBody extends ConsumerStatefulWidget {
  const DependenciesReviewBody({super.key});

  @override
  ConsumerState<DependenciesReviewBody> createState() =>
      _DependenciesReviewBodyState();
}

class _DependenciesReviewBodyState
    extends ConsumerState<DependenciesReviewBody> {
  final TextEditingController _extraPkgController = TextEditingController();

  @override
  void dispose() {
    _extraPkgController.dispose();
    super.dispose();
  }

  void _togglePackage(PlannedDependency dep, bool include) {
    ref.read(wizardProvider.notifier).updateConfig((config) {
      if (dep.isExtra && !include) {
        final nextExtras = config.extraPackages
            .where((p) => p.trim().toLowerCase() != dep.name)
            .toList();
        return config.copyWith(extraPackages: nextExtras);
      }
      final nextExcluded = Set<String>.from(config.excludedPackages);
      if (include) {
        nextExcluded.remove(dep.name);
      } else {
        nextExcluded.add(dep.name);
      }
      return config.copyWith(excludedPackages: nextExcluded);
    });
  }

  void _addExtraPackage() {
    final pkgName = _extraPkgController.text.trim().toLowerCase();
    if (!_validExtraPackageRegex.hasMatch(pkgName)) {
      AppToast.error(
        context,
        tr(
          'Nome de pacote inválido. Use snake_case (ex.: equatable, intl).',
          'Invalid package name. Use snake_case (e.g. equatable, intl).',
          'Nombre de paquete inválido. Usa snake_case (ej.: equatable, intl).',
        ),
      );
      return;
    }

    final notifier = ref.read(wizardProvider.notifier);
    final config = ref.read(wizardProvider).config;
    final alreadyInCatalog =
        config.plannedDependencies.any((d) => d.name == pkgName);

    if (alreadyInCatalog) {
      // Ensure it is enabled if it was previously excluded
      final nextExcluded = Set<String>.from(config.excludedPackages)
        ..remove(pkgName);
      notifier.updateConfig((c) => c.copyWith(excludedPackages: nextExcluded));
      _extraPkgController.clear();
      return;
    }

    notifier.updateConfig(
      (c) => c.copyWith(extraPackages: [...c.extraPackages, pkgName]),
    );
    _extraPkgController.clear();
  }

  void _restoreDefaults() {
    ref.read(wizardProvider.notifier).updateConfig(
          (c) => c.copyWith(
            excludedPackages: const {},
            extraPackages: const [],
            minimalScaffold: false,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final config = ref.watch(wizardProvider).config;
    final planned = config.plannedDependencies;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (config.preset == PresetType.boutiqueService) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'DADOS INICIAIS (MANTÉM 100% DAS TELAS DO PRESET)',
                    'INITIAL DATA (KEEPS 100% OF THE PRESET SCREENS)',
                    'DATOS INICIALES (MANTIENE EL 100% DE LAS PANTALLAS DE LA PLANTILLA)',
                  ),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: SeedMode.values.map((mode) {
                    return ChoiceChip(
                      key: ValueKey('deps_seed_mode_${mode.id}'),
                      label: Text(mode.label,
                          style: const TextStyle(fontSize: 11)),
                      selected: config.seedMode == mode,
                      onSelected: (_) => ref
                          .read(wizardProvider.notifier)
                          .updateConfig((c) => c.copyWith(seedMode: mode)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 4),
                Text(
                  config.seedMode.description,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // Explicit blank-shell switch (clearly distinguished from empty seed data!)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: config.minimalScaffold
                ? AppColors.danger.withValues(alpha: 0.08)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: config.minimalScaffold
                  ? AppColors.danger.withValues(alpha: 0.65)
                  : AppColors.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              Icon(
                config.minimalScaffold
                    ? Icons.warning_amber_rounded
                    : Icons.cleaning_services_rounded,
                size: 18,
                color: config.minimalScaffold
                    ? AppColors.danger
                    : AppColors.secondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        'Esqueleto Mínimo (NÃO gera telas do preset)',
                        'Minimal Skeleton (does NOT generate preset screens)',
                        'Esqueleto Mínimo (NO genera pantallas de la plantilla)',
                      ),
                      style: TextStyle(
                        color: config.minimalScaffold
                            ? AppColors.danger
                            : AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      tr(
                        'Descarta todas as telas de domínio, Firebase e modais do template. Mantém apenas o menu de navegação escolhido, tema, cores e PermissionService (e remove pacotes não usados). Para remover só dados fictícios, use "${SeedMode.catalogOnly.label}" acima!',
                        'Discards all domain screens, Firebase and template modals. Keeps only the chosen navigation menu, theme, colors and PermissionService (and removes unused packages). To remove only fake data, use "${SeedMode.catalogOnly.label}" above!',
                        'Descarta todas las pantallas de dominio, Firebase y modales de la plantilla. Mantiene solo el menú de navegación elegido, tema, colores y PermissionService (y elimina paquetes sin usar). Para quitar solo datos ficticios, usa "${SeedMode.catalogOnly.label}" arriba.',
                      ),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                key: const ValueKey('advanced_minimal_scaffold_switch'),
                value: config.minimalScaffold,
                activeThumbColor: AppColors.danger,
                onChanged: (val) => ref
                    .read(wizardProvider.notifier)
                    .updateConfig((c) => c.copyWith(minimalScaffold: val)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (config.hasMissingTemplatePackages) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(
                      'Você desmarcou pacotes usados pelos arquivos de exemplo do preset. Para evitar erros de compilação, o FLRD gerará automaticamente uma estrutura mínima limpa com os pacotes mantidos.',
                      'You unchecked packages used by the preset example files. To avoid compile errors, FLRD will automatically generate a clean minimal structure with the kept packages.',
                      'Desmarcaste paquetes usados por los archivos de ejemplo de la plantilla. Para evitar errores de compilación, FLRD generará automáticamente una estructura mínima limpia con los paquetes seleccionados.',
                    ),
                    style: const TextStyle(
                      color: AppColors.warning,
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        Row(
          children: [
            Expanded(
              child: Text(
                tr(
                  'DEPENDÊNCIAS QUE SERÃO IMPORTADAS NO PUBSPEC.YAML',
                  'DEPENDENCIES THAT WILL BE IMPORTED INTO PUBSPEC.YAML',
                  'DEPENDENCIAS QUE SE IMPORTARÁN EN PUBSPEC.YAML',
                ),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.7,
                ),
              ),
            ),
            if (config.hasCustomDependencies)
              TextButton.icon(
                key: const ValueKey('reset_advanced_deps_button'),
                onPressed: _restoreDefaults,
                icon: const Icon(Icons.restart_alt_rounded, size: 14),
                label: Text(
                  tr('Restaurar padrão', 'Restore default',
                      'Restaurar predeterminado'),
                  style: const TextStyle(fontSize: 11),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.secondary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),

        for (final dep in planned)
          _PlannedDependencyTile(
            dependency: dep,
            onChanged: (val) => _togglePackage(dep, val),
          ),

        const SizedBox(height: 10),
        // Extra package quick inclusion bar
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('advanced_extra_pkg_input'),
                controller: _extraPkgController,
                onSubmitted: (_) => _addExtraPackage(),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: tr(
                    'Incluir pacote extra já na criação (ex.: intl, equatable)',
                    'Include an extra package at creation (e.g. intl, equatable)',
                    'Incluir paquete extra al crear (ej.: intl, equatable)',
                  ),
                  hintStyle: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              key: const ValueKey('advanced_add_extra_pkg_button'),
              onPressed: _addExtraPackage,
              icon: const Icon(Icons.add_rounded, size: 15),
              label: Text(
                tr('Incluir', 'Add', 'Agregar'),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.background,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlannedDependencyTile extends StatelessWidget {
  final PlannedDependency dependency;
  final ValueChanged<bool> onChanged;

  const _PlannedDependencyTile({
    required this.dependency,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final included = dependency.isIncluded;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: included
              ? AppColors.borderSubtle
              : AppColors.textMuted.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Opacity(
              opacity: included ? 1.0 : 0.52,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        dependency.name,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          decoration:
                              included ? null : TextDecoration.lineThrough,
                        ),
                      ),
                      _PillBadge(
                        label: dependency.originLabel,
                        color: AppColors.primary,
                      ),
                      _PillBadge(
                        label: dependency.isExtra
                            ? tr('Extra', 'Extra', 'Extra')
                            : (dependency.requiredByFullTemplate
                                ? tr('Usado no template', 'Used in template',
                                    'Usado en plantilla')
                                : tr('Opcional', 'Optional', 'Opcional')),
                        color: dependency.requiredByFullTemplate
                            ? AppColors.warning
                            : AppColors.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    dependency.reason,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Switch.adaptive(
            key: ValueKey('review_dep_toggle_${dependency.name}'),
            value: included,
            activeThumbColor: AppColors.success,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _PillBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _PillBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
