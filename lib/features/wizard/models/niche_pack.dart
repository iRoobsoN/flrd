import 'package:flutter/material.dart';

import '../../../core/localization/app_strings.dart';
import 'niche_pack_catalog.dart';

/// Security / tenancy mode for generated Cloud Firestore Security Rules.
enum FirebaseAuthMode {
  demoSingleTenant(id: 'demo_single_tenant'),
  productionMultiTenant(id: 'production_multi_tenant');

  final String id;

  const FirebaseAuthMode({required this.id});

  String get label => switch (this) {
        FirebaseAuthMode.demoSingleTenant => tr(
            'MVP / Demo Single-Tenant',
            'MVP / Demo Single-Tenant',
            'MVP / Demo Single-Tenant',
          ),
        FirebaseAuthMode.productionMultiTenant => tr(
            'Produção Multi-Tenant (Auth)',
            'Production Multi-Tenant (Auth)',
            'Producción Multi-Tenant (Auth)',
          ),
      };

  String get description => switch (this) {
        FirebaseAuthMode.demoSingleTenant => tr(
            'Sync imediato APK <-> Web escopado ao tenantId sem tela de login obrigatória.',
            'Instant APK <-> Web sync scoped to tenantId without a mandatory login screen.',
            'Sincronización inmediata APK <-> Web acotada al tenantId sin pantalla de inicio de sesión obligatoria.',
          ),
        FirebaseAuthMode.productionMultiTenant => tr(
            'Exige Firebase Auth com custom claim tenantId e separa public_slots / booking_requests (LGPD).',
            'Requires Firebase Auth with tenantId custom claim and separates public_slots / booking_requests (LGPD).',
            'Requiere Firebase Auth con custom claim tenantId y separa public_slots / booking_requests (LGPD).',
          ),
      };

  static FirebaseAuthMode fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == 'production_multi_tenant' ||
        normalized == 'production' ||
        normalized == 'prod') {
      return FirebaseAuthMode.productionMultiTenant;
    }
    return FirebaseAuthMode.demoSingleTenant;
  }
}

/// First-class SaaS tenancy level shown in the FLRD Wizard.
enum TenancyModel {
  localOffline(id: 'local_offline'),
  singleTenant(id: 'single_tenant'),
  multiTenantSaas(id: 'multi_tenant_saas');

  final String id;

  const TenancyModel({required this.id});

  String get label => switch (this) {
        TenancyModel.localOffline => tr(
            '1. Local / Offline',
            '1. Local / Offline',
            '1. Local / Offline',
          ),
        TenancyModel.singleTenant => tr(
            '2. Single-Tenant (1 Empresa)',
            '2. Single-Tenant (1 Business)',
            '2. Single-Tenant (1 Empresa)',
          ),
        TenancyModel.multiTenantSaas => tr(
            '3. Multi-Tenant SaaS (Várias Empresas)',
            '3. Multi-Tenant SaaS (Multiple Businesses)',
            '3. Multi-Tenant SaaS (Múltiples Empresas)',
          ),
      };

  String get shortLabel => switch (this) {
        TenancyModel.localOffline => tr(
            'Offline Local',
            'Local Offline',
            'Offline Local',
          ),
        TenancyModel.singleTenant => tr(
            'Single-Tenant',
            'Single-Tenant',
            'Single-Tenant',
          ),
        TenancyModel.multiTenantSaas => tr(
            'Multi-Tenant SaaS',
            'Multi-Tenant SaaS',
            'Multi-Tenant SaaS',
          ),
      };

  String get description => switch (this) {
        TenancyModel.localOffline => tr(
            'Sem nuvem e sem login. Ideal para testar layout ou rodar 100% no aparelho.',
            'No cloud and no login. Ideal for testing layouts or running 100% on device.',
            'Sin nube y sin inicio de sesión. Ideal para probar el diseño o funcionar 100% en el dispositivo.',
          ),
        TenancyModel.singleTenant => tr(
            'App dedicado para 1 negócio no Firestore (/tenants/{tenantId}) com link público /#/agendar.',
            'Dedicated app for 1 business on Firestore (/tenants/{tenantId}) with public /#/agendar link.',
            'App dedicada para 1 negocio en Firestore (/tenants/{tenantId}) con enlace público /#/agendar.',
          ),
        TenancyModel.multiTenantSaas => tr(
            'Auth + Onboarding de empresa + Workspace Switcher + RBAC + link /#/s/{slug}/agendar + Cloud Functions + Billing.',
            'Auth + Business Onboarding + Workspace Switcher + RBAC + /#/s/{slug}/agendar link + Cloud Functions + Billing.',
            'Auth + Onboarding de empresa + Workspace Switcher + RBAC + enlace /#/s/{slug}/agendar + Cloud Functions + Facturación.',
          ),
      };

  static TenancyModel fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == 'local_offline' ||
        normalized == 'local' ||
        normalized == 'offline') {
      return TenancyModel.localOffline;
    }
    if (normalized == 'multi_tenant_saas' ||
        normalized == 'multi_tenant' ||
        normalized == 'multi' ||
        normalized == 'saas' ||
        normalized == 'prod') {
      return TenancyModel.multiTenantSaas;
    }
    return TenancyModel.singleTenant;
  }
}

/// Initial seed data strategy (completely separated from `minimalScaffold`!).
enum SeedMode {
  richDemo(id: 'rich_demo'),
  catalogOnly(id: 'catalog_only'),
  emptyWorkspace(id: 'empty_workspace');

  final String id;

  const SeedMode({required this.id});

  String get label => switch (this) {
        SeedMode.richDemo => tr(
            'Demo Completo',
            'Full Demo',
            'Demo Completa',
          ),
        SeedMode.catalogOnly => tr(
            'Produção Limpo (só catálogo)',
            'Clean Production (catalog only)',
            'Producción Limpia (solo catálogo)',
          ),
        SeedMode.emptyWorkspace => tr(
            'Em Branco (0 registros)',
            'Blank (0 records)',
            'En Blanco (0 registros)',
          ),
      };

