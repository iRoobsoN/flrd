import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../wizard/models/project_config.dart';
import '../injectors/android_manifest_injector.dart';
import '../injectors/android_voice_channel_injector.dart';
import '../injectors/firebase_scaffold_injector.dart';
import '../injectors/pubspec_injector.dart';
import '../injectors/web_bridge_injector.dart';
import 'boutique_template_loader.dart';
import 'preset_file_helper.dart';

/// Synthesizes the complete whitelabel **Boutique Service OS** preset:
/// - 6 feature screens + `HomeShell` + 9 adaptive modals
/// - Editorial design system (`AppColors`, `AppShadows`, `AppTheme`)
/// - Offline-first `BusinessStore` + optional realtime Cloud Firestore sync
/// - Zero-AI deterministic public link `/#/agendar` with anti-spam approval
/// - Radar de Retorno ("Dinheiro na Mesa") + 1-click WhatsApp deep links
/// - Native Android Kotlin `MediaPlayer` voice channel + Web JS audio/notification bridge
/// - Hardened `firestore.rules`, `firebase.json`, `firestore.indexes.json`, and `.flrd/manifest.json`
class BoutiqueServicePreset {
  BoutiqueServicePreset._();

  static const Map<String, String> _safeTabIcons = {
    'wb_sunny': 'wb_sunny_outlined',
    'wb_sunny_outlined': 'wb_sunny_outlined',
    'calendar_month': 'calendar_month_outlined',
    'calendar_month_outlined': 'calendar_month_outlined',
    'people': 'people_outline_rounded',
    'people_outline_rounded': 'people_outline_rounded',
    'spa': 'spa_outlined',
    'spa_outlined': 'spa_outlined',
    'content_cut': 'content_cut_rounded',
    'content_cut_rounded': 'content_cut_rounded',
    'medical_services': 'medical_services_outlined',
    'medical_services_outlined': 'medical_services_outlined',
    'pets': 'pets_rounded',
    'pets_rounded': 'pets_rounded',
    'fitness_center': 'fitness_center_rounded',
    'fitness_center_rounded': 'fitness_center_rounded',
    'psychology': 'psychology_outlined',
    'psychology_outlined': 'psychology_outlined',
    'brush': 'brush_rounded',
    'brush_rounded': 'brush_rounded',
    'storefront': 'storefront_outlined',
    'storefront_outlined': 'storefront_outlined',
    'auto_awesome': 'auto_awesome_outlined',
    'auto_awesome_outlined': 'auto_awesome_outlined',
    'build': 'build_outlined',
    'build_outlined': 'build_outlined',
  };

  static const List<String> _defaultTabIcons = [
    'wb_sunny_outlined',
    'calendar_month_outlined',
    'people_outline_rounded',
    'storefront_outlined',
    'auto_awesome_outlined',
  ];

  static const List<String> _coreTemplateTargets = [
    'lib/config/niche_config.dart',
    'lib/theme/app_theme.dart',
    'lib/models/models.dart',
    'lib/utils/pt_br_format.dart',
    'lib/data/seed_data.dart',
    'lib/services/ai_assistant_service.dart',
    'lib/services/voice_player_stub.dart',
    'lib/services/voice_player_web.dart',
    'lib/services/voice_assistant_service.dart',
    'lib/services/alert_feedback_stub.dart',
    'lib/services/alert_feedback_web.dart',
    'lib/services/alert_feedback_service.dart',
    'lib/state/business_store.dart',
    'lib/state/tenant_session_store.dart',
    'lib/widgets/boutique_components.dart',
    'lib/widgets/dialogs/settings_dialog.dart',
    'lib/widgets/dialogs/share_link_dialog.dart',
    'lib/widgets/dialogs/billing_dialog.dart',
    'lib/widgets/dialogs/notification_center_dialog.dart',
    'lib/widgets/dialogs/voice_note_dialog.dart',
    'lib/widgets/dialogs/new_appointment_dialog.dart',
    'lib/widgets/dialogs/return_message_dialog.dart',
    'lib/widgets/dialogs/approval_confirmed_dialog.dart',
    'lib/widgets/dialogs/briefing_sheet.dart',
    'lib/screens/home_shell.dart',
    'lib/screens/dashboard_screen.dart',
    'lib/screens/agenda_screen.dart',
    'lib/screens/customers_screen.dart',
    'lib/screens/services_finance_screen.dart',
    'lib/screens/ai_studio_screen.dart',
    'lib/screens/public_booking_screen.dart',
    'lib/screens/saas/auth_screen.dart',
    'lib/screens/saas/tenant_onboarding_screen.dart',
    'lib/screens/saas/workspace_switcher_sheet.dart',
    'lib/screens/saas/team_members_screen.dart',
    'lib/screens/saas/billing_paywall_screen.dart',
    'lib/screens/saas/super_admin_screen.dart',
    'lib/main.dart',
    'test/app_test.dart',
  ];

