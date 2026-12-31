import 'package:flutter/material.dart';
import '../../wizard/models/project_config.dart';
import '../../../core/localization/app_strings.dart';

class TemplateManifestContext {
  final String designSystem;
  final String stateManagement;
  final String routingPattern;
  final List<String> screenNames;
  final String aiPromptRules;

  const TemplateManifestContext({
    required this.designSystem,
    required this.stateManagement,
    required this.routingPattern,
    required this.screenNames,
    required this.aiPromptRules,
  });
}

class MarketplaceTemplate {
  final String id;
  final String title;
  final String author;
  final String category;
  final String description;
  final double priceUsd;
  final double rating;
  final int reviewsCount;
  final int downloadsCount;
  final int screensCount;
  final PresetType preset;
  final NavigationStyle navigationStyle;
  final List<String> tags;
  final List<String> features;
  final Color accentColor;
  final IconData icon;
  final TemplateManifestContext manifest;
  final NichePack? initialNichePack;
  // Official templates stay visible but locked until direct Stripe
  // sales are ready. No price is shown while locked.
  final bool isLocked;

  const MarketplaceTemplate({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.description,
    required this.priceUsd,
    required this.rating,
    required this.reviewsCount,
    required this.downloadsCount,
    required this.screensCount,
    required this.preset,
    required this.navigationStyle,
    required this.tags,
    required this.features,
    required this.accentColor,
    required this.icon,
    required this.manifest,
    this.initialNichePack,
    this.isLocked = true,
  });

  MarketplaceTemplate copyWith({bool? isLocked, double? priceUsd}) {
    return MarketplaceTemplate(
      id: id,
      title: title,
      author: author,
      category: category,
      description: description,
      priceUsd: priceUsd ?? this.priceUsd,
      rating: rating,
      reviewsCount: reviewsCount,
      downloadsCount: downloadsCount,
      screensCount: screensCount,
      preset: preset,
      navigationStyle: navigationStyle,
      tags: tags,
      features: features,
      accentColor: accentColor,
      icon: icon,
      manifest: manifest,
      initialNichePack: initialNichePack,
      isLocked: isLocked ?? this.isLocked,
    );
  }

  bool get isFree => !isLocked && priceUsd == 0.0;

  String get formattedPrice => isLocked
      ? tr('EM BREVE', 'COMING SOON', 'PRÓXIMAMENTE')
      : isFree
          ? tr('GRÁTIS', 'FREE', 'GRATIS')
          : '\$${priceUsd.toStringAsFixed(0)} USD';

  String get localizedCategory => switch (category) {
        'Whitelabel' => tr(
            'Negócio de Serviço',
            'Service Business',
            'Negocio de Servicios',
          ),
        'Utility' => tr('Utilitário', 'Utility', 'Utilidad'),
        'SaaS' => 'SaaS',
        'Enterprise' => tr('Corporativo', 'Enterprise', 'Empresarial'),
        _ => category,
      };
}
