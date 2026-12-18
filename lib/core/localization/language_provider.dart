import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_strings.dart';

class LanguageNotifier extends StateNotifier<AppLanguage> {
  // Começa no idioma global atual (inglês por padrão no app);
  // não força inglês para não desfazer uma seleção já feita.
  LanguageNotifier() : super(AppStrings.current);

  void setLanguage(AppLanguage language) {
    if (mounted) {
      AppStrings.current = language;
      state = language;
    }
  }
}

final appLanguageProvider =
    StateNotifierProvider<LanguageNotifier, AppLanguage>((ref) {
      return LanguageNotifier();
    });

final appStringsProvider = Provider<AppStrings>((ref) {
  final lang = ref.watch(appLanguageProvider);
  return AppStrings(lang);
});