  static Future<void> synthesize(
    String targetPath,
    ProjectConfig config,
  ) async {
    final niche = config.effectiveNichePack;
    final tokens = _buildTokens(config: config, niche: niche);

    // 1. Render all core decoupled `.tmpl` source & test files
    for (final relativeTarget in _coreTemplateTargets) {
      final rawTemplate = await BoutiqueTemplateLoader.load(
        '$relativeTarget.tmpl',
      );
      final rendered = BoutiqueTemplateLoader.render(rawTemplate, tokens);
      await PresetFileHelper.writeFile(
        projectRoot: targetPath,
        relativePath: relativeTarget,
        content: rendered,
      );
    }

    // 2. Render Firestore sync & Auth services (live Firebase vs offline demo stubs)
    final syncTemplatePath = config.boutiqueUsesFirebase
        ? 'lib/services/firestore_sync_service.dart.tmpl'
        : 'lib/services/firestore_sync_service.offline.dart.tmpl';
    final syncRaw = await BoutiqueTemplateLoader.load(syncTemplatePath);
    await PresetFileHelper.writeFile(
      projectRoot: targetPath,
      relativePath: 'lib/services/firestore_sync_service.dart',
      content: BoutiqueTemplateLoader.render(syncRaw, tokens),
    );

    final authTemplatePath = config.boutiqueUsesFirebaseAuth
        ? 'lib/services/tenant_auth_service.dart.tmpl'
        : 'lib/services/tenant_auth_service.offline.dart.tmpl';
    final authRaw = await BoutiqueTemplateLoader.load(authTemplatePath);
    await PresetFileHelper.writeFile(
      projectRoot: targetPath,
      relativePath: 'lib/services/tenant_auth_service.dart',
      content: BoutiqueTemplateLoader.render(authRaw, tokens),
    );

    // 3. Remove default `flutter create` counter smoke test if still referencing MyApp
    await _cleanupDefaultWidgetTest(targetPath);

    // 4. Inject Firebase config, indexes, hardened security rules & stub options
    await FirebaseScaffoldInjector.inject(
      projectRoot: targetPath,
      config: config,
    );

    // 5. Inject Android notification permissions/channel + Kotlin MediaPlayer voice bridge
    await AndroidManifestInjector.injectBoutiqueNotificationSupport(
      projectRoot: targetPath,
    );
    await AndroidVoiceChannelInjector.inject(
      projectRoot: targetPath,
      config: config,
    );

    // 6. Inject Web JS audio/notification bridge + manifest.json branding
    await WebBridgeInjector.inject(
      projectRoot: targetPath,
      config: config,
    );

    // 7. Provision offline voice assets directory and register in pubspec.yaml
    if (config.includeOfflineVoicePack) {
      await _provisionOfflineVoiceAssets(targetPath);
    }

    // 8. Emit rich `.flrd/manifest.json` so FLRD Studio & Gemini preserve boutique consistency
    await _writeFlrdManifest(
      targetPath: targetPath,
      config: config,
      niche: niche,
    );
  }

