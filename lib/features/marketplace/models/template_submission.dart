import '../../../core/localization/app_strings.dart';

enum TemplateTier {
  microKit(minimumPriceUsd: 15.0),
  starterKit(minimumPriceUsd: 29.0),
  fullApp(minimumPriceUsd: 49.0);

  final double minimumPriceUsd;

  const TemplateTier({required this.minimumPriceUsd});

  String get label => switch (this) {
        TemplateTier.microKit => tr(
            'Micro-Módulo / Componente',
            'Micro-Module / Component',
            'Micro-Módulo / Componente',
          ),
        TemplateTier.starterKit => tr(
            'Starter Kit / MVP Base',
            'Starter Kit / Base MVP',
            'Starter Kit / MVP Base',
          ),
        TemplateTier.fullApp => tr(
            'App Completo Comercial / Corporativo',
            'Commercial / Enterprise Full App',
            'App Completa Comercial / Empresarial',
          ),
      };

  String get description => switch (this) {
        TemplateTier.microKit => tr(
            'Componentes avançados, dashboards pontuais ou widgets complexos isolados.',
            'Advanced components, focused dashboards, or standalone complex widgets.',
            'Componentes avanzados, paneles puntuales o widgets complejos aislados.',
          ),
        TemplateTier.starterKit => tr(
            'Aplicações completas com autenticação, navegação e estrutura de dados pronta.',
            'Complete applications with authentication, navigation, and ready-to-use data structure.',
            'Aplicaciones completas con autenticación, navegación y estructura de datos lista.',
          ),
        TemplateTier.fullApp => tr(
            'Sistemas robustos de nível comercial (Fintechs, Deliveries, E-commerce, Saúde).',
            'Robust commercial-grade systems (Fintechs, Delivery, E-commerce, Healthcare).',
            'Sistemas robustos de nivel comercial (Fintechs, Delivery, E-commerce, Salud).',
          ),
      };
}

class TemplateFingerprint {
  final String templateId;
  final Set<String> classDeclarations;
  final Set<String> widgetDeclarations;
  final Set<String> routePaths;
  final Set<String> relativeFilePaths;

  const TemplateFingerprint({
    required this.templateId,
    required this.classDeclarations,
    required this.widgetDeclarations,
    required this.routePaths,
    required this.relativeFilePaths,
  });

  /// Computes the Jaccard similarity index between this fingerprint and another.
  /// J(A, B) = |A ∩ B| / |A ∪ B|
  double computeSimilarity(TemplateFingerprint other) {
    final allDeclarationsA = {
      ...classDeclarations,
      ...widgetDeclarations,
      ...routePaths
    };
    final allDeclarationsB = {
      ...other.classDeclarations,
      ...other.widgetDeclarations,
      ...other.routePaths
    };

    if (allDeclarationsA.isEmpty && allDeclarationsB.isEmpty) return 1.0;
    if (allDeclarationsA.isEmpty || allDeclarationsB.isEmpty) return 0.0;

    final intersection = allDeclarationsA.intersection(allDeclarationsB).length;
    final union = allDeclarationsA.union(allDeclarationsB).length;

    return union == 0 ? 0.0 : (intersection / union);
  }
}

class SecurityAuditResult {
  final bool hasLeakedSecrets;
  final List<String> flaggedFiles;
  final List<String> findings;

  const SecurityAuditResult({
    required this.hasLeakedSecrets,
    required this.flaggedFiles,
    required this.findings,
  });

  bool get isClean => !hasLeakedSecrets && flaggedFiles.isEmpty;
}

class SubmissionValidationResult {
  final bool isValid;
  final bool priceFloorMet;
  final bool securityPassed;
  final bool originalityPassed;
  final double similarityScore;
  final String? matchedOriginalTemplateTitle;
  final List<String> errors;
  final List<String> warnings;

  const SubmissionValidationResult({
    required this.isValid,
    required this.priceFloorMet,
    required this.securityPassed,
    required this.originalityPassed,
    required this.similarityScore,
    this.matchedOriginalTemplateTitle,
    required this.errors,
    required this.warnings,
  });
}

class TemplateSubmissionData {
  final String title;
  final String authorName;
  final String githubHandle;
  final String payoutAccount; // Pix or PayPal
  final TemplateTier tier;
  final double priceUsd;
  final String description;
  final String projectPath;

  const TemplateSubmissionData({
    required this.title,
    required this.authorName,
    required this.githubHandle,
    required this.payoutAccount,
    required this.tier,
    required this.priceUsd,
    required this.description,
    required this.projectPath,
  });

  double get creatorEarningsUsd => priceUsd * 0.75;
  double get platformFeeUsd => priceUsd * 0.25;
}
