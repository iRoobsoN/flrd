import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/app_version.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/language_provider.dart';
import '../../../core/localization/language_selector_widget.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/services/flutter_sdk_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/donate_dialog.dart';
import '../../../core/widgets/flutter_doctor_dialog.dart';
import '../../../core/widgets/flutter_sdk_dialog.dart';
import '../../../core/window/custom_titlebar.dart';
import '../../marketplace/presentation/marketplace_view.dart';
import '../../marketplace/providers/marketplace_provider.dart';
import '../../projects/presentation/widgets/import_project_dialog.dart';
import '../../projects/providers/projects_provider.dart';
import '../../wizard/presentation/controllers/wizard_controller.dart';
import '../../wizard/presentation/wizard_screen.dart';
import 'widgets/projects_grid_view.dart';

class HubScreen extends ConsumerStatefulWidget {
  final int initialSection;
  const HubScreen({super.key, this.initialSection = 0});

  @override
  ConsumerState<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends ConsumerState<HubScreen> {
  late int _activeSection;
  bool _dismissedSdkBanner = false;

  @override
  void initState() {
    super.initState();
    _activeSection = widget.initialSection;
  }

  @override
  void didUpdateWidget(covariant HubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      _activeSection = widget.initialSection;
    }
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appStringsProvider);
    final sdkStatus = ref.watch(flutterSdkProvider);
    final projectsCount = ref.watch(projectsProvider).projects.length;
    final templatesCount = ref.watch(marketplaceProvider).templates.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Custom Title Bar with compact language selector
            const CustomTitleBar(
              showBackButton: false,
              trailing: Padding(
                padding: EdgeInsets.only(right: 8),
                child: LanguageSelectorWidget(compact: true),
              ),
            ),

            // Scrollable Hub Canvas
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Missing Flutter SDK Pre-Flight Banner on Startup
                        if (!kIsWeb &&
                            !sdkStatus.isInstalled &&
                            !sdkStatus.isChecking &&
                            !_dismissedSdkBanner) ...[
                          _buildMissingSdkBanner(context, strings),
                          const SizedBox(height: 24),
                        ],

                        // Hero Header Section
                        _buildHeroHeader(context, ref, strings),
                        const SizedBox(height: 32),

                        // Primary action: create. Projects come right below;
                        // marketplace stays a discreet secondary tab.
                        _buildPrimaryAction(context, strings),
                        const SizedBox(height: 28),