  static Map<String, String> _buildTokens({
    required ProjectConfig config,
    required NichePack niche,
  }) {
    final palette = config.effectiveBoutiquePalette;
    final vocab = niche.vocabulary;
    final copy = niche.publicCopy;
    final useGoogleFonts =
        config.resolvedPackagesToInstall.contains('google_fonts');
    final usesFirebase = config.boutiqueUsesFirebase;

    final uiImport = config.useMaterialUiPackage
        ? "import 'package:flutter/material.dart';"
        : "import 'package:flutter/material.dart';";

    final googleFontsImport = useGoogleFonts
        ? "import 'package:google_fonts/google_fonts.dart';"
        : '';

    final displayStyleBody = useGoogleFonts
        ? '''    return GoogleFonts.playfairDisplay(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );'''
        : '''    return TextStyle(
      fontFamily: 'serif',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );''';

    // Use `fontFamily` (String?) rather than `GoogleFonts.*TextTheme(...)`
    // to prevent TextTheme incompatibilities across Flutter / material_ui versions.
    final bodyFontFamilyLine = useGoogleFonts
        ? '      fontFamily: GoogleFonts.plusJakartaSans().fontFamily,\n'
        : '';

    final firebaseMainImports = usesFirebase
        ? "import 'package:firebase_core/firebase_core.dart';\n"
            "import 'firebase_options.dart';"
        : '';

    final firebaseInitBlock = usesFirebase
        ? '''  try {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (!options.apiKey.startsWith('REPLACE_WITH_')) {
      await Firebase.initializeApp(options: options);
    }
  } catch (_) {
    // Stay in silent offline-first mode if Firebase is not configured yet.
  }'''
        : '  // Running in 100% offline-first mode (Firebase disabled in FLRD wizard).';

    final googleFontsTestImport = useGoogleFonts
        ? "import 'package:google_fonts/google_fonts.dart';"
        : '';
    final googleFontsTestSetup = useGoogleFonts
        ? '    GoogleFonts.config.allowRuntimeFetching = false;'
        : '';

    final tabLabels = List<String>.generate(
      5,
      (i) => i < vocab.tabLabels.length
          ? _escapeDart(vocab.tabLabels[i])
          : 'Aba ${i + 1}',
    );
    final tabIcons = List<String>.generate(5, (i) {
      final raw = i < vocab.tabIcons.length ? vocab.tabIcons[i].trim() : '';
      return _safeTabIcons[raw] ?? _defaultTabIcons[i];
    });

    return {
      'PROJECT_NAME': _escapeDart(config.projectName),
      'TENANT_ID': _escapeDart(
          config.firebaseConfig.resolvedTenantId(config.projectName)),
      'WEB_JS_PREFIX': WebBridgeInjector.jsPrefix(config.projectName),
      'UI_IMPORT': uiImport,
      'GOOGLE_FONTS_IMPORT': googleFontsImport,
      'DISPLAY_STYLE_BODY': displayStyleBody,
      'BODY_FONT_FAMILY_LINE': bodyFontFamilyLine,
      'FIREBASE_MAIN_IMPORTS': firebaseMainImports,
      'FIREBASE_INIT_BLOCK': firebaseInitBlock,
      'GOOGLE_FONTS_TEST_IMPORT': googleFontsTestImport,
      'GOOGLE_FONTS_TEST_SETUP': googleFontsTestSetup,
      'INCLUDE_VOICE_PACK': config.includeOfflineVoicePack ? 'true' : 'false',
      'NAVIGATION_STYLE': config.navigationStyle.name,
      'ENABLE_DARK_THEME': config.enableDarkTheme ? 'true' : 'false',
      'SEED_MODE': config.seedMode.id,
      'IS_MULTI_TENANT':
          config.firebaseConfig.isMultiTenantSaas ? 'true' : 'false',
      'INCLUDE_SUPER_ADMIN': (config.firebaseConfig.isMultiTenantSaas &&
              config.firebaseConfig.includeSuperAdmin)
          ? 'true'
          : 'false',
      'TENANT_SLUG': _escapeDart(
          config.firebaseConfig.resolvedTenantSlug(config.projectName)),
      'BILLING_GATEWAY': config.firebaseConfig.billingGateway.id,
      'NICHE_ID': _escapeDart(niche.nicheId),
      'NICHE_LABEL': _escapeDart(niche.nicheLabel),
      'LOCALE': _escapeDart(niche.locale),
      'CURRENCY_SYMBOL': _escapeDart(niche.currencySymbol),
      'DEFAULT_BUSINESS_NAME': _escapeDart(niche.branding.defaultBusinessName),
      'DEFAULT_OWNER_NAME': _escapeDart(niche.branding.defaultOwnerName),
      'DEFAULT_ASSISTANT_NAME':
          _escapeDart(niche.branding.defaultAssistantName),
      'BRAND_ICON': niche.branding.safeBrandIconCode,
      'DISPLAY_FONT': _escapeDart(niche.branding.displayFont),
      'BODY_FONT': _escapeDart(niche.branding.bodyFont),
      'PALETTE_BACKGROUND':
          NichePalette.toArgbHex(palette.background, '#FAF6F2'),
      'PALETTE_SURFACE': NichePalette.toArgbHex(palette.surface, '#FFFFFF'),
      'PALETTE_SURFACE_WARM':
          NichePalette.toArgbHex(palette.surfaceWarm, '#F3ECE5'),
      'PALETTE_BORDER': NichePalette.toArgbHex(palette.border, '#E9DFD6'),
      'PALETTE_PRIMARY': NichePalette.toArgbHex(palette.primary, '#9E6B5B'),
      'PALETTE_PRIMARY_DARK':
          NichePalette.toArgbHex(palette.primaryDark, '#734A3D'),
      'PALETTE_PRIMARY_SOFT':
          NichePalette.toArgbHex(palette.primarySoft, '#F4EAE6'),
      'PALETTE_SECONDARY': NichePalette.toArgbHex(palette.secondary, '#5B7368'),
      'PALETTE_SECONDARY_SOFT':
          NichePalette.toArgbHex(palette.secondarySoft, '#EBF1EE'),
      'PALETTE_ACCENT': NichePalette.toArgbHex(palette.accent, '#C69C6D'),
      'PALETTE_ACCENT_SOFT':
          NichePalette.toArgbHex(palette.accentSoft, '#F8F0E5'),
      'PALETTE_INK': NichePalette.toArgbHex(palette.ink, '#2B211E'),
      'PALETTE_MUTED': NichePalette.toArgbHex(palette.muted, '#7B6D68'),
      'PALETTE_ALERT': NichePalette.toArgbHex(palette.alert, '#B84A4A'),
      'PALETTE_ALERT_SOFT':
          NichePalette.toArgbHex(palette.alertSoft, '#FBECEC'),
      'VOCAB_BUSINESS_SINGULAR': _escapeDart(vocab.businessSingular),
      'VOCAB_PROFESSIONAL_TITLE': _escapeDart(vocab.professionalTitle),
      'VOCAB_CUSTOMER_SINGULAR': _escapeDart(vocab.customerSingular),
      'VOCAB_CUSTOMER_PLURAL': _escapeDart(vocab.customerPlural),
      'VOCAB_SERVICE_SINGULAR': _escapeDart(vocab.serviceSingular),
      'VOCAB_SERVICE_PLURAL': _escapeDart(vocab.servicePlural),
      'VOCAB_RECORD_SECTION_TITLE': _escapeDart(vocab.recordSectionTitle),
      'VOCAB_PROFILE_TAG_LABEL': _escapeDart(vocab.profileTagLabel),
      'VOCAB_PROFILE_TAG_DEFAULT': _escapeDart(vocab.profileTagDefault),
      'VOCAB_CRITICAL_ALERT_LABEL': _escapeDart(vocab.criticalAlertLabel),
      'VOCAB_SPECIAL_FLAG_LABEL': _escapeDart(vocab.specialFlagLabel),
      'VOCAB_RESTRICTIONS_LABEL': _escapeDart(vocab.restrictionsLabel),
      'PUBLIC_ROUTE': _escapeDart(vocab.normalizedPublicRoute),
      'TAB_LABEL_0': tabLabels[0],
      'TAB_LABEL_1': tabLabels[1],
      'TAB_LABEL_2': tabLabels[2],
      'TAB_LABEL_3': tabLabels[3],
      'TAB_LABEL_4': tabLabels[4],
      'TAB_ICON_0': tabIcons[0],
      'TAB_ICON_1': tabIcons[1],
      'TAB_ICON_2': tabIcons[2],
      'TAB_ICON_3': tabIcons[3],
      'TAB_ICON_4': tabIcons[4],
      'COPY_WELCOME': _escapeDart(copy.welcomeGreeting),
      'COPY_AWAY_WHATSAPP': _escapeDart(copy.awayWhatsappTemplate),
      'COPY_INSTAGRAM_BIO': _escapeDart(copy.instagramBioTemplate),
      'COPY_RETURN_MESSAGE': _escapeDart(copy.returnMessageTemplate),
      'SEED_SERVICES_DART': _buildSeedServicesDart(niche.seedCatalog),
      'SEED_CUSTOMERS_DART': _buildSeedCustomersDart(niche.seedCustomers),
    };
  }

