import 'package:flrd/core/localization/app_strings.dart';
import 'package:flrd/features/studio/services/error_explainer_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Textos seguem o seletor de idioma; estes testes esperam pt-BR.
  setUp(() => AppStrings.current = AppLanguage.pt);
  tearDown(() => AppStrings.current = AppLanguage.en);
  const explainer = ErrorExplainerService();

  test('explica plugin do Gradle não encontrado (caso Hero)', () {
    final e = explainer.explain([
      'FAILURE: Build failed with an exception.',
      "* Where: Build file 'C:\\src\\flutter\\packages\\flutter_tools\\gradle\\build.gradle.kts' line: 7",
      "* What went wrong: Plugin [id: 'org.gradle.kotlin.kotlin-dsl', version: '6.5.7'] was not found in any of the following sources:",
      'BUILD FAILED in 1m 39s',
    ]);
    expect(e, isNotNull);
    expect(e!.id, 'gradle_plugin_nao_encontrado');
    expect(e.onde, contains('org.gradle.kotlin.kotlin-dsl'));
    expect(e.comoCorrigir, contains('flutter clean'));
  });

  test('explica MissingPluginException', () {
    final e = explainer.explain([
      'MissingPluginException(No implementation found for method getAll on channel plugins.flutter.io/path_provider)',
    ]);
    expect(e?.id, 'missing_plugin_exception');
  });

  test('explica erro de compilação Dart com arquivo e linha', () {
    final e = explainer.explain([
      "lib/main.dart:42:7: Error: The method 'foo' isn't defined for the type 'Bar'.",
    ]);
    expect(e?.id, 'erro_compilacao_dart');
    expect(e!.onde, contains('linha 42'));
  });

  test('retorna null para log sem erro conhecido', () {
    expect(explainer.explain(['Launching lib/main.dart', 'Syncing files...']),
        isNull);
    expect(explainer.explain(const []), isNull);
  });
}