                        // Section Switcher Tabs (Obsidian Glass)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildSectionTabButton(
                                index: 0,
                                title: strings.myProjectsTitle,
                                count: '$projectsCount',
                                icon: Icons.grid_view_rounded,
                              ),
                              const SizedBox(width: 4),
                              _buildSectionTabButton(
                                index: 1,
                                title: strings.marketplaceTitle,
                                badge: tr(
                                  'Oficiais • $templatesCount kits',
                                  'Official • $templatesCount kits',
                                  'Oficiales • $templatesCount kits',
                                ),
                                icon: Icons.storefront_rounded,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Active View: Recognized Projects or Marketplace View
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: _activeSection == 0
                              ? KeyedSubtree(
                                  key: const ValueKey<int>(0),
                                  child: _buildRecognizedProjectsSection(
                                    context,
                                    ref,
                                    strings,
                                  ),
                                )
                              : const KeyedSubtree(
                                  key: ValueKey<int>(1),
                                  child: MarketplaceView(),
                                ),
                        ),
                        const SizedBox(height: 28),
                        _buildCliBanner(context, strings),
                        const SizedBox(height: 36),

                        // Community Footer
                        _buildCommunityFooter(context, strings),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTabButton({
    required int index,
    required String title,
    IconData? icon,
    String? count,
    String? badge,
  }) {
    final isSelected = _activeSection == index;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _activeSection = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surfaceSelected : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? AppColors.primary.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: isSelected ? AppColors.primary : AppColors.textMuted,
              ),
              const SizedBox(width: 8),
            ],
            Text(
              title,
              style: TextStyle(
                color: isSelected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary.withValues(alpha: 0.2)
                      : AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count,
                  style: TextStyle(
                    color:
                        isSelected ? AppColors.secondary : AppColors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
            if (badge != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.3)),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: AppColors.success,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeroHeader(
    BuildContext context,
    WidgetRef ref,
    AppStrings strings,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 750;

        final leftContent = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Tag Pill
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 13,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    tr(
                      'FLRD STUDIO ${AppVersion.display} • ENGINE OPEN-SOURCE',
                      'FLRD STUDIO ${AppVersion.display} • OPEN-SOURCE ENGINE',
                      'FLRD STUDIO ${AppVersion.display} • MOTOR OPEN-SOURCE',
                    ),
                    style: const TextStyle(
                      color: AppColors.secondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Main Heading with Gradient
            ShaderMask(
              shaderCallback: (bounds) =>
                  AppColors.primaryGradient.createShader(bounds),
              child: Text(
                strings.hubTitle,
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Subtitle
            Text(
              strings.hubTagline,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 15,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),

            // 3 Anti-Obsolescence Pillar Chips
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _buildPillarChip(
                  Icons.layers_rounded,
                  strings.hubStatsPillar1,
                  AppColors.primary,
                ),
                _buildPillarChip(
                  Icons.security_rounded,
                  strings.hubStatsPillar2,
                  AppColors.secondary,
                ),
                _buildPillarChip(
                  Icons.diamond_rounded,
                  strings.hubStatsPillar3,
                  AppColors.success,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => FlutterDoctorDialog.show(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.secondary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('🩺', style: TextStyle(fontSize: 12)),
                        SizedBox(width: 6),
                        Text(
                          'FLRD Doctor',
                          style: TextStyle(
                            color: AppColors.secondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        );

        final rightContent = Column(
          crossAxisAlignment:
              isNarrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            const LanguageSelectorWidget(compact: false),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.surfaceCard,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () => FlutterDoctorDialog.show(context),
                  icon: const Text(
                    '🩺',
                    style: TextStyle(fontSize: 14),
                  ),
                  label: const Text(
                    'FLRD Doctor',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppColors.surfaceCard,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () =>
                      _openUrl(context, 'https://github.com/iRoobsoN/flrd'),
                  icon: const Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: Colors.amber,
                  ),
                  label: const Text(
                    'GitHub ⭐',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );

        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(isNarrow ? 20 : 28),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.surface,
                AppColors.surfaceCard.withValues(alpha: 0.8),
              ],
            ),
          ),
          child: isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    leftContent,
                    const SizedBox(height: 20),
                    rightContent,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: leftContent),
                    const SizedBox(width: 24),
                    rightContent,
                  ],
                ),
        );
      },
    );
  }

  Widget _buildPillarChip(IconData icon, String label, Color accentColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accentColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryAction(BuildContext context, AppStrings strings) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ElevatedButton.icon(
          onPressed: () {
            ref.read(wizardProvider.notifier).resetWizard();
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WizardScreen()),
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.rocket_launch_rounded, size: 18),
          label: Text(
            strings.newProjectTitle,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => ImportProjectDialog.show(context),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.border),
            backgroundColor: AppColors.surface,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.file_download_outlined, size: 16),
          label: Text(strings.importProject),
        ),
        Text(
          strings.newProjectDesc,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildCliBanner(BuildContext context, AppStrings strings) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.terminal_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.runCliHelp,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  strings.runCliDesc,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              Clipboard.setData(
                const ClipboardData(text: 'dart run bin/flrd.dart'),
              );
              AppToast.success(
                context,
                tr(
                  'Comando copiado: dart run bin/flrd.dart',
                  'Command copied: dart run bin/flrd.dart',
                  'Comando copiado: dart run bin/flrd.dart',
                ),
                duration: const Duration(seconds: 2),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                children: [
                  Text(
                    'dart run bin/flrd.dart',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(
                    Icons.copy_rounded,
                    size: 13,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecognizedProjectsSection(
    BuildContext context,
    WidgetRef ref,
    AppStrings strings,
  ) {
    final isScanning = ref.watch(projectsProvider).isScanning;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              strings.recentProjects,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                backgroundColor: AppColors.surface,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: isScanning
                  ? null
                  : () async {
                      await ref.read(projectsProvider.notifier).scanWorkspace();
                      if (context.mounted) {
                        final count =
                            ref.read(projectsProvider).projects.length;
                        AppToast.info(
                          context,
                          tr(
                            'Scan concluído: $count ${count == 1 ? "projeto Flutter real encontrado" : "projetos Flutter reais encontrados"} no computador.',
                            'Scan complete: $count ${count == 1 ? "real Flutter project found" : "real Flutter projects found"} on this computer.',
                            'Escaneo completado: $count ${count == 1 ? "proyecto Flutter real encontrado" : "proyectos Flutter reales encontrados"} en este equipo.',
                          ),
                          duration: const Duration(seconds: 2),
                        );
                      }
                    },
              icon: isScanning
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      size: 14,
                      color: AppColors.primary,
                    ),
              label: Text(
                isScanning
                    ? tr('Escaneando...', 'Scanning...', 'Escaneando...')
                    : strings.scanProjects,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary.withValues(alpha: 0.18),
                foregroundColor: AppColors.primary,
                side:
                    BorderSide(color: AppColors.primary.withValues(alpha: 0.5)),
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () => ImportProjectDialog.show(context),
              icon: const Icon(
                Icons.file_download_outlined,
                size: 15,
                color: AppColors.primary,
              ),
              label: Text(
                strings.importProject,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // GridView of Recognized Projects
        const ProjectsGridView(),
      ],
    );
  }

  Widget _buildCommunityFooter(BuildContext context, AppStrings strings) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 620;

        final authorRow = Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Text(
                  'RD',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Robson David (@iRoobsoN)',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    strings.sponsorBannerText,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        final actionButtons = Row(
          mainAxisSize: isNarrow ? MainAxisSize.max : MainAxisSize.min,
          children: [
            isNarrow
                ? Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        side: const BorderSide(color: AppColors.border),
                        backgroundColor: AppColors.surfaceCard,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () =>
                          _openUrl(context, 'https://github.com/iRoobsoN/flrd'),
                      icon: const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: Colors.amber,
                      ),
                      label: Text(
                        strings.starButton,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  )
                : OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      side: const BorderSide(color: AppColors.border),
                      backgroundColor: AppColors.surfaceCard,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () =>
                        _openUrl(context, 'https://github.com/iRoobsoN/flrd'),
                    icon: const Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: Colors.amber,
                    ),
                    label: Text(
                      strings.starButton,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                      ),
                    ),
                  ),
            const SizedBox(width: 8),
            isNarrow
                ? Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => DonateDialog.show(context),
                      icon: const Icon(
                        Icons.favorite_rounded,
                        size: 14,
                        color: Colors.pinkAccent,
                      ),
                      label: Text(
                        strings.donateButton,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                : ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () => DonateDialog.show(context),
                    icon: const Icon(
                      Icons.favorite_rounded,
                      size: 14,
                      color: Colors.pinkAccent,
                    ),
                    label: Text(
                      strings.donateButton,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
          ],
        );

        return Container(
          padding: EdgeInsets.symmetric(
            vertical: isNarrow ? 16 : 20,
            horizontal: isNarrow ? 16 : 24,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    authorRow,
                    const SizedBox(height: 14),
                    actionButtons,
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: authorRow),
                    const SizedBox(width: 12),
                    actionButtons,
                  ],
                ),
        );
      },
    );
  }

  Widget _buildMissingSdkBanner(BuildContext context, AppStrings strings) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 720;
          final content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.warning,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.missingSdkBannerTitle,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.missingSdkBannerDesc,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('Fechar', 'Dismiss', 'Cerrar'),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.textMuted,
                ),
                splashRadius: 18,
                onPressed: () {
                  setState(() {
                    _dismissedSdkBanner = true;
                  });
                },
              ),
            ],
          );

          final doctorButton = ElevatedButton.icon(
            onPressed: () => FlutterDoctorDialog.show(context),
            icon: const Text('🩺', style: TextStyle(fontSize: 14)),
            label: const Text('FLRD Doctor'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );

          final ctaButton = ElevatedButton.icon(
            onPressed: () => FlutterSdkDialog.show(context),
            icon: const Icon(Icons.build_circle_rounded, size: 16),
            label: Text(strings.missingSdkBannerCta),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                content,
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    doctorButton,
                    ctaButton,
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: content),
              const SizedBox(width: 12),
              doctorButton,
              const SizedBox(width: 8),
              ctaButton,
            ],
          );
        },
      ),
    );
  }
}
