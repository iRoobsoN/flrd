import 'package:flutter_test/flutter_test.dart';
import 'package:flrd/core/localization/app_strings.dart';

void main() {
  group('tr() global segue o idioma selecionado', () {
    tearDown(() => AppStrings.current = AppLanguage.en);

    test('inglês selecionado retorna inglês', () {
      AppStrings.current = AppLanguage.en;
      expect(tr('Caçar warnings', 'Hunt warnings'), 'Hunt warnings');
    });

    test('português selecionado retorna português', () {
      AppStrings.current = AppLanguage.pt;
      expect(tr('Caçar warnings', 'Hunt warnings'), 'Caçar warnings');
    });

    test('espanhol sem tradução cai pro inglês', () {
      AppStrings.current = AppLanguage.es;
      expect(tr('Caçar warnings', 'Hunt warnings'), 'Hunt warnings');
      expect(tr('Caçar warnings', 'Hunt warnings', 'Cazar warnings'),
          'Cazar warnings');
    });
  });
}