  static String _buildSeedServicesDart(List<NicheSeedService> catalog) {
    final buffer = StringBuffer();
    for (final s in catalog) {
      buffer.writeln('''      ServiceItem(
        id: '${_escapeDart(s.id)}',
        name: '${_escapeDart(s.name)}',
        price: ${s.price.toStringAsFixed(2)},
        durationMinutes: ${s.durationMinutes},
        returnCycleDays: ${s.returnCycleDays},
        description: '${_escapeDart(s.description)}',
        restrictions: '${_escapeDart(s.restrictions)}',
      ),''');
    }
    return buffer.toString().trimRight();
  }

  static String _buildSeedCustomersDart(List<NicheSeedCustomer> customers) {
    final buffer = StringBuffer();
    for (var i = 0; i < customers.length; i++) {
      final c = customers[i];
      final srvId = _escapeDart(c.lastServiceId);
      buffer.writeln('''      CustomerRecord(
        id: '${_escapeDart(c.id)}',
        name: '${_escapeDart(c.name)}',
        phone: '${_escapeDart(c.phone)}',
        profileTag: '${_escapeDart(c.profileTag)}',
        criticalAlertText: '${_escapeDart(c.criticalAlertText)}',
        specialFlag: ${c.specialFlag},
        recordNotes: '${_escapeDart(c.recordNotes)}',
        lastVisitDate: today.subtract(const Duration(days: ${c.daysSinceLastVisit})),
        lastServiceName: serviceAt('$srvId', $i).name,
        history: [
          ServiceLog(
            id: 'log_seed_${i + 1}',
            date: today.subtract(const Duration(days: ${c.daysSinceLastVisit})),
            serviceName: serviceAt('$srvId', $i).name,
            notes: '${_escapeDart(c.recordNotes)}',
            amountPaid: serviceAt('$srvId', $i).price,
            paymentMethod: PaymentMethod.pix,
          ),
        ],
      ),''');
    }
    return buffer.toString().trimRight();
  }

