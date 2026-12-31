import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../ai/providers/ai_settings_provider.dart';
import '../../../ai/services/gemini_ai_service.dart';
import '../../models/project_config.dart';
import '../controllers/wizard_controller.dart';

/// Conditional configuration panel displayed in `PresetTab` when
/// `PresetType.boutiqueService` is selected.
///
/// Allows picking one of 6 curated `NichePack` presets, generating any custom
/// niche via `GeminiAiService.generateNichePack` (with offline fallback),
/// customizing business/owner/assistant names, and adjusting Firebase tenant settings.
class BoutiqueNicheConfigPanel extends ConsumerStatefulWidget {
  const BoutiqueNicheConfigPanel({super.key});

  @override
  ConsumerState<BoutiqueNicheConfigPanel> createState() =>
      _BoutiqueNicheConfigPanelState();
}

class _BoutiqueNicheConfigPanelState
    extends ConsumerState<BoutiqueNicheConfigPanel> {
  final TextEditingController _customNicheCtrl = TextEditingController();
  final TextEditingController _businessNameCtrl = TextEditingController();
  final TextEditingController _ownerNameCtrl = TextEditingController();
  final TextEditingController _assistantNameCtrl = TextEditingController();
  final TextEditingController _tenantIdCtrl = TextEditingController();
  final TextEditingController _firebaseProjectCtrl = TextEditingController();

  bool _isGeneratingNiche = false;
  String? _lastSyncedNicheId;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(wizardProvider).config;
    _syncControllersFromConfig(cfg, force: true);
  }

  @override
  void dispose() {
    _customNicheCtrl.dispose();
    _businessNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _assistantNameCtrl.dispose();
    _tenantIdCtrl.dispose();
    _firebaseProjectCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromConfig(ProjectConfig cfg, {bool force = false}) {
    final pack = cfg.effectiveNichePack;
    if (force || _lastSyncedNicheId != pack.nicheId) {
      _lastSyncedNicheId = pack.nicheId;
      _businessNameCtrl.text = pack.branding.defaultBusinessName;
      _ownerNameCtrl.text = pack.branding.defaultOwnerName;
      _assistantNameCtrl.text = pack.branding.defaultAssistantName;
    }
    if (force) {
      _tenantIdCtrl.text = cfg.firebaseConfig.tenantId;
      _firebaseProjectCtrl.text = cfg.firebaseConfig.projectId;
    }
  }

  void _selectBuiltInNiche(NichePack pack) {
    _lastSyncedNicheId = pack.nicheId;
    _businessNameCtrl.text = pack.branding.defaultBusinessName;
    _ownerNameCtrl.text = pack.branding.defaultOwnerName;
    _assistantNameCtrl.text = pack.branding.defaultAssistantName;

    ref.read(wizardProvider.notifier).updateConfig(
          (c) => c.copyWith(
            nichePack: pack,
            seedColor: pack.branding.palette.primaryColor,
            useCustomSeedForBoutique: false,
            navigationStyle: NavigationStyle.adaptiveRail,
          ),
        );
  }

  void _updateBrandingOverride() {
    ref.read(wizardProvider.notifier).updateConfig((c) {
      final pack = c.effectiveNichePack.withBrandingOverrides(
        businessName: _businessNameCtrl.text,
        ownerName: _ownerNameCtrl.text,
        assistantName: _assistantNameCtrl.text,
      );
      return c.copyWith(nichePack: pack);
    });
  }

  Future<void> _generateCustomNiche() async {
    final prompt = _customNicheCtrl.text.trim();
    if (prompt.isEmpty) {
      AppToast.info(
        context,
        tr(
          'Digite o nicho desejado (ex.: "Estúdio de Tatuagem em SP").',
          'Type the desired niche (e.g. "Tattoo Studio").',
          'Escribe el nicho deseado (ej.: "Estudio de Tatuajes").',
        ),
      );
      return;
    }

    setState(() => _isGeneratingNiche = true);
    final aiSettings = ref.read(aiSettingsProvider);
    final outcome = await GeminiAiService.generateNichePack(
      nicheDescription: prompt,
      businessName: null,
      ownerName: _ownerNameCtrl.text.trim().isEmpty
          ? null
          : _ownerNameCtrl.text.trim(),
      apiKey: aiSettings.apiKey,
      preferredModel: aiSettings.selectedModel,
    );

    if (!mounted) return;
    setState(() => _isGeneratingNiche = false);

    final pack = outcome.data;
    if (pack == null) {
      AppToast.error(
        context,
        outcome.errorMessage ??
            tr(
              'Não foi possível gerar o NichePack.',
              'Could not generate the NichePack.',
              'No se pudo generar el NichePack.',
            ),
      );
      return;
    }

    _selectBuiltInNiche(pack);
    AppToast.info(
      context,
      outcome.isSuccess
          ? tr(
              'Nicho "${pack.localizedNicheLabel}" gerado via Gemini (${outcome.modelUsed}) com ${pack.seedCatalog.length} serviços!',
              'Niche "${pack.localizedNicheLabel}" generated via Gemini (${outcome.modelUsed}) with ${pack.seedCatalog.length} services!',
              '¡Nicho "${pack.localizedNicheLabel}" generado vía Gemini (${outcome.modelUsed}) con ${pack.seedCatalog.length} servicios!',
            )
          : tr(
              'Nicho "${pack.localizedNicheLabel}" montado no modo determinístico offline (${pack.seedCatalog.length} serviços editáveis).',
              'Niche "${pack.localizedNicheLabel}" built in offline deterministic mode (${pack.seedCatalog.length} editable services).',
              'Nicho "${pack.localizedNicheLabel}" creado en modo determinista offline (${pack.seedCatalog.length} servicios editables).',
            ),
      duration: const Duration(seconds: 4),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final config = ref.watch(wizardProvider).config;
    final notifier = ref.read(wizardProvider.notifier);
    final activePack = config.effectiveNichePack;
    final fb = config.firebaseConfig;

    return Container(
      key: const ValueKey('boutique_niche_config_panel'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: activePack.branding.palette.primaryColor
                      .withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  activePack.branding.iconData,
                  color: activePack.branding.palette.primaryColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        'Manifesto de Nicho (NichePack Whitelabel)',
                        'Niche Manifest (Whitelabel NichePack)',
                        'Manifiesto de Nicho (NichePack Whitelabel)',
                      ),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      tr(
                        'Ativo: ${activePack.localizedNicheLabel} • ${activePack.seedCatalog.length} serviços • rota pública #${activePack.vocabulary.normalizedPublicRoute}',
                        'Active: ${activePack.localizedNicheLabel} • ${activePack.seedCatalog.length} services • public route #${activePack.vocabulary.normalizedPublicRoute}',
                        'Activo: ${activePack.localizedNicheLabel} • ${activePack.seedCatalog.length} servicios • ruta pública #${activePack.vocabulary.normalizedPublicRoute}',
                      ),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 6 curated niche chips
          Text(
            tr('Nichos prontos:', 'Ready-made niches:', 'Nichos listos:'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: NichePack.builtInPacks.map((pack) {
              final selected = activePack.nicheId == pack.nicheId;
              final swatch = pack.branding.palette.primaryColor;
              return InkWell(
                key: ValueKey('niche_chip_${pack.nicheId}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => _selectBuiltInNiche(pack),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.surfaceSelected
                        : AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? swatch : AppColors.borderSubtle,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Icon(
                        pack.branding.iconData,
                        size: 14,
                        color: selected
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        pack.localizedNicheLabel,
                        style: TextStyle(
                          color: selected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Custom niche generator (Gemini JSON or deterministic offline fallback)
          Text(
            tr(
              'Outro Nicho (Gerar NichePack JSON com IA / Offline):',
              'Another Niche (Generate NichePack JSON with AI / Offline):',
              'Otro Nicho (Generar NichePack JSON con IA / Offline):',
            ),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('custom_niche_prompt_input'),
                  controller: _customNicheCtrl,
                  onSubmitted: (_) => _generateCustomNiche(),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: tr(
                      'Ex.: Estúdio de Tatuagem em SP, Estética Automotiva...',
                      'E.g. Tattoo Studio, Auto Detailing...',
                      'Ej.: Estudio de Tatuajes, Estética Automotriz...',
                    ),
                    hintStyle: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide:
                          const BorderSide(color: AppColors.borderSubtle),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                key: const ValueKey('generate_custom_niche_button'),
                onPressed: _isGeneratingNiche ? null : _generateCustomNiche,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                icon: _isGeneratingNiche
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 15),
                label: Text(
                  _isGeneratingNiche
                      ? tr('Gerando...', 'Generating...', 'Generando...')
                      : tr('Gerar Nicho', 'Generate Niche', 'Generar Nicho'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.borderSubtle),
          const SizedBox(height: 14),

          // Quick branding overrides
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              _CompactField(
                label: tr(
                    'Nome do Negócio', 'Business Name', 'Nombre del Negocio'),
                controller: _businessNameCtrl,
                onChanged: (_) => _updateBrandingOverride(),
              ),
              _CompactField(
                label: tr('Profissional / Dono(a)', 'Professional / Owner',
                    'Profesional / Propietario(a)'),
                controller: _ownerNameCtrl,
                onChanged: (_) => _updateBrandingOverride(),
              ),
              _CompactField(
                label: tr('Nome da Assistente IA', 'AI Assistant Name',
                    'Nombre del Asistente IA'),
                controller: _assistantNameCtrl,
                onChanged: (_) => _updateBrandingOverride(),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 3-Tier Tenancy Model Selector (Local / Single-Tenant / Multi-Tenant SaaS)
          Text(
            tr(
              'Arquitetura de Tenancy (Single-Tenant vs Fábrica de SaaS Multi-Tenant):',
              'Tenancy Architecture (Single-Tenant vs Multi-Tenant SaaS Factory):',
              'Arquitectura de Tenancy (Single-Tenant vs Fábrica SaaS Multi-Tenant):',
            ),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TenancyModel.values.map((model) {
              final selected = fb.tenancyModel == model;
              return InkWell(
                key: ValueKey('tenancy_card_${model.id}'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => notifier.updateConfig(
                  (c) => c.copyWith(
                    firebaseConfig: c.firebaseConfig.withTenancyModel(model),
                  ),
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 245,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.surfaceSelected
                        : AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color:
                          selected ? AppColors.primary : AppColors.borderSubtle,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            switch (model) {
                              TenancyModel.localOffline =>
                                Icons.wifi_off_rounded,
                              TenancyModel.singleTenant => Icons.store_rounded,
                              TenancyModel.multiTenantSaas => Icons.hub_rounded,
                            },
                            size: 15,
                            color: selected
                                ? AppColors.secondary
                                : AppColors.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              model.label,
                              style: TextStyle(
                                color: selected
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        model.description,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),

          if (fb.enabled) ...[
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                _CompactField(
                  label: fb.isMultiTenantSaas
                      ? tr(
                          'Slug / Tenant padrão (opcional)',
                          'Default Slug / Tenant (optional)',
                          'Slug / Tenant predeterminado (opcional)',
                        )
                      : tr(
                          'Firestore tenantId (opcional)',
                          'Firestore tenantId (optional)',
                          'Firestore tenantId (opcional)',
                        ),
                  hint: config.projectName,
                  controller: _tenantIdCtrl,
                  onChanged: (v) => notifier.updateConfig(
                    (c) => c.copyWith(
                      firebaseConfig:
                          c.firebaseConfig.copyWith(tenantId: v.trim()),
                    ),
                  ),
                ),
                _CompactField(
                  label: tr(
                    'Firebase Project ID (opcional)',
                    'Firebase Project ID (optional)',
                    'Firebase Project ID (opcional)',
                  ),
                  hint: tr('ex.: meu-saas-prod', 'e.g. my-saas-prod',
                      'ej.: mi-saas-prod'),
                  controller: _firebaseProjectCtrl,
                  onChanged: (v) => notifier.updateConfig(
                    (c) => c.copyWith(
                      firebaseConfig:
                          c.firebaseConfig.copyWith(projectId: v.trim()),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],

          if (fb.isMultiTenantSaas) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      'MÓDULOS MULTI-TENANT SAAS INCLUÍDOS',
                      'INCLUDED MULTI-TENANT SAAS MODULES',
                      'MÓDULOS MULTI-TENANT SAAS INCLUIDOS',
                    ),
                    style: const TextStyle(
                      color: AppColors.secondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'Auth (Firebase Auth + fallback demo), Onboarding de empresa, Workspace Switcher, RBAC (owner/admin/staff), link público /#/s/{slug}/agendar com LGPD e espelhamento automático de public_slots.',
                      'Auth (Firebase Auth + demo fallback), company Onboarding, Workspace Switcher, RBAC (owner/admin/staff), public /#/s/{slug}/agendar link with LGPD and automatic public_slots mirroring.',
                      'Auth (Firebase Auth + respaldo demo), Onboarding de empresa, Selector de Workspace, RBAC (owner/admin/staff), enlace público /#/s/{slug}/agendar con privacidad y sincronización automática de public_slots.',
                    ),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _InlineToggle(
                        label: 'Cloud Functions (functions/ TS)',
                        value: fb.includeCloudFunctions,
                        onChanged: (v) => notifier.updateConfig(
                          (c) => c.copyWith(
                            firebaseConfig: c.firebaseConfig
                                .copyWith(includeCloudFunctions: v),
                          ),
                        ),
                      ),
                      _InlineToggle(
                        label: tr(
                          'Painel SuperAdmin (MRR & tenants)',
                          'SuperAdmin Panel (MRR & tenants)',
                          'Panel SuperAdmin (MRR y tenants)',
                        ),
                        value: fb.includeSuperAdmin,
                        onChanged: (v) => notifier.updateConfig(
                          (c) => c.copyWith(
                            firebaseConfig:
                                c.firebaseConfig.copyWith(includeSuperAdmin: v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (fb.includeCloudFunctions) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          tr('Gateway Billing:', 'Billing Gateway:',
                              'Pasarela de Pagos:'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        ...BillingGateway.values.map(
                          (gw) => ChoiceChip(
                            key: ValueKey('billing_gw_${gw.id}'),
                            label: Text(
                              gw.label,
                              style: const TextStyle(fontSize: 10.5),
                            ),
                            selected: fb.billingGateway == gw,
                            onSelected: (_) => notifier.updateConfig(
                              (c) => c.copyWith(
                                firebaseConfig: c.firebaseConfig
                                    .copyWith(billingGateway: gw),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // SeedMode selector (decoupled from minimalScaffold!)
          Text(
            tr(
              'Dados Iniciais (mantém 100% das telas e menus):',
              'Initial Data (keeps 100% of the screens and menus):',
              'Datos Iniciales (mantiene el 100% de las pantallas y menús):',
            ),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...SeedMode.values.map(
                (mode) => ChoiceChip(
                  key: ValueKey('seed_mode_${mode.id}'),
                  label: Text(mode.label, style: const TextStyle(fontSize: 11)),
                  selected: config.seedMode == mode,
                  onSelected: (_) => notifier.updateConfig(
                    (c) => c.copyWith(seedMode: mode),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _InlineToggle(
                label: tr(
                  'Voz Offline (R\$ 0)',
                  'Offline Voice (\$0)',
                  'Voz Sin Conexión (\$0)',
                ),
                value: config.includeOfflineVoicePack,
                onChanged: (v) => notifier.updateConfig(
                  (c) => c.copyWith(includeOfflineVoicePack: v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            config.seedMode.description,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _CompactField extends StatelessWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _CompactField({
    required this.label,
    this.hint,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            onChanged: onChanged,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: hint,
              hintStyle: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 9,
              ),
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.borderSubtle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineToggle extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _InlineToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
