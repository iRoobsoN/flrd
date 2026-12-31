import 'dart:io';

import '../../../core/localization/app_strings.dart';

/// Caçadora de warnings do FLRD.
///
/// Detecta warnings/infos da saída do `flutter analyze` (e de logs de
/// debug), classifica por tipo, explica em pt-BR e — quando a correção é
/// mecânica e segura — gera a correção REAL na origem (nunca `// ignore:`).
/// Correções inseguras viram só explicação + sugestão.
///
/// Fluxo pensado para a UI: caçar → revisar o diff → aplicar → rodar o
/// analyze de novo para confirmar que o warning sumiu de verdade.
enum WarningSeverity { warning, info }

class HuntedWarning {
  const HuntedWarning({
    required this.code,
    required this.message,
    required this.filePath,
    required this.line,
    required this.column,
    required this.severity,
    required this.explanationPtBr,
    required this.fixable,
  });

  /// Código do lint (ex.: `unused_import`, `deprecated_member_use`).
  final String code;
  final String message;

  /// Caminho relativo ao projeto (ex.: `lib/main.dart`).
  final String filePath;
  final int line;
  final int column;
  final WarningSeverity severity;

  /// O que é e por que corrigir, em pt-BR simples.
  final String explanationPtBr;

  /// `true` quando a caçadora sabe corrigir com segurança.
  final bool fixable;

  String get location => '$filePath:$line:$column';
}

/// Correção proposta: diff de uma linha (antes → depois) num arquivo.
class WarningFix {
  const WarningFix({
    required this.warning,
    required this.beforeLine,
    required this.afterLine,
  });

  final HuntedWarning warning;

  /// Linha original (1-based em [HuntedWarning.line]).
  final String beforeLine;

  /// Linha corrigida; vazia significa remover a linha.
  final String afterLine;

  String get diffPreview =>
      '- ${beforeLine.trim()}\n+ ${afterLine.isEmpty ? tr('(linha removida)', '(line removed)', '(línea eliminada)') : afterLine.trim()}';
}

class WarningHuntResult {
  const WarningHuntResult({required this.warnings, required this.fixes});

  final List<HuntedWarning> warnings;
  final List<WarningFix> fixes;

  int get fixableCount => fixes.length;
  int get manualCount => warnings.length - fixes.length;

  Map<String, int> get countByCode {
    final counts = <String, int>{};
    for (final w in warnings) {
      counts[w.code] = (counts[w.code] ?? 0) + 1;
    }
    return counts;
  }
}

class WarningHunterService {
  const WarningHunterService();

  /// Linha típica do analyze:
  /// `warning • The import ... • lib/main.dart:3:8 • unused_import`
  /// `   info • Use 'const' ... • lib/x.dart:10:5 • prefer_const_constructors`
  static final _analyzeLine = RegExp(
    r'^\s*(warning|info|error)\s*•\s*(.+?)\s*•\s*(.+?):(\d+):(\d+)\s*•\s*([a-z0-9_]+)\s*$',
  );

  /// Warnings de runtime comuns no log de debug.
  static List<(RegExp, String, String)> get _runtimePatterns =>
      <(RegExp, String, String)>[
        (
          RegExp(r"'withOpacity' is deprecated"),
          'deprecated_member_use',
          tr(
            'withOpacity está depreciado: ele perde precisão de cor. '
                'A correção é trocar por withValues(alpha: ...), que faz o mesmo '
                'sem o aviso e sem mudar o visual.',
            'withOpacity is deprecated: it loses color precision. '
                'The fix is to switch to withValues(alpha: ...), which does the same '
                'without the warning and without changing the look.',
            'withOpacity está obsoleto: pierde precisión de color. '
                'La corrección es cambiarlo por withValues(alpha: ...), que hace lo mismo '
                'sin el aviso y sin cambiar la apariencia.',
          ),
        ),
        (
          RegExp(r'Publisher misconfiguration: no form\(s\) configured'),
          'ump_sem_formulario',
          tr(
            'O AdMob/UMP não tem formulário de consentimento configurado para '
                'este app. Isso se corrige no painel do AdMob (Privacidade e '
                'mensagens), não no código — por isso a caçadora só explica.',
            'AdMob/UMP has no consent form configured for '
                'this app. This is fixed in the AdMob console (Privacy and '
                'messages), not in code — so the hunter only explains it.',
            'AdMob/UMP no tiene ningún formulario de consentimiento configurado para '
                'esta app. Esto se corrige en el panel de AdMob (Privacidad y '
                'mensajes), no en el código — por eso el cazador solo lo explica.',
          ),
        ),
      ];

