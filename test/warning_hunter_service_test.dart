import 'package:flrd/core/localization/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flrd/features/studio/services/warning_hunter_service.dart';

void main() {
  // Textos seguem o seletor de idioma; estes testes esperam pt-BR.
  setUp(() => AppStrings.current = AppLanguage.pt);
  tearDown(() => AppStrings.current = AppLanguage.en);
  const hunter = WarningHunterService();

  test('parseia warnings do flutter analyze e deduplica', () {
    final warnings = hunter.parse([
      "warning • Unused import: 'dart:math' • lib/main.dart:3:8 • unused_import",
      "warning • Unused import: 'dart:math' • lib/main.dart:3:8 • unused_import",
      "   info • Use 'const' with the constructor • lib/home.dart:10:5 • prefer_const_constructors",
      'Analyzing hero...',
      '3 issues found.',
    ]);
    expect(warnings, hasLength(2));
    expect(warnings.first.code, 'unused_import');
    expect(warnings.first.fixable, isTrue);
    expect(warnings.first.explanationPtBr, contains('remover'));
  });

  test('corrige unused_import removendo a linha, sem ignore', () {
    final warning = hunter.parse([
      "warning • Unused import • lib/main.dart:2:8 • unused_import",
    ]).single;
    final fix = hunter.proposeFix(
      warning,
      "import 'dart:io';\nimport 'dart:math';\nvoid main() {}\n",
    );
    expect(fix, isNotNull);
    expect(fix!.afterLine, isEmpty);
    expect(fix.diffPreview, contains('linha removida'));
  });

  test('corrige withOpacity para withValues(alpha:)', () {
    final warning = hunter.parse([
      "   info • 'withOpacity' is deprecated • lib/x.dart:1:20 • deprecated_member_use",
    ]).single;
    final fix = hunter.proposeFix(
      warning,
      'final c = Colors.black.withOpacity(0.55);\n',
    );
    expect(fix!.afterLine, 'final c = Colors.black.withValues(alpha: 0.55);');
  });

  test('não corrige o que não é seguro: use_build_context_synchronously', () {
    final warning = hunter.parse([
      'warning • Do not use BuildContext across async gaps • lib/x.dart:5:3 • use_build_context_synchronously',
    ]).single;
    expect(warning.fixable, isFalse);
    expect(hunter.proposeFix(warning, 'a\nb\nc\nd\nNavigator.of(context);\n'),
        isNull);
    expect(warning.explanationPtBr, contains('mounted'));
  });

  test('reconhece warning de runtime do UMP/AdMob e só explica', () {
    final warnings = hunter.parse([
      'I/flutter: Publisher misconfiguration: no form(s) configured for the input app ID',
    ]);
    expect(warnings.single.code, 'ump_sem_formulario');
    expect(warnings.single.fixable, isFalse);
  });

  test('unused_local_variable com chamada de função não é removido', () {
    final warning = hunter.parse([
      'warning • The value of the local variable x is not used • lib/x.dart:1:7 • unused_local_variable',
    ]).single;
    expect(
      hunter.proposeFix(warning, 'final x = computeExpensive();\n'),
      isNull,
    );
    final simple = hunter.proposeFix(warning, 'final x = 42;\n');
    expect(simple!.afterLine, isEmpty);
  });
}
