import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../services/live_log_capture_service.dart';

/// Resumão ao vivo dos warnings/erros capturados enquanto o app roda.
///
/// Cada item mostra severidade, título, contagem, primeira ocorrência e,
/// quando o explicador/caçadora reconhecem o padrão, o caminho da solução
/// dentro do FLRD (explicação e correção segura quando houver).
class LiveLogSummaryCard extends ConsumerWidget {
  const LiveLogSummaryCard({
    super.key,
    required this.issues,
    this.onExplain,
    this.onHunt,
    this.onClear,
  });

  final List<LiveLogIssue> issues;
  final void Function(LiveLogIssue issue)? onExplain;
  final void Function(LiveLogIssue issue)? onHunt;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider);
    if (issues.isEmpty) return const SizedBox.shrink();
    final total = issues.fold<int>(0, (sum, i) => sum + i.count);
    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.radar, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(
                      'Captura ao vivo: ${issues.length} tipo(s), '
                          '$total ocorrência(s)',
                      'Live capture: ${issues.length} type(s), '
                          '$total occurrence(s)',
                      'Captura en vivo: ${issues.length} tipo(s), '
                          '$total ocurrencia(s)',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (onClear != null)
                  IconButton(
                    icon: const Icon(Icons.clear_all, size: 18),
                    tooltip: tr(
                        'Limpar captura', 'Clear capture', 'Limpiar captura'),
                    onPressed: onClear,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Bounded height: the terminal panel is fixed-height, an
            // unbounded issue list overflowed it when a diagnostic
            // card was also visible.
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 132),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final issue in issues) _issueTile(context, issue),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _issueTile(BuildContext context, LiveLogIssue issue) {
    final isError = issue.severity == LiveLogSeverity.erro;
    final color = isError ? Colors.red : Colors.amber.shade700;
    final first = issue.firstSeenAt;
    final hh = first.hour.toString().padLeft(2, '0');
    final mm = first.minute.toString().padLeft(2, '0');
    final ss = first.second.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(isError ? Icons.error : Icons.warning, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${issue.titulo}  ×${issue.count}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  tr(
                    'Primeira vez às $hh:$mm:$ss'
                        '${issue.explanation != null ? ' • explicação disponível' : ''}'
                        '${issue.hunted.isNotEmpty ? ' • caçadora reconheceu' : ''}',
                    'First seen at $hh:$mm:$ss'
                        '${issue.explanation != null ? ' • explanation available' : ''}'
                        '${issue.hunted.isNotEmpty ? ' • hunter recognized it' : ''}',
                    'Primera vez a las $hh:$mm:$ss'
                        '${issue.explanation != null ? ' • explicación disponible' : ''}'
                        '${issue.hunted.isNotEmpty ? ' • el cazador lo reconoció' : ''}',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (issue.explanation != null && onExplain != null)
            TextButton(
              onPressed: () => onExplain!(issue),
              child: Text(tr('Explicar', 'Explain', 'Explicar')),
            ),
          if (issue.hunted.isNotEmpty && onHunt != null)
            TextButton(
              onPressed: () => onHunt!(issue),
              child: Text(tr('Corrigir', 'Fix', 'Corregir')),
            ),
        ],
      ),
    );
  }
}
