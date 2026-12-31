import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../core/widgets/donate_dialog.dart';
import '../controllers/wizard_controller.dart';

class WizardSidebar extends ConsumerWidget {
  const WizardSidebar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wizardProvider);
    final notifier = ref.read(wizardProvider.notifier);
    final strings = ref.watch(appStringsProvider);

    return Container(
      width: 250,
      decoration: const BoxDecoration(
        color: AppColors.backgroundSecondary,
        border: Border(right: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          // Sidebar Section Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    strings.configurationSteps,
                    style: TextStyle(
                      color: AppColors.textMuted.withValues(alpha: 0.8),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                Text(
                  '${state.completedCount}/${WizardStep.values.length}',
                  style: const TextStyle(
                    color: AppColors.secondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Steps List
          Expanded(
            child: ListView.builder(
              itemCount: WizardStep.values.length,
              itemBuilder: (context, index) {
                final step = WizardStep.values[index];
                final isSelected = state.currentStep == step;
                final isCompleted = state.isStepCompleted(step);
                final isUnlocked = state.isStepUnlocked(step);

                return _SidebarStepItem(
                  key: ValueKey('wizard_sidebar_step_${step.name}'),
                  stepNumber: '0${index + 1}',
                  title: step.localizedTitle,
                  subtitle: step.localizedSubtitle,
                  isSelected: isSelected,
                  isCompleted: isCompleted,
                  isLocked: !isUnlocked,
                  onTap: () {
                    final moved = notifier.setStep(step);
                    if (!moved) {
                      AppToast.info(
                        context,
                        tr(
                          'Conclua a etapa atual (${state.currentStep.localizedTitle}) clicando em Continuar antes de avançar.',
                          'Complete the current step (${state.currentStep.localizedTitle}) by clicking Continue before moving on.',
                          'Completa el paso actual (${state.currentStep.localizedTitle}) haciendo clic en Continuar antes de avanzar.',
                        ),
                      );
                    }
                  },
                );
              },
            ),
          ),

          // Author / Branding & Sponsor Card
          const _AuthorSponsorCard(),
        ],
      ),
    );
  }
}

class _AuthorSponsorCard extends ConsumerWidget {
  const _AuthorSponsorCard();

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(appStringsProvider);

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceCard,
            AppColors.surfaceHover.withValues(alpha: 0.4),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Author Header
          Row(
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
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => _openUrl(context, 'https://github.com/iRoobsoN'),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Robson David',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '@iRoobsoN',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Community / Support Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 12,
                  color: AppColors.secondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    strings.sponsorBannerText,
                    style: const TextStyle(
                      color: AppColors.secondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Action Buttons: Star + Donate
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 4,
                    ),
                    side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    backgroundColor: AppColors.surface,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () =>
                      _openUrl(context, 'https://github.com/iRoobsoN/flrd'),
                  icon: const Icon(
                    Icons.star_rounded,
                    size: 13,
                    color: Colors.amber,
                  ),
                  label: Text(
                    strings.starButton,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 4,
                    ),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => DonateDialog.show(context),
                  icon: const Icon(
                    Icons.favorite_rounded,
                    size: 12,
                    color: Colors.pinkAccent,
                  ),
                  label: Text(
                    strings.donateButton,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SidebarStepItem extends StatefulWidget {
  final String stepNumber;
  final String title;
  final String subtitle;
  final bool isSelected;
  final bool isCompleted;
  final bool isLocked;
  final VoidCallback onTap;

  const _SidebarStepItem({
    super.key,
    required this.stepNumber,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.isCompleted,
    required this.isLocked,
    required this.onTap,
  });

  @override
  State<_SidebarStepItem> createState() => _SidebarStepItemState();
}

class _SidebarStepItemState extends State<_SidebarStepItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final textOpacity = widget.isLocked ? 0.52 : 1.0;

    return MouseRegion(
      cursor: widget.isLocked
          ? SystemMouseCursors.forbidden
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Opacity(
          opacity: textOpacity,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? AppColors.surfaceSelected
                  : (!widget.isLocked && _isHovered
                      ? AppColors.surfaceHover
                      : Colors.transparent),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: widget.isSelected
                    ? AppColors.primary.withValues(alpha: 0.5)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                // Step Indicator Pill
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: widget.isSelected
                        ? AppColors.primary
                        : (widget.isCompleted
                            ? AppColors.success.withValues(alpha: 0.15)
                            : AppColors.surfaceCard),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: widget.isSelected
                          ? AppColors.primary
                          : (widget.isCompleted
                              ? AppColors.success.withValues(alpha: 0.5)
                              : AppColors.borderSubtle),
                    ),
                  ),
                  child: Center(
                    child: widget.isCompleted && !widget.isSelected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: AppColors.success,
                          )
                        : widget.isLocked
                            ? const Icon(
                                Icons.lock_outline_rounded,
                                size: 12,
                                color: AppColors.textMuted,
                              )
                            : Text(
                                widget.stepNumber,
                                style: TextStyle(
                                  color: widget.isSelected
                                      ? Colors.white
                                      : AppColors.textMuted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                  ),
                ),
                const SizedBox(width: 12),
                // Titles
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          color: widget.isSelected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: widget.isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                    ],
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
