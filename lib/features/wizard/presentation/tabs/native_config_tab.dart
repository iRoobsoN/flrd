import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/project_config.dart';
import '../controllers/wizard_controller.dart';
import '../widgets/dependencies_review_panel.dart';

class NativeConfigTab extends ConsumerWidget {
  const NativeConfigTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wizardProvider);
    final notifier = ref.read(wizardProvider.notifier);
    final config = state.config;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Etapa 6 • Android, iOS & Revisão Final',
                'Step 6 • Android, iOS & Final Review'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Defina as versões mínimas de compatibilidade para Android e iOS e confira o resumo completo antes de criar o projeto.',
                'Set the minimum compatibility versions for Android and iOS and check the full summary before creating the project.'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 28),

          // Android Section
          _SectionContainer(
            title: tr('PROPRIEDADES DO ANDROID (GRADLE)',
                'ANDROID PROPERTIES (GRADLE)'),
            icon: Icons.android_rounded,
            iconColor: AppColors.success,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Versão Mínima do Android (minSdkVersion)',
                              'Minimum Android Version (minSdkVersion)'),
                          style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('SDK 24+ (Android 7.0) é recomendado para suporte moderno a câmera, biometria e segurança.',
                              'SDK 24+ (Android 7.0) is recommended for modern camera, biometrics and security support.'),
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<int>(
                    value: config.androidMinSdk,
                    dropdownColor: AppColors.surfaceCard,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 13),
                    items: [
                      const DropdownMenuItem(
                          value: 21,
                          child: Text('SDK 21 (Android 5.0 Lollipop)')),
                      DropdownMenuItem(
                          value: 24,
                          child: Text(tr('SDK 24 (Android 7.0 - Recomendado)',
                              'SDK 24 (Android 7.0 - Recommended)'))),
                      const DropdownMenuItem(
                          value: 26, child: Text('SDK 26 (Android 8.0 Oreo)')),
                      const DropdownMenuItem(
                          value: 33,
                          child: Text('SDK 33 (Android 13 Tiramisu)')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        notifier.updateConfig(
                            (c) => c.copyWith(androidMinSdk: val));
                      }
                    },
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Habilitar suporte MultiDex',
                              'Enable MultiDex support'),
                          style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('Evita erro de limite de métodos ao usar pacotes maiores como Supabase, Google Maps ou Firebase.',
                              'Avoids method limit errors when using larger packages such as Supabase, Google Maps or Firebase.'),
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: config.enableMultiDex,
                    onChanged: (val) => notifier
                        .updateConfig((c) => c.copyWith(enableMultiDex: val)),
                    activeThumbColor: AppColors.primary,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // iOS Section
          _SectionContainer(
            title:
                tr('ALVO DE COMPATIBILIDADE IOS', 'IOS COMPATIBILITY TARGET'),
            icon: Icons.apple_rounded,
            iconColor: AppColors.textPrimary,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Versão Mínima do iOS (Deployment Target)',
                              'Minimum iOS Version (Deployment Target)'),
                          style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('iOS 15.0+ atende mais de 98% dos iPhones ativos e garante compatibilidade com bibliotecas atuais.',
                              'iOS 15.0+ covers over 98% of active iPhones and ensures compatibility with current libraries.'),
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<String>(
                    value: config.iosTarget,
                    dropdownColor: AppColors.surfaceCard,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 13),
                    items: [
                      const DropdownMenuItem(
                          value: '14.0', child: Text('iOS 14.0')),
                      DropdownMenuItem(
                          value: '15.0',
                          child: Text(tr('iOS 15.0 (Recomendado)',
                              'iOS 15.0 (Recommended)'))),
                      const DropdownMenuItem(
                          value: '16.0', child: Text('iOS 16.0')),
                      const DropdownMenuItem(
                          value: '17.0', child: Text('iOS 17.0')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        notifier
                            .updateConfig((c) => c.copyWith(iosTarget: val));
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Target Platforms (--platforms=...)
          _SectionContainer(
            title: tr('PLATAFORMAS ALVO (FLUTTER CREATE --PLATFORMS)',
                'TARGET PLATFORMS (FLUTTER CREATE --PLATFORMS)'),
            icon: Icons.devices_rounded,
            iconColor: AppColors.primary,
            children: [
              Text(
                tr('Gera apenas as pastas nativas que você selecionou (evita bloat de linux/macos/windows desnecessários).',
                    'Generates only the native folders you selected (avoids unnecessary linux/macos/windows bloat).'),
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 11.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  ('android', 'Android', Icons.android_rounded),
                  ('web', 'Web PWA', Icons.public_rounded),
                  ('ios', 'iOS', Icons.apple_rounded),
                  ('windows', 'Windows', Icons.desktop_windows_rounded),
                  ('macos', 'macOS', Icons.laptop_mac_rounded),
                  ('linux', 'Linux', Icons.terminal_rounded),
                ].map((entry) {
                  final isSelected = config.targetPlatforms.contains(entry.$1);
                  return FilterChip(
                    key: ValueKey('platform_chip_${entry.$1}'),
                    avatar: Icon(entry.$3, size: 15),
                    label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                    selected: isSelected,
                    onSelected: (checked) {
                      final next = Set<String>.from(config.targetPlatforms);
                      if (checked) {
                        next.add(entry.$1);
                      } else if (next.length > 1) {
                        next.remove(entry.$1);
                      }
                      notifier.updateConfig(
                          (c) => c.copyWith(targetPlatforms: next));
                    },
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Resumo final completo do app antes da geração (com alerta vermelho se minimalScaffold!)
          _WizardSummaryCard(
            config: config,
            onDisableMinimalScaffold: () => notifier.updateConfig(
              (c) => c.copyWith(
                minimalScaffold: false,
                excludedPackages: const {},
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Opções Avançadas opcionais: revisar/desmarcar/incluir dependências antes de criar
          const AdvancedDependenciesSection(),
        ],
      ),
    );
  }
}

class _WizardSummaryCard extends StatelessWidget {
  final ProjectConfig config;
  final VoidCallback onDisableMinimalScaffold;

  const _WizardSummaryCard({
    required this.config,
    required this.onDisableMinimalScaffold,
  });

  List<String> _buildDryRunItems() {
    if (config.shouldSynthesizeMinimalApp) {
      return [
        tr('2 arquivos Dart: lib/main.dart (shell ${config.navigationStyle.localizedLabel} c/ 3 abas) + lib/core/theme/app_theme.dart',
            '2 Dart files: lib/main.dart (${config.navigationStyle.localizedLabel} shell w/ 3 tabs) + lib/core/theme/app_theme.dart'),
        if (config.permissions.isNotEmpty)
          'lib/core/services/permission_service.dart + AndroidManifest + Info.plist',
        tr('Gradle real: minSdk=${config.androidMinSdk}${config.enableMultiDex ? ", multiDex=true" : ""}, compileSdk auto',
            'Actual Gradle: minSdk=${config.androidMinSdk}${config.enableMultiDex ? ", multiDex=true" : ""}, compileSdk auto'),
      ];
    }
    if (config.preset == PresetType.boutiqueService) {
      final fb = config.firebaseConfig;
      final isMulti = fb.isMultiTenantSaas;
      return [
        isMulti
            ? tr(
                '11 telas (HomeShell + 6 domínio + Auth + Onboarding + Equipe + Paywall${fb.includeSuperAdmin ? " + SuperAdmin" : ""}) + 9 modais',
                '11 screens (HomeShell + 6 domain + Auth + Onboarding + Team + Paywall${fb.includeSuperAdmin ? " + SuperAdmin" : ""}) + 9 modals')
            : tr(
                '7 telas (HomeShell + 6 domínio incl. /#${config.effectiveNichePack.vocabulary.normalizedPublicRoute}) + 9 modais adaptativos',
                '7 screens (HomeShell + 6 domain incl. /#${config.effectiveNichePack.vocabulary.normalizedPublicRoute}) + 9 adaptive modals'),
        tr('Dados iniciais: ${config.seedMode.label} • Nav: ${config.navigationStyle.localizedLabel} • Tema: ${config.enableDarkTheme ? "Claro + Escuro" : "Claro"}',
            'Initial data: ${config.seedMode.label} • Nav: ${config.navigationStyle.localizedLabel} • Theme: ${config.enableDarkTheme ? "Light + Dark" : "Light"}'),
        tr('Android MainActivity.kt (MethodChannel voz) + Web index.html (6 bridges JS) + manifest.json',
            'Android MainActivity.kt (voice MethodChannel) + Web index.html (6 JS bridges) + manifest.json'),
        if (fb.enabled)
          'Firebase: firebase.json, firestore.indexes.json, firestore.rules (${fb.tenancyModel.shortLabel}), firebase_options.dart',
        if (isMulti && fb.includeCloudFunctions)
          tr('Backend: functions/ TypeScript (createTenant, aiGateway, FCM push, webhook ${fb.billingGateway.label}) + scripts/bootstrap_saas.ps1/.sh',
              'Backend: functions/ TypeScript (createTenant, aiGateway, FCM push, ${fb.billingGateway.label} webhook) + scripts/bootstrap_saas.ps1/.sh'),
        tr('Gradle real: minSdk=${config.androidMinSdk}${config.enableMultiDex ? ", multiDex=true" : ""}, compileSdk auto • iOS ${config.iosTarget}+',
            'Actual Gradle: minSdk=${config.androidMinSdk}${config.enableMultiDex ? ", multiDex=true" : ""}, compileSdk auto • iOS ${config.iosTarget}+'),
      ];
    }
    return [
      tr('Arquitetura completa do preset ${config.preset.name} + navegação ${config.navigationStyle.localizedLabel}',
          'Full architecture of the ${config.preset.name} preset + ${config.navigationStyle.localizedLabel} navigation'),
      tr('Gradle real: minSdk=${config.androidMinSdk}${config.enableMultiDex ? ", multiDex=true" : ""}, compileSdk auto • iOS ${config.iosTarget}+',
          'Actual Gradle: minSdk=${config.androidMinSdk}${config.enableMultiDex ? ", multiDex=true" : ""}, compileSdk auto • iOS ${config.iosTarget}+'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final fullPath = config.outputPath.trim().isEmpty
        ? tr('Pasta não selecionada', 'No folder selected')
        : p
            .join(config.outputPath.trim(), config.projectName)
            .replaceAll('\\', '/');
    final permList = config.permissions.isEmpty
        ? tr('Nenhuma selecionada', 'None selected')
        : config.permissions.map((perm) => perm.localizedName).join(', ');
    final depsCount = config.resolvedPackagesForGenerator.length;
    final platformsSorted = config.targetPlatforms.toList()..sort();
    final activeHex = config.preset == PresetType.boutiqueService
        ? config.effectiveBoutiquePalette.primary
        : NichePalette.colorToHex(config.seedColor);

    return _SectionContainer(
      title: tr('RESUMO FINAL DO APP (PRONTO PARA CRIAR)',
          'FINAL APP SUMMARY (READY TO CREATE)'),
      icon: Icons.fact_check_rounded,
      iconColor: AppColors.secondary,
      children: [
        if (config.shouldSynthesizeMinimalApp) ...[
          Container(
            key: const ValueKey('summary_minimal_scaffold_warning'),
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.danger.withValues(alpha: 0.7),
                width: 1.3,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.danger,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('MODO ESQUELETO MÍNIMO ATIVO — 0 telas do preset serão geradas!',
                            'MINIMAL SKELETON MODE ACTIVE — 0 preset screens will be generated!'),
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        config.minimalScaffold
                            ? tr(
                                'Você ativou "Esqueleto Mínimo". Será gerado apenas o menu (${config.navigationStyle.localizedLabel}) + tema + permissões. Se quiser o app completo sem dados fictícios, desative e escolha SeedMode "Produção Limpo".',
                                'You enabled "Minimal Skeleton". Only the menu (${config.navigationStyle.localizedLabel}) + theme + permissions will be generated. If you want the full app without fake data, disable it and choose the "Produção Limpo" SeedMode.')
                            : tr(
                                'Você excluiu pacotes obrigatórios do template. Restaure os padrões para gerar as telas completas.',
                                'You excluded required template packages. Restore the defaults to generate the full screens.'),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  key: const ValueKey('summary_restore_full_template_button'),
                  onPressed: onDisableMinimalScaffold,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  child: Text(
                    tr('Gerar App Completo', 'Generate Full App'),
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ],
        Wrap(
          spacing: 16,
          runSpacing: 10,
          children: [
            _SummaryRow(
                label: tr('Projeto', 'Project'),
                value: '${config.projectName} (${config.orgId})'),
            _SummaryRow(
                label: tr('Pasta no disco', 'Folder on disk'), value: fullPath),
            _SummaryRow(
              label: 'Preset',
              value: tr(
                  '${config.preset.name} — ${config.preset.localizedFriendlySubtitle}',
                  '${config.preset.name} — ${config.preset.localizedFriendlySubtitle}'),
            ),
            if (config.preset == PresetType.boutiqueService) ...[
              _SummaryRow(
                label:
                    tr('Nicho Whitelabel & Dados', 'Whitelabel Niche & Data'),
                value:
                    '${config.effectiveNichePack.nicheLabel} (${config.effectiveNichePack.branding.defaultBusinessName}) • ${config.seedMode.label}',
              ),
              _SummaryRow(
                label: tr('Tenancy & Rota Pública', 'Tenancy & Public Route'),
                value: config.firebaseConfig.isMultiTenantSaas
                    ? 'Multi-Tenant SaaS • /#/s/${config.firebaseConfig.resolvedTenantSlug(config.projectName)}${config.effectiveNichePack.vocabulary.normalizedPublicRoute}'
                    : (config.boutiqueUsesFirebase
                        ? 'Single-Tenant (${config.firebaseConfig.resolvedTenantId(config.projectName)}) • /#${config.effectiveNichePack.vocabulary.normalizedPublicRoute}'
                        : tr(
                            'Offline Local • /#${config.effectiveNichePack.vocabulary.normalizedPublicRoute}',
                            'Local Offline • /#${config.effectiveNichePack.vocabulary.normalizedPublicRoute}')),
              ),
            ],
            _SummaryRow(
                label: tr('Navegação', 'Navigation'),
                value: config.navigationStyle.localizedLabel),
            _SummaryRow(
              label: tr('Tema & Cor', 'Theme & Color'),
              value: tr(
                  '$activeHex • ${config.enableDarkTheme ? "Claro + Escuro" : "Somente Claro"}',
                  '$activeHex • ${config.enableDarkTheme ? "Light + Dark" : "Light Only"}'),
            ),
            _SummaryRow(
                label: tr('Plataformas', 'Platforms'),
                value: platformsSorted.join(', ')),
            _SummaryRow(
                label: tr('Permissões', 'Permissions'), value: permList),
            _SummaryRow(
              label: tr('Alvos Nativos (aplicados no Gradle/iOS)',
                  'Native Targets (applied to Gradle/iOS)'),
              value:
                  'Android minSdk ${config.androidMinSdk}${config.enableMultiDex ? " + MultiDex" : ""} (compileSdk auto) • iOS ${config.iosTarget}+',
            ),
            _SummaryRow(
              label: tr('Dependências', 'Dependencies'),
              value: tr(
                  '$depsCount pacote(s)${config.hasCustomDependencies ? " • revisado" : " (padrão do preset)"}',
                  '$depsCount package(s)${config.hasCustomDependencies ? " • reviewed" : " (preset default)"}'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Divider(height: 1, color: AppColors.borderSubtle),
        const SizedBox(height: 10),
        Text(
          tr('DRY-RUN — O QUE SERÁ ESCRITO NO DISCO:',
              'DRY-RUN — WHAT WILL BE WRITTEN TO DISK:'),
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 6),
        ..._buildDryRunItems().map(
          (line) => Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 13,
                  color: AppColors.success,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    line,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 420),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionContainer extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;

  const _SectionContainer({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}