  static Future<void> _provisionOfflineVoiceAssets(String targetPath) async {
    final readme = await BoutiqueTemplateLoader.load('audio/README.md');
    await PresetFileHelper.writeFile(
      projectRoot: targetPath,
      relativePath: 'assets/audio/voice/README.md',
      content: readme,
    );

    // Copy any optional `.mp3` clips placed inside FLRD's template audio folder.
    final sourceAudioDir = Directory(
      p.normalize(
        p.join(
          Directory.current.path,
          BoutiqueTemplateLoader.assetBasePrefix,
          'audio',
        ),
      ),
    );
    if (await sourceAudioDir.exists()) {
      await for (final entity in sourceAudioDir.list(followLinks: false)) {
        if (entity is File && entity.path.toLowerCase().endsWith('.mp3')) {
          final dest = File(
            p.normalize(
              p.join(
                targetPath,
                'assets',
                'audio',
                'voice',
                p.basename(entity.path),
              ),
            ),
          );
          await dest.parent.create(recursive: true);
          await entity.copy(dest.path);
        }
      }
    }

    await PubspecInjector.injectAssets(
      projectRoot: targetPath,
      assets: const ['assets/audio/voice/'],
    );
  }

  static Future<void> _cleanupDefaultWidgetTest(String targetPath) async {
    final defaultTest =
        File(p.normalize(p.join(targetPath, 'test', 'widget_test.dart')));
    if (!await defaultTest.exists()) return;
    try {
      final content = await defaultTest.readAsString();
      if (content.contains('MyApp()') &&
          content.contains('Counter increments smoke test')) {
        await defaultTest.delete();
      }
    } on FileSystemException {
      // Non-fatal if locked or removed concurrently.
    }
  }

