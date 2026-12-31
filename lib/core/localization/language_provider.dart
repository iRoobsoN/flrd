import 'package:flutter/widgets.dart';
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

/// Rebuilds [builder] whenever [appLanguageProvider] changes if a
/// [ProviderScope] ancestor is present, and renders safely without throwing
/// when mounted standalone (such as isolated widget tests).
class LanguageReactiveBuilder extends StatelessWidget {
  const LanguageReactiveBuilder({
    super.key,
    required this.builder,
  });

  final WidgetBuilder builder;

  static bool _hasProviderScope(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasProviderScope(context)) {
      return builder(context);
    }
    return Consumer(
      builder: (context, ref, _) {
        ref.watch(appLanguageProvider);
        return builder(context);
      },
    );
  }
}
