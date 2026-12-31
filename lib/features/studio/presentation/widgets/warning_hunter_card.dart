import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../services/warning_hunter_service.dart';

/// Card da caçadora de warnings: lista os warnings encontrados agrupados,
/// mostra o diff de cada correção segura para revisão e só aplica o que
/// o usuário confirmar. Depois de aplicar, oferece rodar o analyze de
/// novo para confirmar que sumiu de verdade.
class WarningHunterCard extends ConsumerStatefulWidget {
  const WarningHunterCard({
    super.key,
    required this.result,
    required this.onApplyFixes,
    this.onReanalyze,
    this.onDismiss,
  });

  final WarningHuntResult result;

  /// Aplica as correções selecionadas; retorna quantas foram aplicadas.
  final Future<int> Function(List<WarningFix> fixes) onApplyFixes;

  /// Roda `flutter analyze` de novo (verificação pós-correção).
  final VoidCallback? onReanalyze;
  final VoidCallback? onDismiss;

  @override
  ConsumerState<WarningHunterCard> createState() => _WarningHunterCardState();
}

class _WarningHunterCardState extends ConsumerState<WarningHunterCard> {
  final Set<WarningFix> _selected = {};
  bool _applying = false;
  int? _appliedCount;

  @override
  void initState() {
    super.initState();
    _selected.addAll(widget.result.fixes);
  }

  Future<void> _apply() async {
    setState(() => _applying = true);
    final applied = await widget.onApplyFixes(_selected.toList());
    if (!mounted) return;
    setState(() {
      _applying = false;
      _appliedCount = applied;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final result = widget.result;
    final manual = result.warnings
        .where((w) => !result.fixes.any((f) => f.warning == w))
        .toList();
    return Container(
      key: const ValueKey('warning_hunter_card'),
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pest_control_rounded,
                  size: 15, color: AppColors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(
                    'Caçadora de warnings: ${result.warnings.length} '
                        'encontrado(s), ${result.fixableCount} com correção '
                        'segura, ${result.manualCount} para revisar na mão',
                    'Warning hunter: ${result.warnings.length} '
                        'found, ${result.fixableCount} with a safe '
                        'fix, ${result.manualCount} to review manually',
                    'Cazador de advertencias: ${result.warnings.length} '
                        'encontrada(s), ${result.fixableCount} con corrección '
                        'segura, ${result.manualCount} para revisar manualmente',
                  ),
                  style: const TextStyle(
                    color: AppColors.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.onDismiss != null)
                InkWell(
                  onTap: widget.onDismiss,
                  child: const Icon(Icons.close_rounded, size: 13),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final fix in result.fixes)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _selected.contains(fix),
              onChanged: _appliedCount != null
                  ? null
                  : (value) => setState(() {
                        if (value == true) {
                          _selected.add(fix);
                        } else {
                          _selected.remove(fix);
                        }
                      }),
              title: Text(
                '${fix.warning.code} • ${fix.warning.location}',
                style: const TextStyle(fontSize: 11),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fix.warning.explanationPtBr,
                      style: const TextStyle(fontSize: 10.5)),
                  const SizedBox(height: 2),
                  Text(
                    fix.diffPreview,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          for (final warning in manual)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline_rounded, size: 14),
              title: Text(
                '${warning.code} • ${warning.location}',
                style: const TextStyle(fontSize: 11),
              ),
              subtitle: Text(
                warning.explanationPtBr,
                style: const TextStyle(fontSize: 10.5),
              ),
            ),
          const SizedBox(height: 6),
          if (_appliedCount == null)
            ElevatedButton.icon(
              key: const ValueKey('warning_hunter_apply_button'),
              onPressed: (_applying || _selected.isEmpty) ? null : _apply,
              icon: Icon(
                _applying
                    ? Icons.hourglass_top_rounded
                    : Icons.auto_fix_high_rounded,
                size: 14,
              ),
              label: Text(
                _applying
                    ? tr('Aplicando...', 'Applying...', 'Aplicando...')
                    : tr(
                        'Aplicar ${_selected.length} correção(ões) revisada(s)',
                        'Apply ${_selected.length} reviewed fix(es)',
                        'Aplicar ${_selected.length} corrección(es) revisada(s)',
                      ),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr(
                      '$_appliedCount correção(ões) aplicada(s) na origem. '
                          'Rode o analyze de novo para confirmar.',
                      '$_appliedCount fix(es) applied at the source. '
                          'Run analyze again to confirm.',
                      '$_appliedCount corrección(es) aplicada(s) en el origen. '
                          'Ejecuta analyze de nuevo para confirmar.',
                    ),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                if (widget.onReanalyze != null)
                  OutlinedButton.icon(
                    key: const ValueKey('warning_hunter_reanalyze_button'),
                    onPressed: widget.onReanalyze,
                    icon: const Icon(Icons.fact_check_rounded, size: 14),
                    label: Text(tr('Analisar de novo', 'Analyze again',
                        'Analizar de nuevo')),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
