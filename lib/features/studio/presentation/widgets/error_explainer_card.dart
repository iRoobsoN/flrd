import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../services/error_explainer_service.dart';

/// Card do explicador de erros: mostra, no idioma ativo, o que é o erro, onde
/// está, a causa provável e como corrigir. O log cru continua no terminal,
/// abaixo do card.
class ErrorExplainerCard extends StatelessWidget {
  const ErrorExplainerCard({
    super.key,
    required this.explanation,
    this.onDismiss,
    this.onRunCommand,
    this.onApplyFix,
  });

  final ErrorExplanation explanation;
  final VoidCallback? onDismiss;

  /// Executa o comando sugerido no terminal, quando quem chama oferece.
  final void Function(String command)? onRunCommand;

  /// Aplica a correção automática (keep rules) após confirmação de quem
  /// chama. Só aparece quando a explicação tem correção segura.
  final VoidCallback? onApplyFix;

  @override
  Widget build(BuildContext context) {
    return LanguageReactiveBuilder(
      builder: (context) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    final e = explanation;
    return Container(
      key: const ValueKey('error_explainer_card'),
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.10),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.travel_explore_rounded,
                size: 15,
                color: AppColors.danger,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  e.titulo,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  e.tipo,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onDismiss != null) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onDismiss,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          _section(tr('Onde está', 'Where it is', 'Dónde está'), e.onde),
          _section(tr('Causa provável', 'Likely cause', 'Causa probable'),
              e.causaProvavel),
          _section(tr('Como corrigir', 'How to fix', 'Cómo corregir'),
              e.comoCorrigir),
          if (e.hasAutoFix && onApplyFix != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                e.keepRules.join('\n'),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  color: Colors.white70,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const ValueKey('error_explainer_apply_fix_button'),
                onPressed: onApplyFix,
                icon: const Icon(Icons.build_rounded, size: 14),
                label: Text(
                  tr(
                    'Aplicar correção',
                    'Apply fix',
                    'Aplicar solución',
                  ),
                ),
              ),
            ),
          ],
          if (e.comandoSugerido != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      e.comandoSugerido!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip:
                      tr('Copiar comando', 'Copy command', 'Copiar comando'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  onPressed: () => Clipboard.setData(
                      ClipboardData(text: e.comandoSugerido!)),
                ),
                if (onRunCommand != null)
                  FilledButton.tonal(
                    onPressed: () => onRunCommand!(e.comandoSugerido!),
                    child: Text(tr('Rodar no terminal', 'Run in terminal',
                        'Ejecutar en terminal')),
                  ),
              ],
            ),
          ],
          if (e.trechoDoLog != null) ...[
            const SizedBox(height: 6),
            Text(
              tr(
                  'Trecho do log: ${e.trechoDoLog}',
                  'Log excerpt: ${e.trechoDoLog}',
                  'Fragmento del log: ${e.trechoDoLog}'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontStyle: FontStyle.italic,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _section(String label, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 11, height: 1.35),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: body),
          ],
        ),
      ),
    );
  }
}