  static Future<void> _writeFlrdManifest({
    required String targetPath,
    required ProjectConfig config,
    required NichePack niche,
  }) async {
    final publicRoute = niche.vocabulary.normalizedPublicRoute;
    final isMultiTenant = config.firebaseConfig.isMultiTenantSaas;
    final screenNames = <String>[
      'DashboardScreen',
      'AgendaScreen',
      'CustomersScreen',
      'ServicesFinanceScreen',
      'AiStudioScreen',
      'PublicBookingScreen',
      if (isMultiTenant) ...[
        'AuthScreen',
        'TenantOnboardingScreen',
        'TeamMembersScreen',
        'BillingPaywallScreen',
        if (config.firebaseConfig.includeSuperAdmin) 'SuperAdminScreen',
      ],
    ];
    final manifest = <String, dynamic>{
      'name': config.projectName,
      'orgId': config.orgId,
      'preset': 'boutiqueService',
      'presetName': config.preset.name,
      'nicheId': niche.nicheId,
      'nicheLabel': niche.nicheLabel,
      'tenantId': config.firebaseConfig.resolvedTenantId(config.projectName),
      'tenantSlug':
          config.firebaseConfig.resolvedTenantSlug(config.projectName),
      'tenancyModel': config.firebaseConfig.tenancyModel.id,
      'seedMode': config.seedMode.id,
      'enableDarkTheme': config.enableDarkTheme,
      'useCustomSeedForBoutique': config.useCustomSeedForBoutique,
      'billingGateway': config.firebaseConfig.billingGateway.id,
      'includeCloudFunctions':
          isMultiTenant && config.firebaseConfig.includeCloudFunctions,
      'firebaseAuthMode': config.firebaseConfig.authMode.id,
      'designSystem':
          'Boutique Editorial • ${niche.branding.displayFont} + ${niche.branding.bodyFont} • ${config.enableDarkTheme ? 'Light + Dark' : 'Light'} Cards (radius 22)',
      'stateManagement': isMultiTenant
          ? 'TenantSessionStore + BusinessStore (ChangeNotifier) + SharedPreferences + Cloud Firestore Multi-Tenant'
          : 'BusinessStore (ChangeNotifier) + SharedPreferences + Cloud Firestore Realtime',
      'routingPattern': isMultiTenant
          ? 'Multi-Tenant SaaS (Auth/Onboarding + Admin HomeShell \'/\' + Public Zero-AI Booking \'/#/s/{slug}$publicRoute\')'
          : 'Dual Route (Admin HomeShell \'/\' + Public Zero-AI Booking \'/#$publicRoute\')',
      'navigationStyle': config.navigationStyle.name,
      'screenNames': screenNames,
      'aiPromptRules': [
        'Consumir sempre os tokens de AppColors, AppTheme.displayStyle() e AppShadows em lib/theme/app_theme.dart.',
        'Usar LuxuryLayout.scrollableBottomPadding(context) em telas roláveis e LuxuryLayout.fixedViewportBottomPadding(context) em telas de altura fixa dentro do HomeShell.',
        'Abrir modais sempre com showAdaptiveLuxuryModal() e LuxuryModalFrame (BottomSheet no mobile, Dialog no desktop).',
        'Usar .withValues(alpha: ...) e WidgetStateProperty; nunca usar APIs depreciadas (.withOpacity).',
        'NUNCA persistir geminiApiKey ou qualquer credencial/segredo no Cloud Firestore.',
        'Fluxos determinísticos (link público /#$publicRoute, mensagens de retorno, briefing, alertas e voz offline) devem consumir 0 créditos de IA.',
        'Toda alteração de dados deve passar pelos métodos do BusinessStore para manter cache offline e Firestore sincronizados.',
      ],
    };

    const encoder = JsonEncoder.withIndent('  ');
    await PresetFileHelper.writeFile(
      projectRoot: targetPath,
      relativePath: '.flrd/manifest.json',
      content: '${encoder.convert(manifest)}\n',
    );
  }

  static String _escapeDart(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll("'", r"\'")
        .replaceAll(r'$', r'\$')
        .replaceAll('\r\n', r'\n')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\n');
  }
}