  String get description => switch (this) {
        SeedMode.richDemo => tr(
            'Mantém 100% das telas + catálogo, clientes, agenda e caixa fictícios para testar na hora.',
            'Keeps 100% of screens + sample catalog, customers, schedule and cash register to test right away.',
            'Mantiene el 100% de las pantallas + catálogo, clientes, agenda y caja ficticios para probar al instante.',
          ),
        SeedMode.catalogOnly => tr(
            'Mantém 100% das telas e serviços do nicho, mas zera clientes, agenda e caixa fictícios.',
            'Keeps 100% of screens and niche services, while clearing sample customers, schedule and cash register.',
            'Mantiene el 100% de las pantallas y servicios del nicho, pero limpia clientes, agenda y caja ficticios.',
          ),
        SeedMode.emptyWorkspace => tr(
            'Mantém 100% das telas, menu e Firebase, porém com catálogo, clientes e caixa totalmente vazios.',
            'Keeps 100% of screens, menu and Firebase, with completely empty catalog, customers and cash register.',
            'Mantiene el 100% de las pantallas, menú y Firebase, pero con catálogo, clientes y caja totalmente vacíos.',
          ),
      };

  static SeedMode fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == 'catalog_only' || normalized == 'catalog') {
      return SeedMode.catalogOnly;
    }
    if (normalized == 'empty_workspace' || normalized == 'empty') {
      return SeedMode.emptyWorkspace;
    }
    return SeedMode.richDemo;
  }
}

/// Payment gateway scaffold emitted inside `functions/` for Multi-Tenant SaaS.
enum BillingGateway {
  both(id: 'both'),
  asaas(id: 'asaas'),
  stripe(id: 'stripe');

  final String id;

  const BillingGateway({required this.id});

  String get label => switch (this) {
        BillingGateway.both => tr(
            'Asaas + Stripe',
            'Asaas + Stripe',
            'Asaas + Stripe',
          ),
        BillingGateway.asaas => tr(
            'Asaas (Brasil • Pix)',
            'Asaas (Brazil • Pix)',
            'Asaas (Brasil • Pix)',
          ),
        BillingGateway.stripe => tr(
            'Stripe (Global)',
            'Stripe (Global)',
            'Stripe (Global)',
          ),
      };

  String get description => switch (this) {
        BillingGateway.both => tr(
            'Interface plugável com webhooks para Asaas (Pix/Boleto BR) e Stripe (Global).',
            'Pluggable interface with webhooks for Asaas (Pix/Boleto BR) and Stripe (Global).',
            'Interfaz conectable con webhooks para Asaas (Pix/Boleto BR) y Stripe (Global).',
          ),
        BillingGateway.asaas => tr(
            'Focado em assinaturas BR com Pix, boleto e cartão via webhook Asaas.',
            'Focused on Brazil subscriptions with Pix, boleto and card via Asaas webhook.',
            'Enfocado en suscripciones de Brasil con Pix, boleto y tarjeta vía webhook de Asaas.',
          ),
        BillingGateway.stripe => tr(
            'Assinaturas recorrentes com Checkout Sessions e assinatura HMAC Stripe.',
            'Recurring subscriptions with Checkout Sessions and Stripe HMAC signature.',
            'Suscripciones recurrentes con Checkout Sessions y firma HMAC de Stripe.',
          ),
      };

  static BillingGateway fromId(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == 'asaas') return BillingGateway.asaas;
    if (normalized == 'stripe') return BillingGateway.stripe;
    return BillingGateway.both;
  }
}

/// Immutable Firebase & tenant provisioning settings for `PresetType.boutiqueService`.
@immutable
class FirebaseBlueprintConfig {
  final bool enabled;
  final String projectId;
  final String tenantId;
  final String region;
  final FirebaseAuthMode authMode;
  final bool includeCloudFunctions;
  final bool includeSuperAdmin;
  final BillingGateway billingGateway;

  const FirebaseBlueprintConfig({
    this.enabled = true,
    this.projectId = '',
    this.tenantId = '',
    this.region = 'southamerica-east1',
    this.authMode = FirebaseAuthMode.demoSingleTenant,
    this.includeCloudFunctions = true,
    this.includeSuperAdmin = true,
    this.billingGateway = BillingGateway.both,
  });

  /// Derived first-class tenancy tier keeping backward compatibility with
  /// [enabled] and [authMode].
  TenancyModel get tenancyModel {
    if (!enabled) return TenancyModel.localOffline;
    if (authMode == FirebaseAuthMode.productionMultiTenant) {
      return TenancyModel.multiTenantSaas;
    }
    return TenancyModel.singleTenant;
  }

  bool get isMultiTenantSaas => tenancyModel == TenancyModel.multiTenantSaas;

  /// Returns a new config synchronized with [model].
  FirebaseBlueprintConfig withTenancyModel(TenancyModel model) {
    switch (model) {
      case TenancyModel.localOffline:
        return copyWith(
          enabled: false,
          authMode: FirebaseAuthMode.demoSingleTenant,
        );
      case TenancyModel.singleTenant:
        return copyWith(
          enabled: true,
          authMode: FirebaseAuthMode.demoSingleTenant,
        );
      case TenancyModel.multiTenantSaas:
        return copyWith(
          enabled: true,
          authMode: FirebaseAuthMode.productionMultiTenant,
        );
    }
  }

  /// Returns a safe alphanumeric/underscore/hyphen tenant identifier.
  String resolvedTenantId(String fallbackProjectName) {
    final candidate = tenantId.trim().isNotEmpty
        ? tenantId.trim()
        : fallbackProjectName.trim();
    final sanitized = sanitizeSlug(candidate);
    return sanitized.isEmpty ? 'default_studio' : sanitized;
  }

