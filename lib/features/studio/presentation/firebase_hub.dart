// Aba Firebase do Studio: diagnóstico, formulário de provisionamento,
// preview do plano com selos de risco e execução confirmada passo a passo.
//
// Regras de segurança da UI:
// - Nenhum passo que altera nuvem, publica deploy ou mexe em arquivo local
//   roda sem diálogo de confirmação listando exatamente o que vai rodar.
// - Deploy começa em dry-run por padrão.
// - Passos de console (Auth, domínio, Blaze) só abrem o navegador; o FLRD
//   nunca finge que automatizou o que a CLI não faz.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/localization/language_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../projects/models/registered_project.dart';
import '../services/firebase_project_service.dart';

class FirebaseHub extends StatefulWidget {
  const FirebaseHub({super.key, required this.project, this.service});

  final RegisteredProject project;

  /// Injetável para testes.
  final FirebaseProjectService? service;

  @override
  State<FirebaseHub> createState() => _FirebaseHubState();
}

class _FirebaseHubState extends State<FirebaseHub> {
  late final FirebaseProjectService _service;
  FirebaseProjectDiagnosis? _diagnosis;
  List<FirebaseToolStatus> _tools = const [];
  bool _loading = true;
  bool _running = false;
  String? _loadError;

  final _projectIdCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _regionCtrl = TextEditingController(text: 'southamerica-east1');
  final _domainCtrl = TextEditingController();

  final Set<FirebasePlatform> _platforms = {
    FirebasePlatform.android,
    FirebasePlatform.web,
  };
  final Set<FirebaseService> _services = {
    FirebaseService.auth,
    FirebaseService.firestore,
    FirebaseService.hosting,
  };
  bool _dryRunDeploy = true;

