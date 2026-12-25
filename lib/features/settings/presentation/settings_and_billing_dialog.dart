import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/monetization_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../ai/providers/ai_settings_provider.dart';
import '../../auth/presentation/user_account_dialog.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/localization/app_strings.dart';

/// Modal dialog providing centralized settings for Gemini AI API keys,
/// FLRD settings: AI configuration, honest plan status, and support options.
class SettingsAndBillingDialog extends ConsumerStatefulWidget {
  final int initialTabIndex;

  const SettingsAndBillingDialog({
    super.key,
    this.initialTabIndex = 0,
  });

  /// Displays the settings and billing dialog modal.
  static Future<void> show(BuildContext context, {int initialTabIndex = 0}) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) =>
          SettingsAndBillingDialog(initialTabIndex: initialTabIndex),
    );
  }

  @override
  ConsumerState<SettingsAndBillingDialog> createState() =>
      _SettingsAndBillingDialogState();
}

class _SettingsAndBillingDialogState
    extends ConsumerState<SettingsAndBillingDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _apiKeyController;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );

    final aiSettings = ref.read(aiSettingsProvider);
    final currentApiKey = aiSettings.apiKey ?? '';
    _apiKeyController = TextEditingController(text: currentApiKey);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        AppToast.error(
            context,
            tr('Não foi possível abrir o link: $url',
                'Could not open the link: $url'));
      }
    } catch (e) {
      if (!mounted) return;
      AppToast.error(
          context, tr('Erro ao abrir link: $e', 'Error opening link: $e'));
    }
  }

  void _copyPixKey(BuildContext context) {
    Clipboard.setData(const ClipboardData(text: MonetizationConfig.pixKey));
    AppToast.success(
      context,
      tr('Chave Pix copiada com sucesso: ${MonetizationConfig.pixKey}',
          'Pix key copied successfully: ${MonetizationConfig.pixKey}'),
      duration: const Duration(seconds: 3),
    );
  }

  void _saveApiKey() {
    final key = _apiKeyController.text.trim();
    ref.read(aiSettingsProvider.notifier).setApiKey(key.isEmpty ? null : key);
    AppToast.success(
      context,
      key.isEmpty
          ? tr('Chave de API removida. Usando o gerador sintético padrão.',
              'API key removed. Using standard synthetic generator.')
          : tr('Chave de API do Gemini salva com sucesso!',
              'Gemini API Key saved successfully!'),
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aiSettings = ref.watch(aiSettingsProvider);

    return Dialog(
      backgroundColor: AppColors.backgroundSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 680,
          maxHeight: 640,
          minWidth: 540,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Dialog Header
            _buildHeader(context),
            const Divider(height: 1, color: AppColors.borderSubtle),

            // Tab Bar
            _buildTabBar(),
            const Divider(height: 1, color: AppColors.borderSubtle),

            // Tab Content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildAiTab(context, aiSettings),
                  _buildPlanAndBillingTab(context, aiSettings),
                  _buildSupportTab(context),
                ],
              ),
            ),

            const Divider(height: 1, color: AppColors.borderSubtle),

            // Dialog Footer Actions
            _buildFooter(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.settings_suggest_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Configurações & Assinatura', 'Settings & Billing'),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tr('Gerencie chaves de IA, assinaturas FLRD e apoios ao projeto',
                      'Manage AI keys, FLRD subscriptions, and project sponsorships'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Fechar', 'Close'),
            icon: const Icon(Icons.close_rounded,
                size: 18, color: AppColors.textMuted),
            splashRadius: 18,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: AppColors.surface,
      child: TabBar(
        controller: _tabController,
        labelColor: AppColors.secondary,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.secondary,
        indicatorWeight: 2,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle:
            const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
        tabs: [
          Tab(
            icon: const Icon(Icons.psychology_rounded, size: 16),
            text: tr(
                'Inteligência Artificial (IA)', 'Artificial Intelligence (AI)'),
          ),
          Tab(
            icon: const Icon(Icons.workspace_premium_rounded, size: 16),
            text: tr('Plano & Assinatura', 'Plan & Billing'),
          ),
          Tab(
            icon: const Icon(Icons.favorite_rounded, size: 16),
            text: tr('Apoiar o Projeto', 'Support Project'),
          ),
        ],
      ),
    );
  }

  Widget _buildAiTab(BuildContext context, AiSettingsState aiSettings) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Informational Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.secondary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Use Sua Própria Chave (BYOK) — Google Gemini',
                            'Bring Your Own Key (BYOK) — Google Gemini'),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('Informe sua chave pessoal de API do Google Gemini para sintetizar telas Flutter complexas direto na sua máquina, com latência zero.',
                            'Enter your personal Google Gemini API key to synthesize complex Flutter screens directly on your machine with zero latency.'),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Key Status Pill
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: aiSettings.hasApiKey
                                  ? AppColors.success.withValues(alpha: 0.15)
                                  : AppColors.warning.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: aiSettings.hasApiKey
                                    ? AppColors.success.withValues(alpha: 0.4)
                                    : AppColors.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  aiSettings.hasApiKey
                                      ? Icons.check_circle_rounded
                                      : Icons.info_outline_rounded,
                                  size: 13,
                                  color: aiSettings.hasApiKey
                                      ? AppColors.success
                                      : AppColors.warning,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    aiSettings.hasApiKey
                                        ? tr(
                                            'Chave de API Configurada & Pronta',
                                            'API Key Configured & Ready')
                                        : tr(
                                            'Nenhuma chave ativa (modo offline alternativo)',
                                            'No active key (Offline fallback mode)'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: aiSettings.hasApiKey
                                          ? AppColors.success
                                          : AppColors.warning,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Google Gemini API Key Input
          Text(
            tr('Chave de API do Gemini (Google AI Studio)',
                'Gemini API Key (Google AI Studio)'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _apiKeyController,
            obscureText: _obscureApiKey,
            style: const TextStyle(
              fontSize: 13,
              fontFamily: 'monospace',
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'AIzaSy...',
              hintStyle: const TextStyle(color: AppColors.textMuted),
              filled: true,
              fillColor: AppColors.surfaceCard,
              prefixIcon: const Icon(Icons.vpn_key_rounded,
                  size: 16, color: AppColors.secondary),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      _obscureApiKey
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                    onPressed: () =>
                        setState(() => _obscureApiKey = !_obscureApiKey),
                    tooltip: _obscureApiKey
                        ? tr('Mostrar Chave', 'Show Key')
                        : tr('Ocultar Chave', 'Hide Key'),
                  ),
                  if (_apiKeyController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear_rounded,
                          size: 16, color: AppColors.textMuted),
                      onPressed: () {
                        setState(() {
                          _apiKeyController.clear();
                        });
                        ref.read(aiSettingsProvider.notifier).clearApiKey();
                      },
                      tooltip: tr('Limpar', 'Clear'),
                    ),
                ],
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide:
                    const BorderSide(color: AppColors.secondary, width: 1.5),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
          const SizedBox(height: 12),

          // Action row: Save Button & Link to Google AI Studio
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  foregroundColor: AppColors.background,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _saveApiKey,
                icon: const Icon(Icons.save_rounded, size: 15),
                label: Text(tr('Salvar Chave de API', 'Save API Key'),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: () => _openUrl(MonetizationConfig.googleAiStudioUrl),
                icon: const Icon(Icons.open_in_new_rounded,
                    size: 14, color: AppColors.secondary),
                label: Text(
                    tr('Obter Chave Grátis no Google AI Studio',
                        'Get Free Key at Google AI Studio'),
                    style: const TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Gemini Model Selector
          Text(
            tr('Modelo Gemini', 'Gemini Model'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildModelOptionCard(
                    key: const ValueKey('ai_model_option_gemini-2.5-flash'),
                    title: 'Gemini 2.5 Flash',
                    subtitle: tr(
                        'Rápido e eficiente para iterar UIs e widgets rapidamente',
                        'Fast & efficient for rapid UI & widget iteration'),
                    icon: Icons.bolt_rounded,
                    isSelected: aiSettings.selectedModel ==
                        AiSettingsState.geminiFlashModel,
                    onTap: () => ref
                        .read(aiSettingsProvider.notifier)
                        .setSelectedModel(AiSettingsState.geminiFlashModel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildModelOptionCard(
                    key: const ValueKey('ai_model_option_gemini-2.5-pro'),
                    title: 'Gemini 2.5 Pro',
                    subtitle: tr(
                        'Raciocínio mais profundo para telas e arquitetura complexas',
                        'Deeper reasoning for complex screens & architecture'),
                    icon: Icons.auto_awesome_rounded,
                    isSelected: aiSettings.selectedModel ==
                        AiSettingsState.geminiProModel,
                    onTap: () => ref
                        .read(aiSettingsProvider.notifier)
                        .setSelectedModel(AiSettingsState.geminiProModel),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Helper callout
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined,
                    size: 15, color: AppColors.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Sua chave de API BYOK e o modelo Gemini selecionado ficam salvos localmente em ~/.flrd/ai_settings.json no seu dispositivo e nunca são compartilhados com servidores de terceiros.',
                        'Your BYOK API key and selected Gemini model are stored locally in ~/.flrd/ai_settings.json on your device and never shared with third-party servers.'),
                    style: const TextStyle(
                      color: AppColors.textMuted,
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
    );
  }

  Widget _buildModelOptionCard({
    required Key key,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.secondary.withValues(alpha: 0.14)
                : AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.secondary : AppColors.borderSubtle,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? AppColors.secondary : AppColors.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 16,
                color: isSelected ? AppColors.secondary : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccountSyncStatusCard(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (user != null && user.isPro)
              ? AppColors.secondary.withValues(alpha: 0.3)
              : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: user != null
                  ? (user.isPro
                      ? AppColors.secondary.withValues(alpha: 0.18)
                      : AppColors.primary.withValues(alpha: 0.18))
                  : AppColors.surfaceCard,
              shape: BoxShape.circle,
            ),
            child: Icon(
              user != null
                  ? Icons.account_circle_rounded
                  : Icons.person_off_rounded,
              color: user != null
                  ? (user.isPro ? AppColors.secondary : AppColors.primary)
                  : AppColors.textMuted,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user != null
                            ? user.email
                            : tr(
                                'Conta Não Conectada', 'Account Not Connected'),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  user != null
                      ? tr('Conta da comunidade ativa',
                          'Community account active')
                      : tr(
                          'Conta opcional: só adiciona sua identidade na comunidade. O FLRD funciona inteiro sem ela.',
                          'Optional account: it only adds your community identity. FLRD works fully without it.'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => UserAccountDialog.show(context),
            icon: Icon(
              user != null ? Icons.account_circle_rounded : Icons.login_rounded,
              size: 14,
              color: AppColors.secondary,
            ),
            label: Text(
              user != null
                  ? tr('Gerenciar Conta', 'Manage Account')
                  : tr('Conectar Conta', 'Connect Account'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanAndBillingTab(
      BuildContext context, AiSettingsState aiSettings) {
    // Paid plans do not exist yet. This tab says so plainly instead of
    // showing checkout buttons that lead nowhere real.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildAccountSyncStatusCard(context),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.eco_rounded,
                        color: AppColors.success, size: 22),
                    const SizedBox(width: 10),
                    Text(
                      tr('FLRD é gratuito e open source',
                          'FLRD is free and open source'),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  tr(
                      'Não há planos pagos nem assinatura por enquanto. '
                          'Todos os recursos funcionam sem conta; a conta só '
                          'adiciona sua identidade na comunidade (número, '
                          'badges e ups). Se um dia houver plano pago, ele '
                          'aparece aqui de verdade.',
                      'There are no paid plans or subscriptions yet. '
                          'Every feature works without an account; the account '
                          'only adds your community identity (number, badges '
                          'and ups). If a paid plan ever exists, it will show '
                          'up here for real.'),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportTab(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Open source description
          Text(
            tr('Apoie o Desenvolvimento Independente',
                'Support Independent Development'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('O FLRD é um projeto independente de código aberto desenvolvido por Robson David (@iRoobsoN) para acelerar a criação de aplicações Flutter profissionais. Seu apoio financia o desenvolvimento de novos templates, presets arquiteturais e melhorias contínuas.',
                'FLRD is an independent open-source project developed by Robson David (@iRoobsoN) to accelerate the creation of professional Flutter applications. Your support funds the development of new templates, architectural presets, and continuous improvements.'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),

          // Pix Card (Brasil)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        tr('PIX (Brasil)', 'PIX (Brazil)'),
                        style: const TextStyle(
                          color: AppColors.success,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            AppColors.success.withValues(alpha: 0.2),
                        foregroundColor: AppColors.success,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6)),
                      ),
                      onPressed: () => _copyPixKey(context),
                      icon: const Icon(Icons.copy_rounded, size: 13),
                      label: Text(
                        tr('Copiar Chave', 'Copy Key'),
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const SelectableText(
                  MonetizationConfig.pixKey,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // PayPal Card (Global)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openUrl(MonetizationConfig.payPalUrl),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.payment_rounded,
                    color: AppColors.secondary,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PayPal (Global)',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('Apoie internacionalmente com cartão de crédito via PayPal.',
                              'Support internationally with a credit card via PayPal.'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.open_in_new_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // GitHub Sponsors Card
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openUrl(MonetizationConfig.githubSponsorsUrl),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.volunteer_activism_rounded,
                    color: Colors.pinkAccent,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'GitHub Sponsors (@iRoobsoN)',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('Apoio mensal recorrente através da plataforma oficial do GitHub.',
                              'Recurring monthly support through the official GitHub platform.'),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.open_in_new_rounded,
                    size: 16,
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

  Widget _buildFooter(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: () => _openUrl('https://github.com/iRoobsoN/flrd'),
            icon: const Icon(Icons.star_rounded, size: 16, color: Colors.amber),
            label: Text(tr('Dar Estrela no GitHub', 'Star on GitHub'),
                style: const TextStyle(fontSize: 11)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.surface,
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Fechar', 'Close'),
                style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