  static Map<String, String> get _explanations => <String, String>{
        'unused_import': tr(
          'Import que não é usado em lugar nenhum. Só pesa a compilação e '
              'confunde quem lê. Correção segura: remover a linha.',
          'Import that is not used anywhere. It only slows compilation and '
              'confuses readers. Safe fix: remove the line.',
          'Import que no se usa en ningún lugar. Solo retrasa la compilación y '
              'confunde a quien lee el código. Corrección segura: eliminar la línea.',
        ),
        'unused_local_variable': tr(
          'Variável criada e nunca lida. Pode ser resto de refatoração. '
              'A caçadora só remove quando é uma declaração simples, sem '
              'efeito colateral.',
          'Variable created and never read. It may be leftover from a refactor. '
              'The hunter only removes it when it is a simple declaration, with no '
              'side effects.',
          'Variable creada y nunca leída. Puede ser resto de una refactorización. '
              'El cazador solo la elimina cuando es una declaración simple, sin '
              'efectos secundarios.',
        ),
        'unused_field': tr(
          'Campo privado nunca lido. Remover pode afetar construtores, '
              'então a caçadora explica e deixa a decisão para você.',
          'Private field never read. Removing it may affect constructors, '
              'so the hunter explains and leaves the decision to you.',
          'Campo privado nunca leído. Eliminarlo puede afectar constructores, '
              'así que el cazador lo explica y deja la decisión en tus manos.',
        ),
        'deprecated_member_use': tr(
          'API depreciada: continua funcionando hoje, mas pode sumir numa '
              'versão futura do Flutter. Corrigir agora evita quebra depois.',
          'Deprecated API: it still works today, but may disappear in a '
              'future Flutter version. Fixing now avoids breakage later.',
          'API obsoleta: sigue funcionando hoy, pero puede desaparecer en una '
              'versión futura de Flutter. Corregirlo ahora evita fallos después.',
        ),
        'prefer_const_constructors': tr(
          'Widget/objeto que pode ser const: o Flutter reaproveita a '
              'instância e rebuilda menos. Correção segura quando o '
              'construtor é simples.',
          'Widget/object that can be const: Flutter reuses the '
              'instance and rebuilds less. Safe fix when the '
              'constructor is simple.',
          'Widget/objeto que puede ser const: Flutter reutiliza la '
              'instancia y reconstruye menos. Corrección segura cuando el '
              'constructor es simple.',
        ),
        'avoid_print': tr(
          'print em produção vaza para o log do aparelho. O certo é '
              'debugPrint (some em release) ou um logger.',
          'print in production leaks into the device log. Use '
              'debugPrint (gone in release) or a logger instead.',
          'print en producción se filtra al log del dispositivo. Lo correcto es '
              'usar debugPrint (desaparece en release) o un logger.',
        ),
        'use_build_context_synchronously': tr(
          'BuildContext usado depois de um await: a tela pode já ter '
              'fechado. Corrigir exige checar mounted, o que muda o fluxo — '
              'a caçadora só explica.',
          'BuildContext used after an await: the screen may already have '
              'closed. Fixing requires checking mounted, which changes the flow — '
              'the hunter only explains it.',
          'BuildContext usado después de un await: la pantalla puede haberse '
              'cerrado ya. Corregirlo requiere comprobar mounted, lo que cambia el flujo — '
              'el cazador solo lo explica.',
        ),
        'unnecessary_null_comparison': tr(
          'Comparação com null que nunca é verdadeira/falsa. Remover '
              'simplifica e evita esconder bug de tipagem.',
          'Null comparison that is never true/false. Removing it '
              'simplifies and avoids hiding a typing bug.',
          'Comparación con null que nunca es verdadera/falsa. Eliminarla '
              'simplifica el código y evita ocultar un error de tipado.',
        ),
        'dead_code': tr(
          'Código que nunca executa. Remover deixa o arquivo honesto, mas '
              'vale conferir se não era intenção futura.',
          'Code that never runs. Removing it keeps the file honest, but '
              'check it was not meant for future use.',
          'Código que nunca se ejecuta. Eliminarlo mantiene el archivo limpio, pero '
              'conviene comprobar que no estuviera pensado para uso futuro.',
        ),
      };

  static const _fixableCodes = {
    'unused_import',
    'deprecated_member_use',
    'prefer_const_constructors',
    'avoid_print',
    'unused_local_variable',
  };

  /// Extrai warnings de linhas de log/analyze. Linhas que não casam são
  /// ignoradas; duplicatas exatas (mesmo arquivo:linha:código) contam uma.
  List<HuntedWarning> parse(List<String> lines) {
    final seen = <String>{};
    final result = <HuntedWarning>[];
    for (final raw in lines) {
      final line = raw.trim();
      final match = _analyzeLine.firstMatch(line);
      if (match != null) {
        final severity = match.group(1) == 'warning'
            ? WarningSeverity.warning
            : WarningSeverity.info;
        final code = match.group(6)!;
        final filePath = match.group(3)!.replaceAll('\\', '/');
        final lineNo = int.parse(match.group(4)!);
        final key = '$filePath:$lineNo:$code';
        if (!seen.add(key)) continue;
        result.add(HuntedWarning(
          code: code,
          message: match.group(2)!,
          filePath: filePath,
          line: lineNo,
          column: int.parse(match.group(5)!),
          severity: severity,
          explanationPtBr: _explanations[code] ??
              tr(
                'Warning do analisador ($code). A caçadora ainda não '
                    'conhece uma correção automática segura para ele.',
                'Analyzer warning ($code). The hunter does not yet '
                    'know a safe automatic fix for it.',
                'Aviso del analizador ($code). El cazador aún no '
                    'conoce una corrección automática segura para él.',
              ),
          fixable: _fixableCodes.contains(code),
        ));
        continue;
      }
      for (final (regex, code, explanation) in _runtimePatterns) {
        if (regex.hasMatch(line)) {
          final key = 'runtime:$code';
          if (!seen.add(key)) break;
          result.add(HuntedWarning(
            code: code,
            message: line,
            filePath:
                tr('(log de debug)', '(debug log)', '(log de depuración)'),
            line: 0,
            column: 0,
            severity: WarningSeverity.warning,
            explanationPtBr: explanation,
            fixable: false,
          ));
          break;
        }
      }
    }
    return result;
  }

