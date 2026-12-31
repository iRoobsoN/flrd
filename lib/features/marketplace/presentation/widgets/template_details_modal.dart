import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../wizard/models/project_config.dart';
import '../../../wizard/presentation/controllers/wizard_controller.dart';
import '../../../wizard/presentation/wizard_screen.dart';
import '../../models/marketplace_template.dart';
import '../../providers/marketplace_provider.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';

class TemplateDetailsModal extends ConsumerWidget {
  final MarketplaceTemplate template;

  const TemplateDetailsModal({super.key, required this.template});

  static void show(BuildContext context, MarketplaceTemplate template) {
    showDialog(
      context: context,
      builder: (_) => TemplateDetailsModal(template: template),
    );
  }

  void _installTemplate(
    BuildContext context,
    WidgetRef ref,
    MarketplaceTemplate activeTemplate,
  ) {
    final suggestedName = activeTemplate.id.replaceAll('-', '_');
    // Start from a clean ProjectConfig so prior `minimalScaffold` or
    // `excludedPackages` flags NEVER leak silently into a Marketplace template.
    final preservedOutputPath = ref.read(wizardProvider).config.outputPath;
    ref.read(wizardProvider.notifier).resetWizard(
          initialConfig: ProjectConfig(
            projectName: suggestedName,
            orgId: 'com.app.${activeTemplate.id.replaceAll('-', '')}',
            outputPath: preservedOutputPath,
            preset: activeTemplate.preset,
            navigationStyle: activeTemplate.navigationStyle,
            seedColor: activeTemplate.accentColor,
            nichePack: activeTemplate.initialNichePack,
            minimalScaffold: false,
            seedMode: SeedMode.richDemo,
            useCustomSeedForBoutique: false,
          ),
        );

    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute(builder: (_) => const WizardScreen()),
    );

    AppToast.info(
      context,
      tr(
        'Blueprint "${activeTemplate.title}" carregado no assistente. Escolha a pasta real para gerar o projeto no disco!',
        'Blueprint "${activeTemplate.title}" loaded in the wizard. Choose the real folder to generate the project on disk!',
        'Blueprint "${activeTemplate.title}" cargado en el asistente. ¡Elige la carpeta real para generar el proyecto en disco!',
      ),
      duration: const Duration(seconds: 4),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    final liveTemplate = ref
        .watch(marketplaceProvider)
        .templates
        .where((item) => item.id == template.id)
        .firstOrNull;
    final t = liveTemplate != null
        ? liveTemplate.copyWith(
            isLocked: template.isLocked,
            priceUsd: template.priceUsd,
          )
        : template;
    final m = t.manifest;

    return AlertDialog(
      backgroundColor: AppColors.backgroundSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      contentPadding: const EdgeInsets.all(24),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header: Icon + Title + Price
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: t.accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: t.accentColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Icon(t.icon, color: t.accentColor, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(
                            'Criado por ${t.author} • Categoria: ${t.localizedCategory}',
                            'Created by ${t.author} • Category: ${t.localizedCategory}',
                            'Creado por ${t.author} • Categoría: ${t.localizedCategory}',
                          ),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: t.isFree
                          ? AppColors.success.withValues(alpha: 0.15)
                          : AppColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: t.isFree
                            ? AppColors.success.withValues(alpha: 0.4)
                            : AppColors.primary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      t.formattedPrice,
                      style: TextStyle(
                        color: t.isFree ? AppColors.success : Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Rating & Community Stats Bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (t.rating > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: Colors.amber,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            tr(
                              '${t.rating} (${t.reviewsCount} avaliações)',
                              '${t.rating} (${t.reviewsCount} reviews)',
                              '${t.rating} (${t.reviewsCount} reseñas)',
                            ),
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    if (t.downloadsCount > 0)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.download_rounded,
                            size: 16,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            tr(
                              '${t.downloadsCount} downloads',
                              '${t.downloadsCount} downloads',
                              '${t.downloadsCount} descargas',
                            ),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.layers_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          tr(
                            '${t.screensCount} telas inclusas',
                            '${t.screensCount} screens included',
                            '${t.screensCount} pantallas incluidas',
                          ),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Description
              Text(
                t.description,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),

              // FLRD Architecture & Consistency Blueprint (Answering user's question!)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: t.accentColor.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: t.accentColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr(
                            'Contrato de Consistência & Contexto do Template',
                            'Template Consistency & Context Contract',
                            'Contrato de Consistencia y Contexto de la Plantilla',
                          ),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildBlueprintRow(
                      tr(
                        '🎨 Design System:',
                        '🎨 Design System:',
                        '🎨 Sistema de Diseño:',
                      ),
                      m.designSystem,
                    ),
                    const SizedBox(height: 6),
                    _buildBlueprintRow(
                      tr(
                        '🏗️ Gerenciamento de Estado:',
                        '🏗️ State Management:',
                        '🏗️ Gestión de Estado:',
                      ),
                      m.stateManagement,
                    ),
                    const SizedBox(height: 6),
                    _buildBlueprintRow(
                      tr(
                        '🗺️ Padrão de Rotas:',
                        '🗺️ Routing Pattern:',
                        '🗺️ Patrón de Rutas:',
                      ),
                      m.routingPattern,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundSecondary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr(
                                'Garantia Anti-Quebra: Toda nova tela criada ou gerada via IA consumirá este manifesto (.flrd/manifest.json) para manter 100% da identidade do template.',
                                'Anti-Breakage Guarantee: Every new screen created or generated via AI will consume this manifest (.flrd/manifest.json) to keep 100% of the template identity.',
                                'Garantía Antirrotura: Cada nueva pantalla creada o generada con IA consumirá este manifiesto (.flrd/manifest.json) para mantener el 100% de la identidad de la plantilla.',
                              ),
                              style: const TextStyle(
                                color: AppColors.secondary,
                                fontSize: 11,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Included Screens
              Text(
                tr(
                  'Telas e Módulos Inclusos no Template:',
                  'Screens and Modules Included in the Template:',
                  'Pantallas y Módulos Incluidos en la Plantilla:',
                ),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: m.screenNames.map((screen) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 12,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          screen,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            color: AppColors.textPrimary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Features
              Text(
                tr(
                  'Principais Recursos do Pacote:',
                  'Key Package Features:',
                  'Principales Funciones del Paquete:',
                ),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ...t.features.map((feature) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.done_all_rounded,
                        size: 14,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          feature,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            tr('Fechar', 'Close', 'Cerrar'),
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ),
        if (t.isLocked) ...[
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: null,
            icon: const Icon(Icons.lock_rounded, size: 16),
            label: Text(
              tr('Em breve', 'Coming soon', 'Próximamente'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ] else if (t.isFree) ...[
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => _installTemplate(context, ref, t),
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(
              tr(
                'Usar este ponto de partida (Grátis)',
                'Use this starting point (Free)',
                'Usar este punto de partida (Gratis)',
              ),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ] else ...[
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              Navigator.of(context).pop();
              AppToast.info(
                context,
                tr(
                  'Este modelo ainda não está à venda.',
                  'This template is not for sale yet.',
                  'Esta plantilla aún no está a la venta.',
                ),
                duration: const Duration(seconds: 4),
              );
            },
            icon: const Icon(Icons.shopping_bag_rounded, size: 16),
            label: Text(
              tr('Em breve', 'Coming soon', 'Próximamente'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBlueprintRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