  /// Passos marcados para executar (ids). Guiados não executam.
  final Set<String> _selectedSteps = {};
  bool _selectionInitialized = false;
  final List<String> _log = [];

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? FirebaseProjectService();
    _load();
  }

  @override
  void dispose() {
    _projectIdCtrl.dispose();
    _displayNameCtrl.dispose();
    _regionCtrl.dispose();
    _domainCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final diagnosis = await _service.diagnose(widget.project.path);
      final tools = await _service.detectTools();
      if (!mounted) return;
      setState(() {
        _diagnosis = diagnosis;
        _tools = tools;
        _loading = false;
        if (_projectIdCtrl.text.isEmpty) {
          _projectIdCtrl.text = diagnosis.effectiveProjectId ?? '';
        }
        if (_displayNameCtrl.text.isEmpty) {
          _displayNameCtrl.text = widget.project.name;
        }
        if (diagnosis.firestoreLocation != null &&
            _regionCtrl.text == 'southamerica-east1') {
          _regionCtrl.text = diagnosis.firestoreLocation!;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = '$e';
      });
    }
  }

  FirebaseProvisionOptions get _options => FirebaseProvisionOptions(
        projectId: _projectIdCtrl.text.trim(),
        displayName: _displayNameCtrl.text.trim(),
        region: _regionCtrl.text.trim(),
        platforms: Set.of(_platforms),
        services: Set.of(_services),
        customDomain:
            _domainCtrl.text.trim().isEmpty ? null : _domainCtrl.text.trim(),
        dryRunDeploy: _dryRunDeploy,
      );

  List<FirebasePlanStep> get _plan {
    final diagnosis = _diagnosis;
    if (diagnosis == null) return const [];
    return _service.buildPlan(
      options: _options,
      diagnosis: diagnosis,
      tools: _tools,
    );
  }

  void _ensureSelection(List<FirebasePlanStep> plan) {
    if (_selectionInitialized) return;
    _selectionInitialized = true;
    for (final step in plan) {
      if (step.isExecutable) _selectedSteps.add(step.id);
    }
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copy(
    String text,
    String toastPt,
    String toastEn,
    String toastEs,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    AppToast.show(context, message: tr(toastPt, toastEn, toastEs));
  }

  Future<void> _runSelected() async {
    final diagnosis = _diagnosis;
    if (diagnosis == null || _running) return;
    final options = _options;
    final errors = _service.validateOptions(options);
    if (errors.isNotEmpty) {
      AppToast.show(
        context,
        message: tr(
          'Corrija o formulário antes de executar: ${errors.values.first}',
          'Fix the form before running: ${errors.values.first}',
          'Corrige el formulario antes de ejecutar: ${errors.values.first}',
        ),
      );
      return;
    }

    final plan = _plan
        .where((step) => step.isExecutable && _selectedSteps.contains(step.id))
        .toList();
    if (plan.isEmpty) {
      AppToast.show(
        context,
        message: tr(
          'Nenhum passo executável selecionado.',
          'No executable step selected.',
          'Ningún paso ejecutable seleccionado.',
        ),
      );
      return;
    }

    final risky = plan.where((step) => step.requiresConfirmation).toList();
    if (risky.isNotEmpty) {
      final confirmed = await _confirmRun(plan, risky);
      if (!confirmed || !mounted) return;
    }

    setState(() {
      _running = true;
      _log.add(
        tr(
          '--- Executando ${plan.length} passo(s) ---',
          '--- Running ${plan.length} step(s) ---',
          '--- Ejecutando ${plan.length} paso(s) ---',
        ),
      );
    });

    for (final step in plan) {
      if (!mounted) return;
      setState(() => _log.add('▶ ${step.title()}'));
      final result = await _service.runStep(
        step: step,
        options: options,
        diagnosis: diagnosis,
      );
      if (!mounted) return;
      setState(() {
        if (result.output.isNotEmpty) _log.add(result.output);
        _log.add(
          result.success
              ? tr(
                  '✓ ${step.title()}',
                  '✓ ${step.title()}',
                  '✓ ${step.title()}',
                )
              : tr(
                  '✗ ${step.title()} (código ${result.exitCode}). '
                      'Parando aqui para não empilhar erro.',
                  '✗ ${step.title()} (exit ${result.exitCode}). '
                      'Stopping here so errors do not pile up.',
                  '✗ ${step.title()} (código ${result.exitCode}). '
                      'Deteniendo aquí para no acumular errores.',
                ),
        );
      });
      if (!result.success) break;
    }

    if (!mounted) return;
    setState(() => _running = false);
    await _load();
  }

  Future<bool> _confirmRun(
    List<FirebasePlanStep> plan,
    List<FirebasePlanStep> risky,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            tr('Confirmar execução', 'Confirm run', 'Confirmar ejecución'),
            style: const TextStyle(color: AppColors.textPrimary),
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tr(
                      'Estes passos alteram arquivos locais, criam recursos '
                          'na sua conta Google ou publicam deploy:',
                      'These steps change local files, create resources on '
                          'your Google account, or deploy:',
                      'Estos pasos modifican archivos locales, crean recursos '
                          'en tu cuenta de Google o publican despliegues:',
                    ),
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  for (final step in risky) ...[
                    Text(
                      '• ${step.title()}'
                      '${step.requiresBlaze ? tr(' (exige Blaze/billing)', ' (requires Blaze/billing)', ' (requiere Blaze/facturación)') : ''}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (step.displayCommand.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 14, bottom: 8),
                        child: SelectableText(
                          step.displayCommand,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    _dryRunDeploy
                        ? tr(
                            'Deploy em dry-run: valida sem publicar.',
                            'Deploy dry-run on: validates without publishing.',
                            'Despliegue en dry-run: valida sin publicar.',
                          )
                        : tr(
                            'Dry-run desligado: o deploy publica de verdade.',
                            'Dry-run off: deploy really publishes.',
                            'Dry-run desactivado: el despliegue publica de verdad.',
                          ),
                    style: TextStyle(
                      color:
                          _dryRunDeploy ? AppColors.success : AppColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(tr('Cancelar', 'Cancel', 'Cancelar')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(tr('Executar', 'Run', 'Ejecutar')),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return LanguageReactiveBuilder(
      builder: (context) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final diagnosis = _diagnosis;
    if (_loadError != null || diagnosis == null) {
      return _buildError(
        _loadError ??
            tr(
              'Não consegui diagnosticar o projeto.',
              'Could not diagnose the project.',
              'No se pudo diagnosticar el proyecto.',
            ),
      );
    }

    final plan = _plan;
    _ensureSelection(plan);
    final errors = _service.validateOptions(_options);
    final firebaseTool = _tools.where((t) => t.id == 'firebase').firstOrNull;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildHeader(diagnosis),
        const SizedBox(height: 12),
        if (!diagnosis.isFlutterProject)
          _banner(
            Icons.warning_amber_rounded,
            AppColors.warning,
            tr(
              'Esta pasta não parece um projeto Flutter (sem pubspec.yaml '
                  'com sdk: flutter). Abra o projeto certo antes de '
                  'provisionar.',
              'This folder does not look like a Flutter project (no '
                  'pubspec.yaml with sdk: flutter). Open the right project '
                  'before provisioning.',
              'Esta carpeta no parece un proyecto Flutter (sin pubspec.yaml '
                  'con sdk: flutter). Abre el proyecto correcto antes de '
                  'aprovisionar.',
            ),
          ),
        if (diagnosis.firebaseOptionsIsPlaceholder)
          _banner(
            Icons.construction_rounded,
            AppColors.warning,
            tr(
              'firebase_options.dart ainda é placeholder '
                  '(${diagnosis.projectIdFromOptions ?? 'sem projectId'}): '
                  'o app roda offline/mockado até o passo '
                  '"flutterfire configure" gerar a configuração real.',
              'firebase_options.dart is still a placeholder '
                  '(${diagnosis.projectIdFromOptions ?? 'no projectId'}): '
                  'the app runs offline/mocked until the '
                  '"flutterfire configure" step generates the real config.',
              'firebase_options.dart sigue siendo un marcador '
                  '(${diagnosis.projectIdFromOptions ?? 'sin projectId'}): '
                  'la app corre en modo offline/simulado hasta que '
                  '"flutterfire configure" genere la configuración real.',
            ),
          ),
        if (firebaseTool != null && !firebaseTool.installed)
          _banner(
            Icons.terminal_rounded,
            AppColors.danger,
            tr(
              'Firebase CLI não encontrada. Instale com '
                  'npm install -g firebase-tools e reabra esta aba.',
              'Firebase CLI not found. Install it with '
                  'npm install -g firebase-tools and reopen this tab.',
              'Firebase CLI no encontrada. Instálala con '
                  'npm install -g firebase-tools y vuelve a abrir esta pestaña.',
            ),
          ),
        if (firebaseTool != null &&
            firebaseTool.installed &&
            !firebaseTool.isLoggedIn)
          _banner(
            Icons.login_rounded,
            AppColors.warning,
            tr(
              'Firebase CLI instalada, mas nenhuma conta logada detectada. '
                  'O passo de login do plano abre o navegador para autorizar.',
              'Firebase CLI installed, but no signed-in account detected. '
                  'The login step in the plan opens the browser to authorize.',
              'Firebase CLI instalada, pero no se detectó ninguna cuenta '
                  'conectada. El paso de acceso del plan abre el navegador para autorizar.',
            ),
          ),
        const SizedBox(height: 4),
        _buildStatusCards(diagnosis),
        const SizedBox(height: 16),
        _buildForm(errors),
        const SizedBox(height: 16),
        _buildPlan(plan),
        const SizedBox(height: 16),
        _buildLog(),
      ],
    );
  }

  Widget _buildError(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 32),
          const SizedBox(height: 12),
          Text(message, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _load,
            child: Text(tr('Tentar de novo', 'Try again', 'Intentar de nuevo')),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(FirebaseProjectDiagnosis diagnosis) {
    final projectId = _projectIdCtrl.text.trim();
    return Row(
      children: [
        const Icon(
          Icons.local_fire_department_rounded,
          color: AppColors.warning,
          size: 22,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'Firebase — provisionamento guiado',
                  'Firebase — guided provisioning',
                  'Firebase — aprovisionamiento guiado',
                ),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                diagnosis.isConfigured
                    ? tr(
                        'Configuração real detectada para '
                            '${diagnosis.effectiveProjectId ?? ''}.',
                        'Real configuration detected for '
                            '${diagnosis.effectiveProjectId ?? ''}.',
                        'Configuración real detectada para '
                            '${diagnosis.effectiveProjectId ?? ''}.',
                      )
                    : tr(
                        'Diagnóstico local + plano confirmado antes de '
                            'qualquer alteração na nuvem.',
                        'Local diagnosis + confirmed plan before any cloud '
                            'change.',
                        'Diagnóstico local + plan confirmado antes de '
                            'cualquier cambio en la nube.',
                      ),
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: tr(
            'Recarregar diagnóstico',
            'Reload diagnosis',
            'Recargar diagnóstico',
          ),
          onPressed: _running ? null : _load,
          icon: const Icon(
            Icons.refresh_rounded,
            color: AppColors.textSecondary,
          ),
        ),
        if (FirebaseProjectService.validateProjectId(projectId) == null)
          OutlinedButton.icon(
            onPressed: () =>
                _openUrl(_service.consoleUrl(projectId, 'overview')),
            icon: const Icon(Icons.open_in_new_rounded, size: 14),
            label: Text(
              tr('Console Firebase', 'Firebase console', 'Consola de Firebase'),
            ),
          ),
      ],
    );
  }

  Widget _banner(IconData icon, Color color, String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCards(FirebaseProjectDiagnosis diagnosis) {
    String yesNo(bool value) =>
        value ? tr('sim', 'yes', 'sí') : tr('não', 'no', 'no');
    final cards = <(String, String, bool)>[
      (
        tr('Pacotes Firebase', 'Firebase packages', 'Paquetes Firebase'),
        diagnosis.firebasePackages.isEmpty
            ? tr('nenhum', 'none', 'ninguno')
            : diagnosis.firebasePackages.join(', '),
        diagnosis.firebasePackages.isNotEmpty,
      ),
      (
        'firebase_options.dart',
        !diagnosis.firebaseOptionsExists
            ? tr('ausente', 'missing', 'ausente')
            : diagnosis.firebaseOptionsIsPlaceholder
                ? tr('placeholder', 'placeholder', 'marcador')
                : tr('real', 'real', 'real'),
        diagnosis.isConfigured,
      ),
      (
        'google-services.json',
        yesNo(diagnosis.googleServicesJsonExists),
        diagnosis.googleServicesJsonExists,
      ),
      (
        'firebase.json',
        diagnosis.firebaseJsonExists
            ? diagnosis.firebaseJsonServices.join(', ')
            : tr('ausente', 'missing', 'ausente'),
        diagnosis.firebaseJsonExists,
      ),
      (
        '.firebaserc',
        diagnosis.firebasercProjectId ?? tr('ausente', 'missing', 'ausente'),
        diagnosis.firebasercProjectId != null,
      ),
      (
        'firestore.rules',
        yesNo(diagnosis.firestoreRulesExists),
        diagnosis.firestoreRulesExists,
      ),
      (
        'storage.rules',
        yesNo(diagnosis.storageRulesExists),
        diagnosis.storageRulesExists,
      ),
      (
        'functions/',
        yesNo(diagnosis.functionsPackageExists),
        diagnosis.functionsPackageExists,
      ),
      (
        tr('Package Android', 'Android package', 'Paquete Android'),
        diagnosis.androidApplicationId ??
            tr('não detectado', 'not detected', 'no detectado'),
        diagnosis.androidApplicationId != null,
      ),
      for (final tool in _tools)
        (
          tool.id,
          tool.installed
              ? (tool.version ?? tr('instalado', 'installed', 'instalado')) +
                  (tool.loggedInAccountMasked != null
                      ? ' • ${tool.loggedInAccountMasked}'
                      : '')
              : tr('não encontrado', 'not found', 'no encontrado'),
          tool.installed,
        ),
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (title, value, ok) in cards)
          Container(
            width: 230,
            padding: const EdgeInsets.all(12),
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
                    Icon(
                      ok
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: ok ? AppColors.success : AppColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildForm(Map<String, String> errors) {
    InputDecoration decoration(String label, String? error, [String? hint]) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: error,
        isDense: true,
        border: const OutlineInputBorder(),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Projeto e serviços',
              'Project and services',
              'Proyecto y servicios',
            ),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _projectIdCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: decoration(
                    tr(
                      'Firebase Project ID',
                      'Firebase Project ID',
                      'Firebase Project ID',
                    ),
                    errors['projectId'],
                    'brilhocar-saas',
                  ),
                ),
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _displayNameCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: decoration(
                    tr(
                      'Nome de exibição',
                      'Display name',
                      'Nombre visible',
                    ),
                    errors['displayName'],
                  ),
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _regionCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: decoration(
                    tr(
                      'Região (Firestore/Functions)',
                      'Region (Firestore/Functions)',
                      'Región (Firestore/Functions)',
                    ),
                    errors['region'],
                    'southamerica-east1',
                  ),
                ),
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _domainCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: decoration(
                    tr(
                      'Domínio customizado (opcional)',
                      'Custom domain (optional)',
                      'Dominio personalizado (opcional)',
                    ),
                    errors['customDomain'],
                    'app.empresa.com.br',
                  ),
                ),
              ),
            ],
          ),
          if (_domainCtrl.text.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              tr(
                'Domínio customizado é conectado no console do Hosting; '
                    'você cria os registros TXT/A no seu DNS e o Firebase '
                    'emite o SSL. O FLRD não altera seu DNS.',
                'Custom domains are connected in the Hosting console; you '
                    'create the TXT/A records in your DNS and Firebase '
                    'issues the SSL certificate. FLRD does not change '
                    'your DNS.',
                'El dominio personalizado se conecta en la consola de Hosting; '
                    'crea los registros TXT/A en tu DNS y Firebase emite el '
                    'certificado SSL. FLRD no modifica tu DNS.',
              ),
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            tr('Plataformas', 'Platforms', 'Plataformas'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final platform in FirebasePlatform.values)
                FilterChip(
                  label: Text(platform.label),
                  selected: _platforms.contains(platform),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _platforms.add(platform);
                    } else {
                      _platforms.remove(platform);
                    }
                  }),
                ),
            ],
          ),
          if (errors['platforms'] != null) _fieldError(errors['platforms']!),
          const SizedBox(height: 14),
          Text(
            tr('Serviços', 'Services', 'Servicios'),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final service in FirebaseService.values)
                FilterChip(
                  label: Text(
                    service == FirebaseService.functions
                        ? '${service.label} (Blaze)'
                        : service.label,
                  ),
                  selected: _services.contains(service),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _services.add(service);
                    } else {
                      _services.remove(service);
                    }
                  }),
                ),
            ],
          ),
          if (errors['services'] != null) _fieldError(errors['services']!),
          if (_services.contains(FirebaseService.functions)) ...[
            const SizedBox(height: 8),
            Text(
              tr(
                'Cloud Functions exige plano Blaze (billing ativo, pague '
                    'pelo uso). Auth, Firestore, Storage, Hosting e FCM '
                    'funcionam no plano gratuito dentro das cotas.',
                'Cloud Functions requires the Blaze plan (billing enabled, '
                    'pay as you go). Auth, Firestore, Storage, Hosting and '
                    'FCM work on the free plan within quotas.',
                'Cloud Functions requiere el plan Blaze (facturación activa, '
                    'pago por uso). Auth, Firestore, Storage, Hosting y FCM '
                    'funcionan en el plan gratuito dentro de las cuotas.',
              ),
              style: const TextStyle(color: AppColors.warning, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                tr(
                  'Deploy em dry-run (validar sem publicar)',
                  'Deploy dry-run (validate without publishing)',
                  'Despliegue en dry-run (validar sin publicar)',
                ),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                ),
              ),
              subtitle: Text(
                tr(
                  'Recomendado: desligue só quando for publicar de verdade.',
                  'Recommended: turn off only when really publishing.',
                  'Recomendado: desactívalo solo cuando vayas a publicar de verdad.',
                ),
                style:
                    const TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              value: _dryRunDeploy,
              onChanged: (value) => setState(() => _dryRunDeploy = value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fieldError(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.danger, fontSize: 12),
      ),
    );
  }

  ({String label, Color color}) _kindBadge(FirebaseStepKind kind) {
    return switch (kind) {
      FirebaseStepKind.readOnly => (
          label: tr('somente leitura', 'read-only', 'solo lectura'),
          color: AppColors.secondary,
        ),
      FirebaseStepKind.local => (
          label: tr('local', 'local', 'local'),
          color: AppColors.primary,
        ),
      FirebaseStepKind.cloudMutation => (
          label: tr('altera a nuvem', 'cloud change', 'cambio en la nube'),
          color: AppColors.warning,
        ),
      FirebaseStepKind.consoleGuided => (
          label: tr('guiado no console', 'console-guided', 'guiado en consola'),
          color: AppColors.textSecondary,
        ),
      FirebaseStepKind.deploy => (label: 'deploy', color: AppColors.danger),
    };
  }

  Widget _buildPlan(List<FirebasePlanStep> plan) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(
                    'Plano de provisionamento',
                    'Provisioning plan',
                    'Plan de aprovisionamiento',
                  ),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _running ? null : _runSelected,
                icon: _running
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text(
                  _running
                      ? tr('Executando...', 'Running...', 'Ejecutando...')
                      : tr(
                          'Executar selecionados',
                          'Run selected',
                          'Ejecutar seleccionados',
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Revise cada passo. Passos que alteram nuvem, publicam ou '
                  'mexem em arquivo pedem confirmação antes de rodar.',
              'Review each step. Steps that change the cloud, deploy, or '
                  'touch local files ask for confirmation before running.',
              'Revisa cada paso. Los pasos que modifican la nube, publican o '
                  'editan archivos piden confirmación antes de ejecutarse.',
            ),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          for (final step in plan) _buildStep(step),
        ],
      ),
    );
  }

  Widget _buildStep(FirebasePlanStep step) {
    final badge = _kindBadge(step.kind);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            value: step.isExecutable && _selectedSteps.contains(step.id),
            onChanged: !step.isExecutable || _running
                ? null
                : (value) => setState(() {
                      if (value ?? false) {
                        _selectedSteps.add(step.id);
                      } else {
                        _selectedSteps.remove(step.id);
                      }
                    }),
          ),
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
                      step.title(),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _chip(badge.label, badge.color),
                    if (step.requiresConfirmation)
                      _chip(
                        tr(
                          'pede confirmação',
                          'asks confirmation',
                          'pide confirmación',
                        ),
                        AppColors.warning,
                      ),
                    if (step.requiresBlaze)
                      _chip(
                        tr('exige Blaze', 'requires Blaze', 'requiere Blaze'),
                        AppColors.danger,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  step.description(),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (step.skipCondition != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    tr('Pulo: ', 'Skip: ', 'Omitir: ') + step.skipCondition!(),
                    style: const TextStyle(
                      color: AppColors.secondary,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (step.displayCommand.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: SelectableText(
                            step.displayCommand,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: tr(
                            'Copiar comando', 'Copy command', 'Copiar comando'),
                        onPressed: () => _copy(
                          step.displayCommand,
                          'Comando copiado.',
                          'Command copied.',
                          'Comando copiado.',
                        ),
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: 16,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
                if (step.consoleUrl != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _openUrl(step.consoleUrl!),
                    icon: const Icon(Icons.open_in_new_rounded, size: 14),
                    label: Text(
                      tr(
                        'Abrir no console',
                        'Open in console',
                        'Abrir en la consola',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 10.5)),
    );
  }

  Widget _buildLog() {
    if (_log.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.backgroundSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('Log de execução', 'Run log', 'Registro de ejecución'),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Copiar log', 'Copy log', 'Copiar registro'),
                onPressed: () => _copy(
                  _log.join('\n'),
                  'Log copiado.',
                  'Log copied.',
                  'Registro copiado.',
                ),
                icon: const Icon(
                  Icons.copy_rounded,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            _log.join('\n'),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