  /// Gera a correção de um warning a partir do conteúdo atual do arquivo.
  /// Retorna `null` quando não é seguro corrigir automaticamente.
  WarningFix? proposeFix(HuntedWarning warning, String fileContent) {
    if (!warning.fixable || warning.line < 1) return null;
    final lines = fileContent.split('\n');
    if (warning.line > lines.length) return null;
    final before = lines[warning.line - 1];
    final trimmed = before.trim();

    switch (warning.code) {
      case 'unused_import':
        if (!trimmed.startsWith('import ')) return null;
        return WarningFix(warning: warning, beforeLine: before, afterLine: '');
      case 'deprecated_member_use':
        final fixed = before.replaceAllMapped(
          RegExp(r'\.withOpacity\(([^)]+)\)'),
          (m) => '.withValues(alpha: ${m.group(1)!.trim()})',
        );
        if (fixed == before) return null;
        return WarningFix(
            warning: warning, beforeLine: before, afterLine: fixed);
      case 'prefer_const_constructors':
        // Só quando a linha tem um construtor simples sem const ainda.
        if (trimmed.contains('const ') || !trimmed.contains('(')) return null;
        final fixed = before.replaceFirstMapped(
          RegExp(r'(\breturn\s+|\bchild:\s*|\[\s*)([A-Z]\w*\()'),
          (m) => '${m.group(1)}const ${m.group(2)}',
        );
        if (fixed == before) return null;
        return WarningFix(
            warning: warning, beforeLine: before, afterLine: fixed);
      case 'avoid_print':
        if (!trimmed.contains('print(')) return null;
        return WarningFix(
          warning: warning,
          beforeLine: before,
          afterLine: before.replaceAll('print(', 'debugPrint('),
        );
      case 'unused_local_variable':
        // Declaração simples de uma linha, sem chamada de função no valor.
        final simple = RegExp(
          r'^\s*(final|var|const|int|double|bool|String)\s+\w+\s*=\s*[^()]+;\s*$',
        );
        if (!simple.hasMatch(before)) return null;
        return WarningFix(warning: warning, beforeLine: before, afterLine: '');
      default:
        return null;
    }
  }

  /// Caça completa: parse + proposta de correção lendo os arquivos do
  /// projeto. Não escreve nada — quem chama mostra o diff e confirma.
  Future<WarningHuntResult> hunt({
    required String projectPath,
    required List<String> logLines,
  }) async {
    final warnings = parse(logLines);
    final fixes = <WarningFix>[];
    final cache = <String, String?>{};
    for (final warning in warnings) {
      if (!warning.fixable) continue;
      if (!cache.containsKey(warning.filePath)) {
        final file = File('$projectPath/${warning.filePath}');
        cache[warning.filePath] =
            await file.exists() ? await file.readAsString() : null;
      }
      final content = cache[warning.filePath];
      if (content == null) continue;
      final fix = proposeFix(warning, content);
      if (fix != null) fixes.add(fix);
    }
    return WarningHuntResult(warnings: warnings, fixes: fixes);
  }

  /// Aplica as correções confirmadas. Agrupa por arquivo e aplica de baixo
  /// para cima para as linhas não deslocarem. Antes de escrever, confere
  /// que a linha atual ainda é a mesma do diff revisado; se mudou, pula.
  /// Retorna quantas correções foram aplicadas.
  Future<int> applyFixes({
    required String projectPath,
    required List<WarningFix> fixes,
  }) async {
    final byFile = <String, List<WarningFix>>{};
    for (final fix in fixes) {
      byFile.putIfAbsent(fix.warning.filePath, () => []).add(fix);
    }
    var applied = 0;
    for (final entry in byFile.entries) {
      final file = File('$projectPath/${entry.key}');
      if (!await file.exists()) continue;
      final lines = (await file.readAsString()).split('\n');
      final sorted = [...entry.value]
        ..sort((a, b) => b.warning.line.compareTo(a.warning.line));
      var changed = false;
      for (final fix in sorted) {
        final index = fix.warning.line - 1;
        if (index < 0 || index >= lines.length) continue;
        if (lines[index] != fix.beforeLine) continue;
        if (fix.afterLine.isEmpty) {
          lines.removeAt(index);
        } else {
          lines[index] = fix.afterLine;
        }
        applied++;
        changed = true;
      }
      if (changed) await file.writeAsString(lines.join('\n'));
    }
    return applied;
  }
}
