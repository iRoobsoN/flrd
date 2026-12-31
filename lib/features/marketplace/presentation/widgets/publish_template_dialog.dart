import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/template_submission.dart';
import '../../providers/marketplace_provider.dart';
import '../../services/template_guardian_service.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';

class PublishTemplateDialog extends ConsumerStatefulWidget {
  final String? initialProjectPath;

  const PublishTemplateDialog({
    super.key,
    this.initialProjectPath,
  });

  static Future<void> show(BuildContext context, {String? projectPath}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) =>
          PublishTemplateDialog(initialProjectPath: projectPath),
    );
  }

  @override
  ConsumerState<PublishTemplateDialog> createState() =>
      _PublishTemplateDialogState();
}

class _PublishTemplateDialogState extends ConsumerState<PublishTemplateDialog> {
  final _guardian = TemplateGuardianService();

  final _titleController = TextEditingController();
  final _authorController = TextEditingController();
  final _githubController = TextEditingController();
  final _payoutController = TextEditingController();
  final _priceController = TextEditingController(text: '29');
  final _descController = TextEditingController();
  late final TextEditingController _pathController;

  TemplateTier _selectedTier = TemplateTier.starterKit;
  bool _isAuditing = false;
  SubmissionValidationResult? _auditResult;
  bool _manifestGenerated = false;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController(
      text: widget.initialProjectPath ?? Directory.current.path,
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _githubController.dispose();
    _payoutController.dispose();
    _priceController.dispose();
    _descController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  double get _currentPrice {
    final raw = _priceController.text.trim();
    if (raw.isEmpty) return 0.0;
    // Strip currency symbols and normalize comma separators
    final sanitized = raw.replaceAll(r'$', '').replaceAll(',', '.').trim();
    final parsed = double.tryParse(sanitized);
    if (parsed == null || parsed.isNaN || parsed.isInfinite || parsed <= 0.0) {
      return 0.0;
    }
    return parsed;
  }

  bool get _isBelowFloor => _currentPrice < _selectedTier.minimumPriceUsd;

  Future<void> _runAudit() async {
    setState(() {
      _isAuditing = true;
      _auditResult = null;
      _manifestGenerated = false;
    });

    final submission = TemplateSubmissionData(
      title: _titleController.text.trim().isEmpty
          ? tr('Meu Template', 'My Template', 'Mi Plantilla')
          : _titleController.text.trim(),
      authorName: _authorController.text.trim(),
      githubHandle: _githubController.text.trim(),
      payoutAccount: _payoutController.text.trim(),
      tier: _selectedTier,
      priceUsd: _currentPrice,
      description: _descController.text.trim(),
      projectPath: _pathController.text.trim(),
    );

    final knownFingerprints = ref.read(marketplaceKnownFingerprintsProvider);
    final projectDir = Directory(submission.projectPath);

    final result = await _guardian.validateSubmission(
      submission: submission,
      knownTemplates: knownFingerprints,
      projectDir: projectDir,
    );

    if (!mounted) return;
    setState(() {
      _isAuditing = false;
      _auditResult = result;
    });
  }

  Future<void> _generatePackage() async {
    final submission = TemplateSubmissionData(
      title: _titleController.text.trim().isEmpty
          ? tr('Meu Template', 'My Template', 'Mi Plantilla')
          : _titleController.text.trim(),
      authorName: _authorController.text.trim(),
      githubHandle: _githubController.text.trim(),
      payoutAccount: _payoutController.text.trim(),
      tier: _selectedTier,
      priceUsd: _currentPrice,
      description: _descController.text.trim(),
      projectPath: _pathController.text.trim(),
    );

    final projectDir = Directory(submission.projectPath);
    final fingerprint = await _guardian.generateFingerprint(projectDir,
        templateId: submission.title);

    final manifestData = _guardian.generateSignedManifest(
      submission: submission,
      fingerprint: fingerprint,
    );

    // Save manifest to project directory if it exists
    if (await projectDir.exists()) {
      final flrdDir = Directory('${projectDir.path}/.flrd');
      if (!await flrdDir.exists()) {
        await flrdDir.create(recursive: true);
      }
      final manifestFile = File('${flrdDir.path}/manifest.json');
      await manifestFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(manifestData),
        flush: true,
      );
    }

    if (!mounted) return;
    setState(() {
      _manifestGenerated = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 820,
        constraints: const BoxConstraints(maxHeight: 780),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 30,
              offset: const Offset(0, 15),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header
            _buildHeader(context),
            const Divider(color: AppColors.border, height: 1),

            // Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildPolicyBanner(),
                    const SizedBox(height: 20),

                    // Inputs Grid
                    _buildFormInputs(),
                    const SizedBox(height: 20),

                    // Price & Floor Section
                    _buildPricingSection(),
                    const SizedBox(height: 24),

                    // Audit Trigger & Results
                    _buildAuditSection(),
                  ],
                ),
              ),
            ),

            // Footer
            const Divider(color: AppColors.border, height: 1),
            _buildFooter(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              color: AppColors.secondary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                      'Publicar Template no Marketplace FLRD',
                      'Publish Template on the FLRD Marketplace',
                      'Publicar Plantilla en el Marketplace de FLRD'),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  tr(
                      'Curadoria oficial com piso de preço anti-prostituição e verificação estrutural anti-plágio.',
                      'Official curation with an anti-undercutting price floor and structural anti-plagiarism verification.',
                      'Curaduría oficial con piso de precio contra competencia desleal y verificación estructural antiplagio.'),
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildPolicyBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(Icons.shield_outlined, color: AppColors.primary, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              tr(
                  'Compromisso de Valor: Para proteger o ecossistema, os templates possuem preços mínimos por categoria e auditoria de AST para barrar clones com alteração trivial.',
                  'Value Commitment: To protect the ecosystem, templates have minimum prices per category and AST auditing to block clones with trivial changes.',
                  'Compromiso de Valor: Para proteger el ecosistema, las plantillas tienen precios mínimos por categoría y auditoría AST para bloquear clones con cambios triviales.'),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormInputs() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildTextField(
                controller: _titleController,
                label: tr(
                    'Título Comercial do Template',
                    'Commercial Template Title',
                    'Título Comercial de la Plantilla'),
                hint: tr('Ex: NovaBank FinTech Pro',
                    'E.g.: NovaBank FinTech Pro', 'Ej.: NovaBank FinTech Pro'),
                icon: Icons.title_rounded,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildTextField(
                controller: _pathController,
                label: tr('Pasta Local do Projeto', 'Local Project Folder',
                    'Carpeta Local del Proyecto'),
                hint: tr('c:/meus_projetos/meu_app', 'c:/my_projects/my_app',
                    'c:/mis_proyectos/mi_app'),
                icon: Icons.folder_open_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _buildTextField(
                controller: _authorController,
                label: tr('Nome do Autor / Criador', 'Author / Creator Name',
                    'Nombre del Autor / Creador'),
                hint:
                    tr('Ex: Maria Silva', 'E.g.: Jane Doe', 'Ej.: María Silva'),
                icon: Icons.person_outline_rounded,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildTextField(
                controller: _githubController,
                label: tr(
                    'Usuário do GitHub', 'GitHub Handle', 'Usuario de GitHub'),
                hint: tr('Ex: maria-dev', 'E.g.: jane-dev', 'Ej.: maria-dev'),
                icon: Icons.code_rounded,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildTextField(
                controller: _payoutController,
                label: tr(
                    'Conta de Recebimento (Pix / PayPal)',
                    'Payout Account (Pix / PayPal)',
                    'Cuenta de Cobro (Pix / PayPal)'),
                hint: tr('seu-email@gmail.com', 'your-email@gmail.com',
                    'tu-correo@gmail.com'),
                icon: Icons.payments_outlined,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPricingSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isBelowFloor ? AppColors.danger : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
                'Categoria & Regra de Piso de Preço',
                'Category & Price Floor Rule',
                'Categoría y Regla de Piso de Precio'),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          // Tier Selectors
          Row(
            children: TemplateTier.values.map((tier) {
              final isSelected = _selectedTier == tier;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _selectedTier = tier;
                        if (_currentPrice < tier.minimumPriceUsd) {
                          _priceController.text =
                              tier.minimumPriceUsd.toStringAsFixed(0);
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary.withValues(alpha: 0.15)
                            : AppColors.surfaceCard,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.borderSubtle,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tier.label,
                            style: TextStyle(
                              color: isSelected
                                  ? AppColors.primary
                                  : AppColors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tr(
                                'Piso: \$${tier.minimumPriceUsd.toStringAsFixed(0)} USD',
                                'Floor: \$${tier.minimumPriceUsd.toStringAsFixed(0)} USD',
                                'Piso: \$${tier.minimumPriceUsd.toStringAsFixed(0)} USD'),
                            style: const TextStyle(
                              color: AppColors.secondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Price Input and Split Calculator
          Row(
            children: [
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _priceController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*[\.,]?\d{0,2}')),
                  ],
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    labelText: tr('Preço Pretendido (\$ USD)',
                        'Asking Price (\$ USD)', 'Precio Deseado (\$ USD)'),
                    prefixText: '\$ ',
                    labelStyle: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12),
                    filled: true,
                    fillColor: AppColors.surfaceCard,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Seu Repasse (75%)', 'Your Payout (75%)',
                                  'Tu Pago (75%)'),
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 11),
                            ),
                            Text(
                              '\$${(_currentPrice * 0.75).toStringAsFixed(2)} USD',
                              style: const TextStyle(
                                color: AppColors.success,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Taxa FLRD (25%)', 'FLRD Fee (25%)',
                                  'Comisión FLRD (25%)'),
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 11),
                            ),
                            Text(
                              '\$${(_currentPrice * 0.25).toStringAsFixed(2)} USD',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Piso Exigido', 'Required Floor',
                                  'Piso Requerido'),
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 11),
                            ),
                            Text(
                              '\$${_selectedTier.minimumPriceUsd.toStringAsFixed(0)} USD',
                              style: TextStyle(
                                color: _isBelowFloor
                                    ? AppColors.danger
                                    : AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          if (_isBelowFloor) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border:
                    Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: AppColors.danger, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                          'Preço abaixo do piso (\$${_selectedTier.minimumPriceUsd.toStringAsFixed(0)} USD). Ajuste o valor para prosseguir com a submissão.',
                          'Price below the floor (\$${_selectedTier.minimumPriceUsd.toStringAsFixed(0)} USD). Adjust the amount to proceed with submission.',
                          'Precio por debajo del piso (\$${_selectedTier.minimumPriceUsd.toStringAsFixed(0)} USD). Ajusta el monto para continuar con el envío.'),
                      style: const TextStyle(
                          color: AppColors.danger, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAuditSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(
                    'Auditoria de Segurança & Anti-Plágio',
                    'Security & Anti-Plagiarism Audit',
                    'Auditoría de Seguridad y Antiplagio'),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _isAuditing ? null : _runAudit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              icon: _isAuditing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.security_rounded, size: 16),
              label: Text(_isAuditing
                  ? tr('Auditando...', 'Auditing...', 'Auditando...')
                  : tr(
                      'Executar Auditoria', 'Run Audit', 'Ejecutar Auditoría')),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_auditResult != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _auditResult!.isValid
                  ? AppColors.success.withValues(alpha: 0.1)
                  : AppColors.danger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _auditResult!.isValid
                    ? AppColors.success
                    : AppColors.danger,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _auditResult!.isValid
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: _auditResult!.isValid
                          ? AppColors.success
                          : AppColors.danger,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _auditResult!.isValid
                          ? tr(
                              'Auditoria Aprovada com Sucesso!',
                              'Audit Passed Successfully!',
                              '¡Auditoría Aprobada con Éxito!')
                          : tr(
                              'Pendências Encontradas na Auditoria',
                              'Issues Found in the Audit',
                              'Problemas Encontrados en la Auditoría'),
                      style: TextStyle(
                        color: _auditResult!.isValid
                            ? AppColors.success
                            : AppColors.danger,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildAuditCheckRow(
                  label: tr('Piso de Preço Respeitado', 'Price Floor Respected',
                      'Piso de Precio Respetado'),
                  passed: _auditResult!.priceFloorMet,
                ),
                _buildAuditCheckRow(
                  label: tr(
                      'Segurança & Ausência de Chaves Privadas',
                      'Security & No Private Keys',
                      'Seguridad y Ausencia de Claves Privadas'),
                  passed: _auditResult!.securityPassed,
                ),
                _buildAuditCheckRow(
                  label: tr(
                      'Originalidade & Anti-Plágio (< 70% similaridade)',
                      'Originality & Anti-Plagiarism (< 70% similarity)',
                      'Originalidad y Antiplagio (< 70% de similitud)'),
                  passed: _auditResult!.originalityPassed,
                  extra: tr(
                      'Similaridade máxima: ${(_auditResult!.similarityScore * 100).toStringAsFixed(1)}%',
                      'Maximum similarity: ${(_auditResult!.similarityScore * 100).toStringAsFixed(1)}%',
                      'Similitud máxima: ${(_auditResult!.similarityScore * 100).toStringAsFixed(1)}%'),
                ),
                if (_auditResult!.errors.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Divider(color: AppColors.borderSubtle),
                  ..._auditResult!.errors.map(
                    (err) => Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '• $err',
                        style: const TextStyle(
                            color: AppColors.danger, fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Center(
              child: Text(
                tr(
                    'Clique em "Executar Auditoria" para validar conformidade com as regras do marketplace.',
                    'Click "Run Audit" to validate compliance with the marketplace rules.',
                    'Haz clic en "Ejecutar Auditoría" para validar el cumplimiento de las reglas del marketplace.'),
                style:
                    const TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          ),
        ],
        if (_manifestGenerated) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.primary),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded,
                    color: AppColors.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(
                        'Manifesto de titularidade assinado gerado em .flrd/manifest.json! Pronto para empacotamento.',
                        'Signed ownership manifest generated at .flrd/manifest.json! Ready for packaging.',
                        '¡Manifiesto de titularidad firmado generado en .flrd/manifest.json! Listo para empaquetar.'),
                    style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAuditCheckRow(
      {required String label, required bool passed, String? extra}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            passed ? Icons.check_rounded : Icons.close_rounded,
            color: passed ? AppColors.success : AppColors.danger,
            size: 15,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: passed ? AppColors.textPrimary : AppColors.danger,
                fontSize: 12,
              ),
            ),
          ),
          if (extra != null)
            Text(
              extra,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 16, color: AppColors.textMuted),
        labelStyle: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final canGenerate =
        _auditResult != null && _auditResult!.isValid && !_isBelowFloor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Cancelar', 'Cancel', 'Cancelar'),
                style: const TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton.icon(
            onPressed: canGenerate ? _generatePackage : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.rocket_launch_rounded, size: 16),
            label: Text(
              tr(
                  'Gerar Manifesto & Empacotar (.flrdpkg)',
                  'Generate Manifest & Package (.flrdpkg)',
                  'Generar Manifiesto y Empaquetar (.flrdpkg)'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