  /// Returns a URL-safe hyphenated tenant slug for `/#/s/{slug}/agendar`.
  String resolvedTenantSlug(String fallbackProjectName) {
    return resolvedTenantId(fallbackProjectName)
        .replaceAll('_', '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  /// Returns the normalized Firebase Hosting public origin URL.
  String publicHostingUrl(String fallbackProjectName) {
    final slug = projectId.trim().isNotEmpty
        ? projectId.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9-]'), '-')
        : resolvedTenantId(fallbackProjectName).replaceAll('_', '-');
    final cleanSlug = slug.replaceAll(RegExp(r'^-+|-+$'), '');
    return 'https://${cleanSlug.isEmpty ? 'meu-negocio' : cleanSlug}.web.app';
  }

  static String sanitizeSlug(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  FirebaseBlueprintConfig copyWith({
    bool? enabled,
    String? projectId,
    String? tenantId,
    String? region,
    FirebaseAuthMode? authMode,
    bool? includeCloudFunctions,
    bool? includeSuperAdmin,
    BillingGateway? billingGateway,
  }) {
    return FirebaseBlueprintConfig(
      enabled: enabled ?? this.enabled,
      projectId: projectId ?? this.projectId,
      tenantId: tenantId ?? this.tenantId,
      region: region ?? this.region,
      authMode: authMode ?? this.authMode,
      includeCloudFunctions:
          includeCloudFunctions ?? this.includeCloudFunctions,
      includeSuperAdmin: includeSuperAdmin ?? this.includeSuperAdmin,
      billingGateway: billingGateway ?? this.billingGateway,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'projectId': projectId,
        'tenantId': tenantId,
        'region': region,
        'authMode': authMode.id,
        'tenancyModel': tenancyModel.id,
        'includeCloudFunctions': includeCloudFunctions,
        'includeSuperAdmin': includeSuperAdmin,
        'billingGateway': billingGateway.id,
      };

  factory FirebaseBlueprintConfig.fromJson(Map<String, dynamic> json) {
    return FirebaseBlueprintConfig(
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      projectId: (json['projectId'] ?? '').toString().trim(),
      tenantId: (json['tenantId'] ?? '').toString().trim(),
      region: _nonEmpty(json['region'], 'southamerica-east1'),
      authMode: FirebaseAuthMode.fromId(json['authMode']?.toString()),
      includeCloudFunctions: json['includeCloudFunctions'] is bool
          ? json['includeCloudFunctions'] as bool
          : true,
      includeSuperAdmin: json['includeSuperAdmin'] is bool
          ? json['includeSuperAdmin'] as bool
          : true,
      billingGateway: BillingGateway.fromId(json['billingGateway']?.toString()),
    );
  }
}

/// Semantic color palette driving `AppColors` in the generated Boutique Service OS app.
@immutable
class NichePalette {
  final String background;
  final String surface;
  final String surfaceWarm;
  final String border;
  final String primary;
  final String primaryDark;
  final String primarySoft;
  final String secondary;
  final String secondarySoft;
  final String accent;
  final String accentSoft;
  final String ink;
  final String muted;
  final String alert;
  final String alertSoft;

  const NichePalette({
    required this.background,
    required this.surface,
    required this.surfaceWarm,
    required this.border,
    required this.primary,
    required this.primaryDark,
    required this.primarySoft,
    required this.secondary,
    required this.secondarySoft,
    required this.accent,
    required this.accentSoft,
    required this.ink,
    required this.muted,
    required this.alert,
    required this.alertSoft,
  });

  Color get primaryColor => parseHexColor(primary, const Color(0xFF9E6B5B));
  Color get backgroundColor =>
      parseHexColor(background, const Color(0xFFFAF6F2));
  Color get inkColor => parseHexColor(ink, const Color(0xFF2B211E));

  /// Converts `#RRGGBB` into an 8-char uppercase ARGB hex literal (`FFRRGGBB`).
  static String toArgbHex(String hex, String fallback) {
    final normalized = normalizeHex(hex, fallback);
    return 'FF${normalized.substring(1)}';
  }

  /// Normalizes any `#RGB`, `#RRGGBB`, or `#AARRGGBB` string into `#RRGGBB`.
  static String normalizeHex(dynamic raw, String fallback) {
    final cleaned = (raw ?? '')
        .toString()
        .trim()
        .toUpperCase()
        .replaceAll('#', '')
        .replaceAll('0X', '');
    if (RegExp(r'^[0-9A-F]{6}$').hasMatch(cleaned)) {
      return '#$cleaned';
    }
    if (RegExp(r'^[0-9A-F]{8}$').hasMatch(cleaned)) {
      return '#${cleaned.substring(2)}';
    }
    if (RegExp(r'^[0-9A-F]{3}$').hasMatch(cleaned)) {
      final r = cleaned[0];
      final g = cleaned[1];
      final b = cleaned[2];
      return '#$r$r$g$g$b$b';
    }
    return fallback;
  }

  static Color parseHexColor(String hex, Color fallback) {
    final normalized = normalizeHex(hex, '');
    if (normalized.isEmpty) return fallback;
    final value = int.tryParse('FF${normalized.substring(1)}', radix: 16);
    return value != null ? Color(value) : fallback;
  }

  /// Computes WCAG 2.1 contrast ratio between two colors.
  static double contrastRatio(Color foreground, Color background) {
    final l1 = foreground.computeLuminance();
    final l2 = background.computeLuminance();
    final lighter = l1 > l2 ? l1 : l2;
    final darker = l1 > l2 ? l2 : l1;
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Derives a cohesive Boutique editorial palette tinted around a custom [seed]
  /// while keeping warm readable surfaces and WCAG AA+ text contrast.
  NichePalette deriveFromSeed(Color seed) {
    final hsl = HSLColor.fromColor(seed);
    final primaryHex = colorToHex(seed);
    final primaryDarkHex = colorToHex(
      hsl.withLightness((hsl.lightness * 0.68).clamp(0.16, 0.36)).toColor(),
    );
    final primarySoftHex = colorToHex(
      Color.lerp(Colors.white, seed, 0.14) ?? seed,
    );
    final bgHex = colorToHex(
      Color.lerp(const Color(0xFFFAF9F7), seed, 0.03) ??
          const Color(0xFFFAF9F7),
    );
    final surfaceWarmHex = colorToHex(
      Color.lerp(const Color(0xFFF2EFEA), seed, 0.07) ??
          const Color(0xFFF2EFEA),
    );
    final borderHex = colorToHex(
      Color.lerp(const Color(0xFFE4E0D9), seed, 0.10) ??
          const Color(0xFFE4E0D9),
    );
    final accentColor = hsl
        .withHue((hsl.hue + 38) % 360)
        .withSaturation((hsl.saturation * 0.72).clamp(0.28, 0.72))
        .withLightness(0.56)
        .toColor();
    final accentSoftHex = colorToHex(
      Color.lerp(Colors.white, accentColor, 0.18) ?? accentColor,
    );
    final secondaryColor = hsl
        .withHue((hsl.hue + 145) % 360)
        .withSaturation((hsl.saturation * 0.45).clamp(0.22, 0.55))
        .withLightness(0.36)
        .toColor();
    final secondarySoftHex = colorToHex(
      Color.lerp(Colors.white, secondaryColor, 0.14) ?? secondaryColor,
    );
    final inkColor = hsl
        .withSaturation((hsl.saturation * 0.25).clamp(0.06, 0.22))
        .withLightness(0.13)
        .toColor();

    return NichePalette(
      background: bgHex,
      surface: '#FFFFFF',
      surfaceWarm: surfaceWarmHex,
      border: borderHex,
      primary: primaryHex,
      primaryDark: primaryDarkHex,
      primarySoft: primarySoftHex,
      secondary: colorToHex(secondaryColor),
      secondarySoft: secondarySoftHex,
      accent: colorToHex(accentColor),
      accentSoft: accentSoftHex,
      ink: colorToHex(inkColor),
      muted: muted,
      alert: alert,
      alertSoft: alertSoft,
    );
  }

  static String colorToHex(Color color) {
    final argb =
        color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();
    return '#${argb.substring(2)}';
  }

  Map<String, dynamic> toJson() => {
        'background': background,
        'surface': surface,
        'surfaceWarm': surfaceWarm,
        'border': border,
        'primary': primary,
        'primaryDark': primaryDark,
        'primarySoft': primarySoft,
        'secondary': secondary,
        'secondarySoft': secondarySoft,
        'accent': accent,
        'accentSoft': accentSoft,
        'ink': ink,
        'muted': muted,
        'alert': alert,
        'alertSoft': alertSoft,
      };

  factory NichePalette.fromJson(
    Map<String, dynamic> json, {
    required NichePalette fallback,
  }) {
    return NichePalette(
      background: normalizeHex(json['background'], fallback.background),
      surface: normalizeHex(json['surface'], fallback.surface),
      surfaceWarm: normalizeHex(json['surfaceWarm'], fallback.surfaceWarm),
      border: normalizeHex(json['border'], fallback.border),
      primary: normalizeHex(json['primary'], fallback.primary),
      primaryDark: normalizeHex(json['primaryDark'], fallback.primaryDark),
      primarySoft: normalizeHex(json['primarySoft'], fallback.primarySoft),
      secondary: normalizeHex(json['secondary'], fallback.secondary),
      secondarySoft:
          normalizeHex(json['secondarySoft'], fallback.secondarySoft),
      accent: normalizeHex(json['accent'], fallback.accent),
      accentSoft: normalizeHex(json['accentSoft'], fallback.accentSoft),
      ink: normalizeHex(json['ink'], fallback.ink),
      muted: normalizeHex(json['muted'], fallback.muted),
      alert: normalizeHex(json['alert'], fallback.alert),
      alertSoft: normalizeHex(json['alertSoft'], fallback.alertSoft),
    );
  }
}

/// Branding defaults for a whitelabel niche pack.
@immutable
class NicheBranding {
  final String defaultBusinessName;
  final String defaultOwnerName;
  final String defaultAssistantName;
  final String brandIcon;
  final String displayFont;
  final String bodyFont;
  final NichePalette palette;

  const NicheBranding({
    required this.defaultBusinessName,
    required this.defaultOwnerName,
    required this.defaultAssistantName,
    required this.brandIcon,
    this.displayFont = 'Playfair Display',
    this.bodyFont = 'Plus Jakarta Sans',
    required this.palette,
  });

  /// Resolves known material icon identifiers into compile-time constant [IconData].
  static const Map<String, IconData> supportedIcons = {
    'spa_outlined': Icons.spa_outlined,
    'content_cut_rounded': Icons.content_cut_rounded,
    'medical_services_outlined': Icons.medical_services_outlined,
    'pets_rounded': Icons.pets_rounded,
    'fitness_center_rounded': Icons.fitness_center_rounded,
    'psychology_outlined': Icons.psychology_outlined,
    'brush_rounded': Icons.brush_rounded,
    'storefront_rounded': Icons.storefront_rounded,
    'auto_awesome_rounded': Icons.auto_awesome_rounded,
    'build_rounded': Icons.build_rounded,
  };

  IconData get iconData =>
      supportedIcons[brandIcon] ?? Icons.storefront_rounded;

  String get safeBrandIconCode =>
      supportedIcons.containsKey(brandIcon) ? brandIcon : 'storefront_rounded';

  NicheBranding copyWith({
    String? defaultBusinessName,
    String? defaultOwnerName,
    String? defaultAssistantName,
    String? brandIcon,
    String? displayFont,
    String? bodyFont,
    NichePalette? palette,
  }) {
    return NicheBranding(
      defaultBusinessName: defaultBusinessName ?? this.defaultBusinessName,
      defaultOwnerName: defaultOwnerName ?? this.defaultOwnerName,
      defaultAssistantName: defaultAssistantName ?? this.defaultAssistantName,
      brandIcon: brandIcon ?? this.brandIcon,
      displayFont: displayFont ?? this.displayFont,
      bodyFont: bodyFont ?? this.bodyFont,
      palette: palette ?? this.palette,
    );
  }

  Map<String, dynamic> toJson() => {
        'defaultBusinessName': defaultBusinessName,
        'defaultOwnerName': defaultOwnerName,
        'defaultAssistantName': defaultAssistantName,
        'brandIcon': safeBrandIconCode,
        'displayFont': displayFont,
        'bodyFont': bodyFont,
        'palette': palette.toJson(),
      };

  factory NicheBranding.fromJson(
    Map<String, dynamic> json, {
    required NicheBranding fallback,
  }) {
    final rawIcon = (json['brandIcon'] ?? '').toString().trim();
    final safeIcon =
        supportedIcons.containsKey(rawIcon) ? rawIcon : fallback.brandIcon;
    final rawPalette = json['palette'];
    final palette = rawPalette is Map<String, dynamic>
        ? NichePalette.fromJson(rawPalette, fallback: fallback.palette)
        : (rawPalette is Map
            ? NichePalette.fromJson(
                Map<String, dynamic>.from(rawPalette),
                fallback: fallback.palette,
              )
            : fallback.palette);
    return NicheBranding(
      defaultBusinessName:
          _nonEmpty(json['defaultBusinessName'], fallback.defaultBusinessName),
      defaultOwnerName:
          _nonEmpty(json['defaultOwnerName'], fallback.defaultOwnerName),
      defaultAssistantName: _nonEmpty(
          json['defaultAssistantName'], fallback.defaultAssistantName),
      brandIcon: safeIcon,
      displayFont: _nonEmpty(json['displayFont'], fallback.displayFont),
      bodyFont: _nonEmpty(json['bodyFont'], fallback.bodyFont),
      palette: palette,
    );
  }
}

/// Domain vocabulary that adapts every UI label, record sheet, and tab across niches.
@immutable
class NicheVocabulary {
  final String businessSingular;
  final String professionalTitle;
  final String customerSingular;
  final String customerPlural;
  final String serviceSingular;
  final String servicePlural;
  final String recordSectionTitle;
  final String profileTagLabel;
  final String profileTagDefault;
  final String criticalAlertLabel;
  final String specialFlagLabel;
  final String restrictionsLabel;
  final String publicRoute;
  final List<String> tabLabels;
  final List<String> tabIcons;

  const NicheVocabulary({
    required this.businessSingular,
    required this.professionalTitle,
    required this.customerSingular,
    required this.customerPlural,
    required this.serviceSingular,
    required this.servicePlural,
    required this.recordSectionTitle,
    required this.profileTagLabel,
    required this.profileTagDefault,
    required this.criticalAlertLabel,
    required this.specialFlagLabel,
    required this.restrictionsLabel,
    this.publicRoute = '/agendar',
    required this.tabLabels,
    required this.tabIcons,
  });

  String get normalizedPublicRoute {
    final clean = publicRoute.trim().toLowerCase().replaceAll('#', '');
    if (clean.isEmpty) return '/agendar';
    return clean.startsWith('/') ? clean : '/$clean';
  }

  Map<String, dynamic> toJson() => {
        'businessSingular': businessSingular,
        'professionalTitle': professionalTitle,
        'customerSingular': customerSingular,
        'customerPlural': customerPlural,
        'serviceSingular': serviceSingular,
        'servicePlural': servicePlural,
        'recordSectionTitle': recordSectionTitle,
        'profileTagLabel': profileTagLabel,
        'profileTagDefault': profileTagDefault,
        'criticalAlertLabel': criticalAlertLabel,
        'specialFlagLabel': specialFlagLabel,
        'restrictionsLabel': restrictionsLabel,
        'publicRoute': normalizedPublicRoute,
        'tabLabels': tabLabels,
        'tabIcons': tabIcons,
      };

  factory NicheVocabulary.fromJson(
    Map<String, dynamic> json, {
    required NicheVocabulary fallback,
  }) {
    final rawLabels = _stringList(json['tabLabels']);
    final rawIcons = _stringList(json['tabIcons']);
    return NicheVocabulary(
      businessSingular:
          _nonEmpty(json['businessSingular'], fallback.businessSingular),
      professionalTitle:
          _nonEmpty(json['professionalTitle'], fallback.professionalTitle),
      customerSingular:
          _nonEmpty(json['customerSingular'], fallback.customerSingular),
      customerPlural:
          _nonEmpty(json['customerPlural'], fallback.customerPlural),
      serviceSingular:
          _nonEmpty(json['serviceSingular'], fallback.serviceSingular),
      servicePlural: _nonEmpty(json['servicePlural'], fallback.servicePlural),
      recordSectionTitle:
          _nonEmpty(json['recordSectionTitle'], fallback.recordSectionTitle),
      profileTagLabel:
          _nonEmpty(json['profileTagLabel'], fallback.profileTagLabel),
      profileTagDefault:
          _nonEmpty(json['profileTagDefault'], fallback.profileTagDefault),
      criticalAlertLabel:
          _nonEmpty(json['criticalAlertLabel'], fallback.criticalAlertLabel),
      specialFlagLabel:
          _nonEmpty(json['specialFlagLabel'], fallback.specialFlagLabel),
      restrictionsLabel:
          _nonEmpty(json['restrictionsLabel'], fallback.restrictionsLabel),
      publicRoute: _nonEmpty(json['publicRoute'], fallback.publicRoute),
      tabLabels: rawLabels.length == 5 ? rawLabels : fallback.tabLabels,
      tabIcons: rawIcons.length == 5 ? rawIcons : fallback.tabIcons,
    );
  }
}

/// Public link, WhatsApp away message, Instagram bio, and retention copy templates.
@immutable
class NichePublicCopy {
  final String welcomeGreeting;
  final String awayWhatsappTemplate;
  final String instagramBioTemplate;
  final String returnMessageTemplate;

  const NichePublicCopy({
    required this.welcomeGreeting,
    required this.awayWhatsappTemplate,
    required this.instagramBioTemplate,
    required this.returnMessageTemplate,
  });

  Map<String, dynamic> toJson() => {
        'welcomeGreeting': welcomeGreeting,
        'awayWhatsappTemplate': awayWhatsappTemplate,
        'instagramBioTemplate': instagramBioTemplate,
        'returnMessageTemplate': returnMessageTemplate,
      };

  factory NichePublicCopy.fromJson(
    Map<String, dynamic> json, {
    required NichePublicCopy fallback,
  }) {
    return NichePublicCopy(
      welcomeGreeting:
          _nonEmpty(json['welcomeGreeting'], fallback.welcomeGreeting),
      awayWhatsappTemplate: _nonEmpty(
        json['awayWhatsappTemplate'],
        fallback.awayWhatsappTemplate,
      ),
      instagramBioTemplate: _nonEmpty(
        json['instagramBioTemplate'],
        fallback.instagramBioTemplate,
      ),
      returnMessageTemplate: _nonEmpty(
        json['returnMessageTemplate'],
        fallback.returnMessageTemplate,
      ),
    );
  }
}

/// Seed service definition used to populate `seed_data.dart`.
@immutable
class NicheSeedService {
  final String id;
  final String name;
  final double price;
  final int durationMinutes;
  final int returnCycleDays;
  final String description;
  final String restrictions;

  const NicheSeedService({
    required this.id,
    required this.name,
    required this.price,
    required this.durationMinutes,
    required this.returnCycleDays,
    required this.description,
    required this.restrictions,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'durationMinutes': durationMinutes,
        'returnCycleDays': returnCycleDays,
        'description': description,
        'restrictions': restrictions,
      };

  factory NicheSeedService.fromJson(Map<String, dynamic> json, int index) {
    final name = _nonEmpty(json['name'], 'Serviço ${index + 1}');
    final rawId = (json['id'] ?? '').toString().trim();
    final safeId = rawId.isNotEmpty
        ? FirebaseBlueprintConfig.sanitizeSlug(rawId)
        : 'srv_${index + 1}';
    final price = _parseDouble(json['price'], 120.0).clamp(0.0, 100000.0);
    final duration = _parseInt(json['durationMinutes'], 60).clamp(15, 480);
    final cycle = _parseInt(json['returnCycleDays'], 30).clamp(0, 365);
    return NicheSeedService(
      id: safeId.isEmpty ? 'srv_${index + 1}' : safeId,
      name: name,
      price: price,
      durationMinutes: duration,
      returnCycleDays: cycle,
      description: _nonEmpty(json['description'], 'Atendimento personalizado.'),
      restrictions: (json['restrictions'] ?? '').toString().trim(),
    );
  }
}

/// Seed customer definition with plausible niche alerts and last visit offset.
@immutable
class NicheSeedCustomer {
  final String id;
  final String name;
  final String phone;
  final String profileTag;
  final String criticalAlertText;
  final bool specialFlag;
  final String recordNotes;
  final int daysSinceLastVisit;
  final String lastServiceId;

  const NicheSeedCustomer({
    required this.id,
    required this.name,
    required this.phone,
    required this.profileTag,
    required this.criticalAlertText,
    required this.specialFlag,
    required this.recordNotes,
    required this.daysSinceLastVisit,
    required this.lastServiceId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'profileTag': profileTag,
        'criticalAlertText': criticalAlertText,
        'specialFlag': specialFlag,
        'recordNotes': recordNotes,
        'daysSinceLastVisit': daysSinceLastVisit,
        'lastServiceId': lastServiceId,
      };

  factory NicheSeedCustomer.fromJson(
    Map<String, dynamic> json,
    int index, {
    required String fallbackServiceId,
    required String fallbackProfileTag,
  }) {
    final rawId = (json['id'] ?? '').toString().trim();
    final safeId = rawId.isNotEmpty
        ? FirebaseBlueprintConfig.sanitizeSlug(rawId)
        : 'cli_${index + 1}';
    return NicheSeedCustomer(
      id: safeId.isEmpty ? 'cli_${index + 1}' : safeId,
      name: _nonEmpty(json['name'], 'Cliente ${index + 1}'),
      phone: _nonEmpty(json['phone'], '1199999000${index + 1}'),
      profileTag: _nonEmpty(json['profileTag'], fallbackProfileTag),
      criticalAlertText: (json['criticalAlertText'] ?? '').toString().trim(),
      specialFlag:
          json['specialFlag'] is bool ? json['specialFlag'] as bool : false,
      recordNotes: _nonEmpty(
        json['recordNotes'],
        'Cliente recorrente com ótima adesão às recomendações.',
      ),
      daysSinceLastVisit:
          _parseInt(json['daysSinceLastVisit'], 35 + index * 7).clamp(1, 365),
      lastServiceId: _nonEmpty(json['lastServiceId'], fallbackServiceId),
    );
  }
}

/// Complete whitelabel niche manifesto powering `PresetType.boutiqueService`.
@immutable
class NichePack {
  final String nicheId;
  final String nicheLabel;
  final String locale;
  final String currencySymbol;
  final NicheBranding branding;
  final NicheVocabulary vocabulary;
  final NichePublicCopy publicCopy;
  final List<NicheSeedService> seedCatalog;
  final List<NicheSeedCustomer> seedCustomers;

  const NichePack({
    required this.nicheId,
    required this.nicheLabel,
    this.locale = 'pt-BR',
    this.currencySymbol = r'R$',
    required this.branding,
    required this.vocabulary,
    required this.publicCopy,
    required this.seedCatalog,
    required this.seedCustomers,
  });

  /// Localized display label for built-in niche packs shown in the FLRD UI.
  /// Custom / AI-generated packs keep their user-supplied [nicheLabel].
  String get localizedNicheLabel => switch (nicheId) {
        'estetica' =>
          tr('Estética & Spa', 'Aesthetics & Spa', 'Estética y Spa'),
        'barbearia_premium' => tr(
            'Barbearia & Visagismo',
            'Barbershop & Grooming',
            'Barbería y Visagismo',
          ),
        'odontologia' => tr(
            'Odontologia & Clínica',
            'Dentistry & Clinic',
            'Odontología y Clínica',
          ),
        'petshop' => tr(
            'Pet Shop & Banho & Tosa',
            'Pet Shop & Grooming',
            'Tienda de Mascotas y Peluquería',
          ),
        'personal' => tr(
            'Personal & Pilates',
            'Personal Trainer & Pilates',
            'Entrenador Personal y Pilates',
          ),
        'psicologia' => tr(
            'Psicologia & Terapia',
            'Psychology & Therapy',
            'Psicología y Terapia',
          ),
        _ => nicheLabel,
      };

  /// All 6 curated built-in whitelabel niche packs.
  static const List<NichePack> builtInPacks = kBuiltInNichePacks;

  /// Default niche pack (`estetica`).
  static NichePack get defaultPack => kBuiltInNichePacks.first;

  /// Resolves a built-in pack by ID or common alias (`barbearia`, `odonto`, `pet`, etc.).
  static NichePack byId(String? rawId) {
    final key = (rawId ?? '').trim().toLowerCase();
    if (key.isEmpty) return defaultPack;
    for (final pack in builtInPacks) {
      if (pack.nicheId == key) return pack;
    }
    if (key.contains('barb')) return builtInPacks[1];
    if (key.contains('odont') || key.contains('dent') || key.contains('clin')) {
      return builtInPacks[2];
    }
    if (key.contains('pet') || key.contains('vet') || key.contains('tosa')) {
      return builtInPacks[3];
    }
    if (key.contains('person') ||
        key.contains('pilat') ||
        key.contains('fit') ||
        key.contains('trein')) {
      return builtInPacks[4];
    }
    if (key.contains('psic') || key.contains('terap')) {
      return builtInPacks[5];
    }
    return defaultPack;
  }

  /// Deterministic offline builder for any free-form niche description.
  factory NichePack.customFromPrompt(
    String nicheDescription, {
    String? businessName,
    String? ownerName,
    String? assistantName,
  }) {
    final cleanDesc = nicheDescription.trim();
    final label =
        cleanDesc.isEmpty ? 'Estúdio de Serviços' : _capitalize(cleanDesc);
    final lower = cleanDesc.toLowerCase();

    // Reuse the closest curated icon/palette when keywords match.
    var base = defaultPack;
    var icon = 'storefront_rounded';
    if (lower.contains('tatu') ||
        lower.contains('tattoo') ||
        lower.contains('pierc')) {
      base = builtInPacks[1];
      icon = 'brush_rounded';
    } else if (lower.contains('barb') ||
        lower.contains('cabel') ||
        lower.contains('sal')) {
      base = builtInPacks[1];
      icon = 'content_cut_rounded';
    } else if (lower.contains('odont') ||
        lower.contains('médic') ||
        lower.contains('medic') ||
        lower.contains('fisio') ||
        lower.contains('clínic')) {
      base = builtInPacks[2];
      icon = 'medical_services_outlined';
    } else if (lower.contains('pet') ||
        lower.contains('dog') ||
        lower.contains('tosa')) {
      base = builtInPacks[3];
      icon = 'pets_rounded';
    } else if (lower.contains('pilat') ||
        lower.contains('person') ||
        lower.contains('cross') ||
        lower.contains('yoga')) {
      base = builtInPacks[4];
      icon = 'fitness_center_rounded';
    } else if (lower.contains('psic') ||
        lower.contains('terap') ||
        lower.contains('coach')) {
      base = builtInPacks[5];
      icon = 'psychology_outlined';
    } else if (lower.contains('oficin') ||
        lower.contains('auto') ||
        lower.contains('mecân') ||
        lower.contains('estética automotiva')) {
      base = builtInPacks[4];
      icon = 'build_rounded';
    } else if (lower.contains('estét') ||
        lower.contains('spa') ||
        lower.contains('unha') ||
        lower.contains('cílio') ||
        lower.contains('sobrancelh')) {
      base = defaultPack;
      icon = 'spa_outlined';
    }

    final slug = FirebaseBlueprintConfig.sanitizeSlug(
      cleanDesc.isEmpty ? 'custom_studio' : cleanDesc,
    );
    final shortSlug = slug.length > 32 ? slug.substring(0, 32) : slug;
    final resolvedBusiness = _nonEmpty(businessName, 'Atelier $label');
    final resolvedOwner = _nonEmpty(ownerName, base.branding.defaultOwnerName);
    final resolvedAssistant =
        _nonEmpty(assistantName, base.branding.defaultAssistantName);

    return NichePack(
      nicheId: shortSlug.isEmpty ? 'custom_studio' : shortSlug,
      nicheLabel: label,
      branding: base.branding.copyWith(
        defaultBusinessName: resolvedBusiness,
        defaultOwnerName: resolvedOwner,
        defaultAssistantName: resolvedAssistant,
        brandIcon: icon,
      ),
      vocabulary: NicheVocabulary(
        businessSingular: label.toLowerCase(),
        professionalTitle: 'especialista',
        customerSingular: 'cliente',
        customerPlural: 'clientes',
        serviceSingular: 'serviço',
        servicePlural: 'serviços',
        recordSectionTitle: 'Ficha de Atendimento & Preferências',
        profileTagLabel: 'Perfil / Preferência',
        profileTagDefault: 'Padrão',
        criticalAlertLabel: 'Alertas / Restrições',
        specialFlagLabel: 'Cliente VIP / Recorrente',
        restrictionsLabel: 'Observações técnicas',
        publicRoute: '/agendar',
        tabLabels: const [
          'Meu Dia',
          'Agenda',
          'Clientes',
          'Serviços & Caixa',
          'IA & Zap',
        ],
        tabIcons: const [
          'wb_sunny',
          'calendar_month',
          'people',
          'storefront',
          'auto_awesome',
        ],
      ),
      publicCopy: const NichePublicCopy(
        welcomeGreeting: 'Olá! Bem-vindo(a) ao {businessName} ✨',
        awayWhatsappTemplate:
            'Olá! Estou em atendimento no {businessName} agora.\nVeja nossos serviços, valores e peça seu horário em poucos cliques aqui:\n{publicUrl}',
        instagramBioTemplate:
            '✨ Agende seu horário online e veja valores 👇\n{publicUrl}',
        returnMessageTemplate:
            'Olá {customerFirstName}! Aqui é {ownerName} do {businessName}. Já faz {daysAgo} do seu último {lastServiceName} ({price}). {slotHint} Vamos reservar seu próximo horário?',
      ),
      seedCatalog: [
        NicheSeedService(
          id: 'srv_assinatura',
          name: 'Atendimento Assinatura ($label)',
          price: 180.0,
          durationMinutes: 60,
          returnCycleDays: 30,
          description:
              'Sessão principal personalizada com diagnóstico completo.',
          restrictions: 'Confirmar observações e preferências na ficha.',
        ),
        const NicheSeedService(
          id: 'srv_avaliacao',
          name: 'Avaliação & Planejamento',
          price: 90.0,
          durationMinutes: 40,
          returnCycleDays: 45,
          description:
              'Mapeamento inicial, orçamento detalhado e plano de retorno.',
          restrictions: 'Chegar 10 minutos antes para cadastro.',
        ),
        const NicheSeedService(
          id: 'srv_manutencao',
          name: 'Sessão de Manutenção',
          price: 140.0,
          durationMinutes: 45,
          returnCycleDays: 21,
          description:
              'Retoque periódico para manter a durabilidade dos resultados.',
          restrictions: 'Respeitar intervalo mínimo recomendado.',
        ),
        const NicheSeedService(
          id: 'srv_premium',
          name: 'Protocolo Premium Completo',
          price: 320.0,
          durationMinutes: 90,
          returnCycleDays: 30,
          description:
              'Experiência estendida com etapas exclusivas e pós-atendimento.',
          restrictions: 'Informar sensibilidades ou alergias prévias.',
        ),
        const NicheSeedService(
          id: 'srv_express',
          name: 'Atendimento Express',
          price: 95.0,
          durationMinutes: 30,
          returnCycleDays: 15,
          description: 'Serviço ágil pensado para rotinas corridas.',
          restrictions: 'Nenhuma restrição relevante.',
        ),
        const NicheSeedService(
          id: 'srv_pacote',
          name: 'Combo Recorrência (2 etapas)',
          price: 260.0,
          durationMinutes: 75,
          returnCycleDays: 30,
          description:
              'Combinação de serviços essenciais com condição especial.',
          restrictions: 'Uso individual mediante agendamento prévio.',
        ),
      ],
      seedCustomers: const [
        NicheSeedCustomer(
          id: 'cli_camila',
          name: 'Camila Ferreira',
          phone: '11991234501',
          profileTag: 'Recorrente mensal',
          criticalAlertText: 'Sensibilidade a fragrâncias fortes',
          specialFlag: true,
          recordNotes:
              'Prefere horários no período da manhã e pagamento via Pix.',
          daysSinceLastVisit: 38,
          lastServiceId: 'srv_assinatura',
        ),
        NicheSeedCustomer(
          id: 'cli_lucas',
          name: 'Lucas Andrade',
          phone: '11991234502',
          profileTag: 'Agenda executiva',
          criticalAlertText: '',
          specialFlag: false,
          recordNotes: 'Costuma agendar no fim da tarde após 17h.',
          daysSinceLastVisit: 26,
          lastServiceId: 'srv_manutencao',
        ),
        NicheSeedCustomer(
          id: 'cli_mariana',
          name: 'Mariana Costa',
          phone: '11991234503',
          profileTag: 'VIP',
          criticalAlertText: 'Confirmar lembrete com 24h de antecedência',
          specialFlag: true,
          recordNotes: 'Adora o Protocolo Premium e indica novas clientes.',
          daysSinceLastVisit: 44,
          lastServiceId: 'srv_premium',
        ),
        NicheSeedCustomer(
          id: 'cli_gabriel',
          name: 'Gabriel Rocha',
          phone: '11991234504',
          profileTag: 'Novo cliente',
          criticalAlertText: '',
          specialFlag: false,
          recordNotes: 'Veio pelo link da bio do Instagram.',
          daysSinceLastVisit: 12,
          lastServiceId: 'srv_avaliacao',
        ),
      ],
    );
  }

  NichePack withBrandingOverrides({
    String? businessName,
    String? ownerName,
    String? assistantName,
  }) {
    return NichePack(
      nicheId: nicheId,
      nicheLabel: nicheLabel,
      locale: locale,
      currencySymbol: currencySymbol,
      branding: branding.copyWith(
        defaultBusinessName: businessName ?? branding.defaultBusinessName,
        defaultOwnerName: ownerName ?? branding.defaultOwnerName,
        defaultAssistantName: assistantName ?? branding.defaultAssistantName,
      ),
      vocabulary: vocabulary,
      publicCopy: publicCopy,
      seedCatalog: seedCatalog,
      seedCustomers: seedCustomers,
    );
  }

  Map<String, dynamic> toJson() => {
        'nicheId': nicheId,
        'nicheLabel': nicheLabel,
        'locale': locale,
        'currencySymbol': currencySymbol,
        'branding': branding.toJson(),
        'vocabulary': vocabulary.toJson(),
        'publicCopy': publicCopy.toJson(),
        'seedCatalog': seedCatalog.map((s) => s.toJson()).toList(),
        'seedCustomers': seedCustomers.map((c) => c.toJson()).toList(),
      };

  factory NichePack.fromJson(
    Map<String, dynamic> json, {
    NichePack? fallback,
  }) {
    final base = fallback ?? defaultPack;
    final rawId = FirebaseBlueprintConfig.sanitizeSlug(
      (json['nicheId'] ?? '').toString(),
    );
    final rawBranding = json['branding'];
    final branding = rawBranding is Map
        ? NicheBranding.fromJson(
            Map<String, dynamic>.from(rawBranding),
            fallback: base.branding,
          )
        : base.branding;
    final rawVocab = json['vocabulary'];
    final vocabulary = rawVocab is Map
        ? NicheVocabulary.fromJson(
            Map<String, dynamic>.from(rawVocab),
            fallback: base.vocabulary,
          )
        : base.vocabulary;
    final rawCopy = json['publicCopy'];
    final publicCopy = rawCopy is Map
        ? NichePublicCopy.fromJson(
            Map<String, dynamic>.from(rawCopy),
            fallback: base.publicCopy,
          )
        : base.publicCopy;

    final catalog = <NicheSeedService>[];
    final rawCatalog = json['seedCatalog'];
    if (rawCatalog is List) {
      for (var i = 0; i < rawCatalog.length; i++) {
        final item = rawCatalog[i];
        if (item is Map) {
          catalog.add(
            NicheSeedService.fromJson(Map<String, dynamic>.from(item), i),
          );
        }
      }
    }
    final resolvedCatalog = catalog.isNotEmpty ? catalog : base.seedCatalog;

    final customers = <NicheSeedCustomer>[];
    final rawCustomers = json['seedCustomers'];
    if (rawCustomers is List) {
      for (var i = 0; i < rawCustomers.length; i++) {
        final item = rawCustomers[i];
        if (item is Map) {
          final fallbackSrv = resolvedCatalog[i % resolvedCatalog.length].id;
          customers.add(
            NicheSeedCustomer.fromJson(
              Map<String, dynamic>.from(item),
              i,
              fallbackServiceId: fallbackSrv,
              fallbackProfileTag: vocabulary.profileTagDefault,
            ),
          );
        }
      }
    }
    final resolvedCustomers =
        customers.isNotEmpty ? customers : base.seedCustomers;

    return NichePack(
      nicheId: rawId.isNotEmpty ? rawId : base.nicheId,
      nicheLabel: _nonEmpty(json['nicheLabel'], base.nicheLabel),
      locale: _nonEmpty(json['locale'], base.locale),
      currencySymbol: _nonEmpty(json['currencySymbol'], base.currencySymbol),
      branding: branding,
      vocabulary: vocabulary,
      publicCopy: publicCopy,
      seedCatalog: List<NicheSeedService>.unmodifiable(resolvedCatalog),
      seedCustomers: List<NicheSeedCustomer>.unmodifiable(resolvedCustomers),
    );
  }
}

String _nonEmpty(dynamic raw, String fallback) {
  final text = (raw ?? '').toString().trim();
  return text.isEmpty ? fallback : text;
}

List<String> _stringList(dynamic raw) {
  if (raw is! List) return const [];
  return raw
      .map((e) => (e ?? '').toString().trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

double _parseDouble(dynamic raw, double fallback) {
  if (raw is num) return raw.toDouble();
  final parsed = double.tryParse((raw ?? '').toString().replaceAll(',', '.'));
  return parsed ?? fallback;
}

int _parseInt(dynamic raw, int fallback) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse((raw ?? '').toString()) ?? fallback;
}

String _capitalize(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}
