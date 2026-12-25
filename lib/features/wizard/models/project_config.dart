import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import 'niche_pack.dart';
export 'niche_pack.dart';
export 'project_name_validator.dart';

enum NavigationStyle {
  tabs(
    title: 'Modern Tabs (Bottom Bar)',
    description:
        'Bottom navigation bar with animated floating pill indicators. Ideal for mobile-first MVPs.',
    icon: Icons.tab_rounded,
  ),
  drawer(
    title: 'Navigation Drawer & Dropdown',
    description:
        'Collapsible side drawer menu with clean hierarchy. Perfect for multi-feature utilities.',
    icon: Icons.menu_open_rounded,
  ),
  adaptiveRail(
    title: 'Adaptive Shell (Tabs + Rail)',
    description:
        'Auto-adapts: Bottom tabs on mobile screens, elegant Navigation Rail on Desktop & Tablets.',
    icon: Icons.splitscreen_rounded,
  );

  final String title;
  final String description;
  final IconData icon;

  const NavigationStyle({
    required this.title,
    required this.description,
    required this.icon,
  });

  String get ptLabel {
    switch (this) {
      case NavigationStyle.tabs:
        return 'Abas na Base (Bottom Bar)';
      case NavigationStyle.drawer:
        return 'Menu Lateral Retrátil (Drawer)';
      case NavigationStyle.adaptiveRail:
        return 'Shell Adaptativo (Celular + Desktop)';
    }
  }

  String get useCaseHint {
    switch (this) {
      case NavigationStyle.tabs:
        return tr(
          'Ideal para apps com 3 a 5 áreas principais usadas com o polegar (redes sociais, finanças, delivery).',
          'Ideal for apps with 3 to 5 main areas used with the thumb (social networks, finance, delivery).',
        );
      case NavigationStyle.drawer:
        return tr(
          'Indicado para apps com muitas seções, cadastros ou ferramentas internas.',
          'Best for apps with many sections, records or internal tools.',
        );
      case NavigationStyle.adaptiveRail:
        return tr(
          'Indicado se o app vai rodar tanto no celular quanto no Windows, Web ou tablets.',
          'Best if the app will run on phones as well as Windows, Web or tablets.',
        );
    }
  }

  /// Rótulo no idioma selecionado (equivalente localizado de [ptLabel]/[title]).
  String get localizedLabel => switch (this) {
        NavigationStyle.tabs =>
          tr('Abas na Base (Bottom Bar)', 'Modern Tabs (Bottom Bar)'),
        NavigationStyle.drawer =>
          tr('Menu Lateral Retrátil (Drawer)', 'Navigation Drawer & Dropdown'),
        NavigationStyle.adaptiveRail => tr(
            'Shell Adaptativo (Celular + Desktop)',
            'Adaptive Shell (Tabs + Rail)'),
      };

  /// Descrição no idioma selecionado (o campo const [description] é só EN).
  String get localizedDescription => switch (this) {
        NavigationStyle.tabs => tr(
            'Barra de navegação inferior com indicadores flutuantes animados. Ideal para MVPs mobile-first.',
            'Bottom navigation bar with animated floating pill indicators. Ideal for mobile-first MVPs.',
          ),
        NavigationStyle.drawer => tr(
            'Menu lateral retrátil com hierarquia limpa. Perfeito para utilitários com muitas funcionalidades.',
            'Collapsible side drawer menu with clean hierarchy. Perfect for multi-feature utilities.',
          ),
        NavigationStyle.adaptiveRail => tr(
            'Adapta-se automaticamente: abas inferiores no celular, Navigation Rail elegante no Desktop e em tablets.',
            'Auto-adapts: Bottom tabs on mobile screens, elegant Navigation Rail on Desktop & Tablets.',
          ),
      };
}

enum PresetType {
  saas(
    name: 'SaaS / Indie Hacker',
    tagline: 'Riverpod + GoRouter + Supabase + UI Moderna',
    friendlySubtitle: 'Apps Conectados na Nuvem, Login & Assinaturas',
    badgeLabel: 'Mais Popular • Nuvem & Auth',
    plainExplanation:
        'Estrutura pronta para aplicativos online com cadastro/login de usuários, banco de dados na nuvem (Supabase) e atualização reativa de telas.',
    idealFor:
        'Quem quer lançar um produto digital rápido sem precisar construir servidor próprio do zero.',
    appExamples: [
      'Delivery, loja ou marketplace local',
      'SaaS de gestão, CRM ou agendamentos',
      'Comunidade, cursos ou área de membros',
      'App por assinatura com perfil e painel online',
    ],
    generatedPackages: [
      'flutter_riverpod',
      'go_router',
      'supabase_flutter',
      'google_fonts',
    ],
    technicalHighlights: [
      'Gerenciamento reativo com Riverpod',
      'Rotas protegidas por login (Auth Guards)',
      'Integração pronta com Supabase Auth/DB',
      'Tema claro e escuro configurado',
    ],
    icon: Icons.rocket_launch_rounded,
  ),
  cleanLite(
    name: 'Clean-Lite Scalable',
    tagline: 'BLoC + Dio + GetIt + Pastas por Funcionalidade',
    friendlySubtitle: 'Apps Corporativos, Fintechs & APIs Próprias',
    badgeLabel: 'Escalável • API REST Própria',
    plainExplanation:
        'Arquitetura em camadas separadas (feature-first), cliente HTTP profissional (Dio) e BLoC. Ideal quando o app cresce em time ou consome um backend próprio.',
    idealFor:
        'Projetos médios/grandes ou empresas com API REST própria (Node, Java, Python, Go, .NET).',
    appExamples: [
      'Banco digital, fintech ou carteira Pix',
      'E-commerce ligado a sistema/API própria',
      'Portal corporativo, ERP móvel ou logística',
      'App médico, telemedicina ou atendimento',
    ],
    generatedPackages: [
      'flutter_bloc',
      'dio',
      'get_it',
      'go_router',
      'google_fonts',
    ],
    technicalHighlights: [
      'BLoC / Cubit para estados previsíveis',
      'Cliente HTTP Dio preparado para APIs',
      'Injeção de dependências com GetIt',
      'Organização limpa por funcionalidade',
    ],
    icon: Icons.layers_rounded,
  ),
  offline(
    name: 'Offline-First Utility',
    tagline: 'SQLite (sqflite) + Provider + SharedPreferences + Material 3',
    friendlySubtitle: 'Apps Locais, Rápidos & Sem Depender de Internet',
    badgeLabel: '100% Local • Zero Latência',
    plainExplanation:
        'Salva dados diretamente no aparelho em banco SQLite local e preferências nativas. Abre instantaneamente até no modo avião e sem custo de servidor.',
    idealFor:
        'Utilitários pessoais, ferramentas de produtividade e apps que precisam funcionar sem sinal.',
    appExamples: [
      'Controle de gastos ou finanças pessoais',
      'Notas, lista de compras, diário ou tarefas',
      'App de treinos, receitas, hábitos ou estudos',
      'Coletor de estoque / checklist em campo',
    ],
    generatedPackages: [
      'sqflite',
      'shared_preferences',
      'provider',
      'path',
      'go_router',
      'google_fonts',
    ],
    technicalHighlights: [
      'Banco relacional SQLite local (sqflite)',
      'Persistência simples de ajustes do usuário',
      'Estado leve com Provider',
      'Funciona integralmente offline',
    ],
    icon: Icons.wifi_off_rounded,
  ),
  boutiqueService(
    name: 'Boutique Service OS (Whitelabel)',
    tagline:
        'Firestore Realtime + Offline Cache + Link /#/agendar + IA Gestora',
    friendlySubtitle: 'Negócios de Serviço, Agendamento, Retorno & Caixa',
    badgeLabel: 'Whitelabel • Multi-Nicho',
    plainExplanation:
        'Motor whitelabel completo e auditado (6 telas + 9 modais) com estética editorial, link público determinístico /#/agendar (0 créditos IA), radar de retorno no WhatsApp, voz offline e sync Firestore.',
    idealFor:
        'Estética, barbearia, odontologia, pet shop, pilates, psicologia ou qualquer negócio de serviço recorrente.',
    appExamples: [
      'Clínica de estética, spa ou sobrancelhas',
      'Barbearia boutique & visagismo',
      'Odontologia, psicologia ou pet shop',
      'Personal trainer, pilates ou tatuagem',
    ],
    generatedPackages: [
      'http',
      'shared_preferences',
      'google_fonts',
      'url_launcher',
      'firebase_core',
      'cloud_firestore',
    ],
    technicalHighlights: [
      '6 telas + 9 modais responsivos (mobile + desktop)',
      'Link público /#/agendar com aprovação anti-spam',
      'Radar de retorno no WhatsApp + caixa completo',
      'Offline-first + Cloud Firestore realtime + zero segredos',
    ],
    icon: Icons.storefront_rounded,
  );

  final String name;
  final String tagline;
  final String friendlySubtitle;
  final String badgeLabel;
  final String plainExplanation;
  final String idealFor;
  final List<String> appExamples;
  final List<String> generatedPackages;
  final List<String> technicalHighlights;
  final IconData icon;

  const PresetType({
    required this.name,
    required this.tagline,
    required this.friendlySubtitle,
    required this.badgeLabel,
    required this.plainExplanation,
    required this.idealFor,
    required this.appExamples,
    required this.generatedPackages,
    required this.technicalHighlights,
    required this.icon,
  });

  // Versões localizadas dos rótulos/descrições exibidos no wizard.
  // Os campos const acima guardam o texto original (PT, salvo [name]);
  // tr() não pode entrar em argumento const de enum. [name] é nome
  // técnico do preset (vai pra código gerado/prompts) e não é traduzido.

  String get localizedTagline => switch (this) {
        PresetType.saas => tr(
            'Riverpod + GoRouter + Supabase + UI Moderna',
            'Riverpod + GoRouter + Supabase + Modern UI',
          ),
        PresetType.cleanLite => tr(
            'BLoC + Dio + GetIt + Pastas por Funcionalidade',
            'BLoC + Dio + GetIt + Feature-First Folders',
          ),
        PresetType.offline => tr(
            'SQLite (sqflite) + Provider + SharedPreferences + Material 3',
            'SQLite (sqflite) + Provider + SharedPreferences + Material 3',
          ),
        PresetType.boutiqueService => tr(
            'Firestore Realtime + Offline Cache + Link /#/agendar + IA Gestora',
            'Firestore Realtime + Offline Cache + /#/agendar Link + Manager AI',
          ),
      };

  String get localizedFriendlySubtitle => switch (this) {
        PresetType.saas => tr(
            'Apps Conectados na Nuvem, Login & Assinaturas',
            'Cloud-Connected Apps, Login & Subscriptions',
          ),
        PresetType.cleanLite => tr(
            'Apps Corporativos, Fintechs & APIs Próprias',
            'Corporate Apps, Fintechs & Custom APIs',
          ),
        PresetType.offline => tr(
            'Apps Locais, Rápidos & Sem Depender de Internet',
            'Local, Fast Apps That Do Not Depend on the Internet',
          ),
        PresetType.boutiqueService => tr(
            'Negócios de Serviço, Agendamento, Retorno & Caixa',
            'Service Businesses, Scheduling, Win-Back & Cash Register',
          ),
      };

  String get localizedBadgeLabel => switch (this) {
        PresetType.saas =>
          tr('Mais Popular • Nuvem & Auth', 'Most Popular • Cloud & Auth'),
        PresetType.cleanLite =>
          tr('Escalável • API REST Própria', 'Scalable • Custom REST API'),
        PresetType.offline =>
          tr('100% Local • Zero Latência', '100% Local • Zero Latency'),
        PresetType.boutiqueService =>
          tr('Whitelabel • Multi-Nicho', 'Whitelabel • Multi-Niche'),
      };

  String get localizedPlainExplanation => switch (this) {
        PresetType.saas => tr(
            'Estrutura pronta para aplicativos online com cadastro/login de usuários, banco de dados na nuvem (Supabase) e atualização reativa de telas.',
            'Ready-made structure for online apps with user sign-up/login, cloud database (Supabase) and reactive screen updates.',
          ),
        PresetType.cleanLite => tr(
            'Arquitetura em camadas separadas (feature-first), cliente HTTP profissional (Dio) e BLoC. Ideal quando o app cresce em time ou consome um backend próprio.',
            'Layered architecture (feature-first), professional HTTP client (Dio) and BLoC. Ideal when the app grows with a team or consumes a custom backend.',
          ),
        PresetType.offline => tr(
            'Salva dados diretamente no aparelho em banco SQLite local e preferências nativas. Abre instantaneamente até no modo avião e sem custo de servidor.',
            'Saves data directly on the device in a local SQLite database and native preferences. Opens instantly even in airplane mode, with no server cost.',
          ),
        PresetType.boutiqueService => tr(
            'Motor whitelabel completo e auditado (6 telas + 9 modais) com estética editorial, link público determinístico /#/agendar (0 créditos IA), radar de retorno no WhatsApp, voz offline e sync Firestore.',
            'Complete, audited whitelabel engine (6 screens + 9 modals) with editorial aesthetics, deterministic public /#/agendar link (0 AI credits), WhatsApp win-back radar, offline voice and Firestore sync.',
          ),
      };

  String get localizedIdealFor => switch (this) {
        PresetType.saas => tr(
            'Quem quer lançar um produto digital rápido sem precisar construir servidor próprio do zero.',
            'Anyone who wants to launch a digital product fast without building their own server from scratch.',
          ),
        PresetType.cleanLite => tr(
            'Projetos médios/grandes ou empresas com API REST própria (Node, Java, Python, Go, .NET).',
            'Medium/large projects or companies with their own REST API (Node, Java, Python, Go, .NET).',
          ),
        PresetType.offline => tr(
            'Utilitários pessoais, ferramentas de produtividade e apps que precisam funcionar sem sinal.',
            'Personal utilities, productivity tools and apps that need to work with no signal.',
          ),
        PresetType.boutiqueService => tr(
            'Estética, barbearia, odontologia, pet shop, pilates, psicologia ou qualquer negócio de serviço recorrente.',
            'Aesthetics, barbershop, dentistry, pet shop, pilates, psychology or any recurring service business.',
          ),
      };

  List<String> get localizedAppExamples => switch (this) {
        PresetType.saas => [
            tr('Delivery, loja ou marketplace local',
                'Delivery, store or local marketplace'),
            tr('SaaS de gestão, CRM ou agendamentos',
                'Management SaaS, CRM or scheduling'),
            tr('Comunidade, cursos ou área de membros',
                'Community, courses or members area'),
            tr('App por assinatura com perfil e painel online',
                'Subscription app with profile and online dashboard'),
          ],
        PresetType.cleanLite => [
            tr('Banco digital, fintech ou carteira Pix',
                'Digital bank, fintech or Pix wallet'),
            tr('E-commerce ligado a sistema/API própria',
                'E-commerce connected to a custom system/API'),
            tr('Portal corporativo, ERP móvel ou logística',
                'Corporate portal, mobile ERP or logistics'),
            tr('App médico, telemedicina ou atendimento',
                'Medical, telemedicine or care app'),
          ],
        PresetType.offline => [
            tr('Controle de gastos ou finanças pessoais',
                'Expense tracking or personal finance'),
            tr('Notas, lista de compras, diário ou tarefas',
                'Notes, shopping list, journal or tasks'),
            tr('App de treinos, receitas, hábitos ou estudos',
                'Workout, recipe, habit or study app'),
            tr('Coletor de estoque / checklist em campo',
                'Stock collector / field checklist'),
          ],
        PresetType.boutiqueService => [
            tr('Clínica de estética, spa ou sobrancelhas',
                'Aesthetics clinic, spa or eyebrows'),
            tr('Barbearia boutique & visagismo',
                'Boutique barbershop & visagism'),
            tr('Odontologia, psicologia ou pet shop',
                'Dentistry, psychology or pet shop'),
            tr('Personal trainer, pilates ou tatuagem',
                'Personal trainer, pilates or tattoo'),
          ],
      };

  List<String> get localizedTechnicalHighlights => switch (this) {
        PresetType.saas => [
            tr('Gerenciamento reativo com Riverpod',
                'Reactive state management with Riverpod'),
            tr('Rotas protegidas por login (Auth Guards)',
                'Login-protected routes (Auth Guards)'),
            tr('Integração pronta com Supabase Auth/DB',
                'Ready integration with Supabase Auth/DB'),
            tr('Tema claro e escuro configurado',
                'Light and dark theme configured'),
          ],
        PresetType.cleanLite => [
            tr('BLoC / Cubit para estados previsíveis',
                'BLoC / Cubit for predictable states'),
            tr('Cliente HTTP Dio preparado para APIs',
                'Dio HTTP client ready for APIs'),
            tr('Injeção de dependências com GetIt',
                'Dependency injection with GetIt'),
            tr('Organização limpa por funcionalidade',
                'Clean organization by feature'),
          ],
        PresetType.offline => [
            tr('Banco relacional SQLite local (sqflite)',
                'Local relational SQLite database (sqflite)'),
            tr('Persistência simples de ajustes do usuário',
                'Simple persistence of user settings'),
            tr('Estado leve com Provider', 'Lightweight state with Provider'),
            tr('Funciona integralmente offline', 'Works fully offline'),
          ],
        PresetType.boutiqueService => [
            tr('6 telas + 9 modais responsivos (mobile + desktop)',
                '6 screens + 9 responsive modals (mobile + desktop)'),
            tr('Link público /#/agendar com aprovação anti-spam',
                'Public /#/agendar link with anti-spam approval'),
            tr('Radar de retorno no WhatsApp + caixa completo',
                'WhatsApp win-back radar + full cash register'),
            tr('Offline-first + Cloud Firestore realtime + zero segredos',
                'Offline-first + Cloud Firestore realtime + zero secrets'),
          ],
      };
}

enum DevicePermission {
  camera(
    name: 'Camera',
    description: 'Capturing photos, video recording, or scanning QR codes.',
    androidTag: 'android.permission.CAMERA',
    iosKey: 'NSCameraUsageDescription',
    iosDefaultReason:
        'This app requires camera access to scan documents or take photos.',
    icon: Icons.camera_alt_rounded,
  ),
  location(
    name: 'Location (GPS)',
    description: 'Access precise device location in foreground.',
    androidTag: 'android.permission.ACCESS_FINE_LOCATION',
    iosKey: 'NSLocationWhenInUseUsageDescription',
    iosDefaultReason:
        'This app needs access to your location to provide personalized local services.',
    icon: Icons.location_on_rounded,
  ),
  notifications(
    name: 'Push Notifications',
    description: 'Send engagement notifications and transaction alerts.',
    androidTag: 'android.permission.POST_NOTIFICATIONS',
    iosKey: 'NSPushNotificationUsageDescription',
    iosDefaultReason:
        'We need permission to send you critical updates and reminders.',
    icon: Icons.notifications_active_rounded,
  ),
  photoLibrary(
    name: 'Photo Gallery',
    description: 'Select existing photos and media from the user device.',
    androidTag: 'android.permission.READ_MEDIA_IMAGES',
    iosKey: 'NSPhotoLibraryUsageDescription',
    iosDefaultReason:
        'This app requires access to your photo library to upload profile pictures or media.',
    icon: Icons.photo_library_rounded,
  ),
  biometrics(
    name: 'Biometrics (Face ID / Touch ID)',
    description: 'Secure authentication using hardware fingerprint or Face ID.',
    androidTag: 'android.permission.USE_BIOMETRIC',
    iosKey: 'NSFaceIDUsageDescription',
    iosDefaultReason:
        'We use Face ID / Touch ID to securely authenticate you without typing a password.',
    icon: Icons.fingerprint_rounded,
  );

  final String name;
  final String description;
  final String androidTag;
  final String iosKey;
  final String iosDefaultReason;
  final IconData icon;

  const DevicePermission({
    required this.name,
    required this.description,
    required this.androidTag,
    required this.iosKey,
    required this.iosDefaultReason,
    required this.icon,
  });

  /// Nome no idioma selecionado. O campo const [name] (EN) continua sendo
  /// usado no código gerado (PermissionService) e não muda.
  String get localizedName => switch (this) {
        DevicePermission.camera => tr('Câmera', 'Camera'),
        DevicePermission.location => tr('Localização (GPS)', 'Location (GPS)'),
        DevicePermission.notifications =>
          tr('Notificações Push', 'Push Notifications'),
        DevicePermission.photoLibrary =>
          tr('Galeria de Fotos', 'Photo Gallery'),
        DevicePermission.biometrics => tr('Biometria (Face ID / Touch ID)',
            'Biometrics (Face ID / Touch ID)'),
      };

  /// Descrição no idioma selecionado (o campo const [description] é só EN
  /// e vai para o código gerado).
  String get localizedDescription => switch (this) {
        DevicePermission.camera => tr(
            'Capturar fotos, gravar vídeo ou escanear QR codes.',
            'Capturing photos, video recording, or scanning QR codes.',
          ),
        DevicePermission.location => tr(
            'Acessar a localização precisa do aparelho em primeiro plano.',
            'Access precise device location in foreground.',
          ),
        DevicePermission.notifications => tr(
            'Enviar notificações de engajamento e alertas de transações.',
            'Send engagement notifications and transaction alerts.',
          ),
        DevicePermission.photoLibrary => tr(
            'Selecionar fotos e mídias existentes do aparelho do usuário.',
            'Select existing photos and media from the user device.',
          ),
        DevicePermission.biometrics => tr(
            'Autenticação segura com impressão digital ou Face ID.',
            'Secure authentication using hardware fingerprint or Face ID.',
          ),
      };
}

class PlannedDependency {
  final String name;
  final String originLabel;
  final String reason;
  final bool requiredByFullTemplate;
  final bool isIncluded;
  final bool isExtra;

  const PlannedDependency({
    required this.name,
    required this.originLabel,
    required this.reason,
    required this.requiredByFullTemplate,
    required this.isIncluded,
    this.isExtra = false,
  });
}

class ProjectConfig {
  final String projectName;
  final String orgId;
  final String outputPath;
  final PresetType preset;
  final NavigationStyle navigationStyle;
  final Set<DevicePermission> permissions;
  final Color seedColor;
  final bool enableDarkTheme;
  final int androidMinSdk;
  final bool enableMultiDex;
  final String iosTarget;
  final Set<String> targetPlatforms;

  /// Advanced optional overrides configured before creation.
  final Set<String> excludedPackages;
  final List<String> extraPackages;
  final bool minimalScaffold;

  /// Whitelabel Boutique Service OS options (used when [preset] == [PresetType.boutiqueService]).
  final NichePack? nichePack;
  final FirebaseBlueprintConfig firebaseConfig;
  final SeedMode seedMode;
  final bool useCustomSeedForBoutique;
  final bool includeOfflineVoicePack;
  final bool useMaterialUiPackage;

  const ProjectConfig({
    this.projectName = 'my_awesome_app',
    this.orgId = 'com.example',
    this.outputPath = '',
    this.preset = PresetType.saas,
    this.navigationStyle = NavigationStyle.tabs,
    this.permissions = const {DevicePermission.notifications},
    this.seedColor = const Color(0xFF6366F1),
    this.enableDarkTheme = true,
    this.androidMinSdk = 24,
    this.enableMultiDex = true,
    this.iosTarget = '15.0',
    this.targetPlatforms = const {'android', 'ios', 'web'},
    this.excludedPackages = const {},
    this.extraPackages = const [],
    this.minimalScaffold = false,
    this.nichePack,
    this.firebaseConfig = const FirebaseBlueprintConfig(),
    this.seedMode = SeedMode.richDemo,
    this.useCustomSeedForBoutique = false,
    this.includeOfflineVoicePack = true,
    this.useMaterialUiPackage = false,
  });

  /// Returns the selected [NichePack] or the default Estética reference pack.
  NichePack get effectiveNichePack => nichePack ?? NichePack.defaultPack;

  /// Active palette honoring custom [seedColor] when the user customized colors in Step 4.
  NichePalette get effectiveBoutiquePalette {
    final base = effectiveNichePack.branding.palette;
    return useCustomSeedForBoutique ? base.deriveFromSeed(seedColor) : base;
  }

  /// True when the Boutique preset should generate Firebase Core + Cloud Firestore imports.
  bool get boutiqueUsesFirebase =>
      firebaseConfig.enabled &&
      resolvedPackagesToInstall.contains('firebase_core') &&
      resolvedPackagesToInstall.contains('cloud_firestore');

  /// True when the Boutique preset is configured for Multi-Tenant SaaS with Firebase Auth.
  bool get boutiqueUsesFirebaseAuth =>
      boutiqueUsesFirebase &&
      firebaseConfig.isMultiTenantSaas &&
      resolvedPackagesToInstall.contains('firebase_auth');

  // Getter (não const) para os motivos acompanharem o idioma via tr().
  static Map<String, ({String reason, bool requiredByFullTemplate})>
      get _packageCatalog => {
            'flutter_riverpod': (
              reason: tr(
                  'Estado reativo e AuthNotifier nos arquivos iniciais do SaaS.',
                  'Reactive state and AuthNotifier in the SaaS starter files.'),
              requiredByFullTemplate: true,
            ),
            'go_router': (
              reason: tr(
                  'Rotas declarativas e proteção de páginas geradas em app_router.dart.',
                  'Declarative routes and page protection generated in app_router.dart.'),
              requiredByFullTemplate: true,
            ),
            'supabase_flutter': (
              reason: tr(
                  'SDK Supabase Auth/Database (opcional se preferir Firebase ou API própria).',
                  'Supabase Auth/Database SDK (optional if you prefer Firebase or a custom API).'),
              requiredByFullTemplate: false,
            ),
            'google_fonts': (
              reason: tr(
                  'Tipografia PlusJakartaSans no AppTheme (se removida, usa fonte nativa M3).',
                  'PlusJakartaSans typography in AppTheme (if removed, uses the native M3 font).'),
              requiredByFullTemplate: false,
            ),
            'flutter_bloc': (
              reason: tr(
                  'Cubits/BLoCs gerados para autenticação no preset Clean-Lite.',
                  'Cubits/BLoCs generated for authentication in the Clean-Lite preset.'),
              requiredByFullTemplate: true,
            ),
            'dio': (
              reason: tr(
                  'Cliente HTTP pré-configurado em core/network/dio_client.dart.',
                  'Pre-configured HTTP client in core/network/dio_client.dart.'),
              requiredByFullTemplate: true,
            ),
            'get_it': (
              reason: tr(
                  'Localizador de serviços / DI em core/di/injection.dart.',
                  'Service locator / DI in core/di/injection.dart.'),
              requiredByFullTemplate: true,
            ),
            'sqflite': (
              reason: tr(
                  'Banco SQLite local em core/database/database_helper.dart.',
                  'Local SQLite database in core/database/database_helper.dart.'),
              requiredByFullTemplate: true,
            ),
            'path': (
              reason: tr(
                  'Resolução segura do arquivo .db no armazenamento do aparelho.',
                  'Safe resolution of the .db file in device storage.'),
              requiredByFullTemplate: true,
            ),
            'provider': (
              reason: tr(
                  'ChangeNotifier para gerenciar lista local e tema no preset Offline.',
                  'ChangeNotifier to manage the local list and theme in the Offline preset.'),
              requiredByFullTemplate: true,
            ),
            'shared_preferences': (
              reason: tr(
                  'Cache offline-first e persistência local de preferências e API Key.',
                  'Offline-first cache and local persistence of preferences and API Key.'),
              requiredByFullTemplate: true,
            ),
            'http': (
              reason: tr(
                  'Chamadas REST para Gemini API (Assistente IA opcional no Boutique OS).',
                  'REST calls to the Gemini API (optional AI Assistant in Boutique OS).'),
              requiredByFullTemplate: true,
            ),
            'url_launcher': (
              reason: tr(
                  'Deep links 1-clique para WhatsApp (wa.me/55...) e abertura do link público.',
                  '1-click deep links to WhatsApp (wa.me/55...) and opening the public link.'),
              requiredByFullTemplate: true,
            ),
            'firebase_core': (
              reason: tr(
                  'Inicialização Firebase (opcional: desmarque para rodar 100% offline).',
                  'Firebase initialization (optional: uncheck to run 100% offline).'),
              requiredByFullTemplate: false,
            ),
            'cloud_firestore': (
              reason: tr(
                  'Sync em tempo real multi-dispositivo APK <-> Web (opcional).',
                  'Real-time multi-device sync APK <-> Web (optional).'),
              requiredByFullTemplate: false,
            ),
            'firebase_auth': (
              reason: tr(
                  'Login, cadastro e Custom Claims tenantId/role no modo Multi-Tenant SaaS.',
                  'Login, sign-up and tenantId/role Custom Claims in Multi-Tenant SaaS mode.'),
              requiredByFullTemplate: false,
            ),
            'material_ui': (
              reason: tr(
                  'Pacote Material UI separado (apenas para Flutter SDK >= 3.50).',
                  'Separate Material UI package (only for Flutter SDK >= 3.50).'),
              requiredByFullTemplate: false,
            ),
            'permission_handler': (
              reason: tr(
                  'Wrapper PermissionService em Dart (AndroidManifest e Info.plist continuam injetados).',
                  'Dart PermissionService wrapper (AndroidManifest and Info.plist are still injected).'),
              requiredByFullTemplate: false,
            ),
          };

  /// Complete list of dependencies planned for `pubspec.yaml`, annotated with
  /// their origin, role, and whether the user opted to include/exclude each one.
  List<PlannedDependency> get plannedDependencies {
    final baseNames = switch (preset) {
      PresetType.saas => [
          'go_router',
          'google_fonts',
          'flutter_riverpod',
          'supabase_flutter',
        ],
      PresetType.cleanLite => [
          'go_router',
          'google_fonts',
          'flutter_bloc',
          'dio',
          'get_it',
        ],
      PresetType.offline => [
          'go_router',
          'google_fonts',
          'sqflite',
          'path',
          'provider',
          'shared_preferences',
        ],
      PresetType.boutiqueService => [
          'http',
          'shared_preferences',
          'google_fonts',
          'url_launcher',
          if (firebaseConfig.enabled) ...[
            'firebase_core',
            'cloud_firestore',
            if (firebaseConfig.isMultiTenantSaas) 'firebase_auth',
          ],
          if (useMaterialUiPackage) 'material_ui',
        ],
    };

    final seen = <String>{};
    final items = <PlannedDependency>[];

    void addEntry(String name, String originLabel, {bool isExtra = false}) {
      if (!seen.add(name)) return;
      final meta = _packageCatalog[name];
      items.add(
        PlannedDependency(
          name: name,
          originLabel: originLabel,
          reason: meta?.reason ??
              tr('Dependência adicional solicitada manualmente antes da criação.',
                  'Additional dependency requested manually before creation.'),
          requiredByFullTemplate: meta?.requiredByFullTemplate ?? false,
          isIncluded: isExtra || !excludedPackages.contains(name),
          isExtra: isExtra,
        ),
      );
    }

    for (final pkg in baseNames) {
      addEntry(pkg, tr('Preset ${preset.name}', 'Preset ${preset.name}'));
    }
    if (permissions.isNotEmpty) {
      addEntry(
          'permission_handler', tr('Permissões Nativas', 'Native Permissions'));
    }
    for (final extra in extraPackages) {
      final clean = extra.trim().toLowerCase();
      if (clean.isNotEmpty) {
        addEntry(clean, tr('Extra Avançada', 'Advanced Extra'), isExtra: true);
      }
    }
    return items;
  }

  /// Final ordered list of external packages that `ProjectGenerator` will install.
  List<String> get resolvedPackagesToInstall => plannedDependencies
      .where((dep) => dep.isIncluded)
      .map((dep) => dep.name)
      .toList();

  /// Packages actually installed by `ProjectGenerator`. In explicit blank
  /// [minimalScaffold] mode, drops unused domain dependencies unless added manually.
  List<String> get resolvedPackagesForGenerator {
    if (!minimalScaffold) return resolvedPackagesToInstall;
    final kept = <String>[];
    for (final dep in plannedDependencies) {
      if (!dep.isIncluded) continue;
      if (dep.isExtra ||
          dep.name == 'google_fonts' ||
          dep.name == 'permission_handler') {
        kept.add(dep.name);
      }
    }
    return kept;
  }

  /// True if the user excluded any package directly imported by the preset's
  /// full template boilerplate files.
  bool get hasMissingTemplatePackages => plannedDependencies
      .any((dep) => dep.requiredByFullTemplate && !dep.isIncluded);

  bool get shouldSynthesizeMinimalApp =>
      minimalScaffold || hasMissingTemplatePackages;

  bool get hasCustomDependencies =>
      excludedPackages.isNotEmpty ||
      extraPackages.isNotEmpty ||
      minimalScaffold;

  ProjectConfig copyWith({
    String? projectName,
    String? orgId,
    String? outputPath,
    PresetType? preset,
    NavigationStyle? navigationStyle,
    Set<DevicePermission>? permissions,
    Color? seedColor,
    bool? enableDarkTheme,
    int? androidMinSdk,
    bool? enableMultiDex,
    String? iosTarget,
    Set<String>? targetPlatforms,
    Set<String>? excludedPackages,
    List<String>? extraPackages,
    bool? minimalScaffold,
    NichePack? nichePack,
    FirebaseBlueprintConfig? firebaseConfig,
    SeedMode? seedMode,
    bool? useCustomSeedForBoutique,
    bool? includeOfflineVoicePack,
    bool? useMaterialUiPackage,
  }) {
    return ProjectConfig(
      projectName: projectName ?? this.projectName,
      orgId: orgId ?? this.orgId,
      outputPath: outputPath ?? this.outputPath,
      preset: preset ?? this.preset,
      navigationStyle: navigationStyle ?? this.navigationStyle,
      permissions: permissions ?? this.permissions,
      seedColor: seedColor ?? this.seedColor,
      enableDarkTheme: enableDarkTheme ?? this.enableDarkTheme,
      androidMinSdk: androidMinSdk ?? this.androidMinSdk,
      enableMultiDex: enableMultiDex ?? this.enableMultiDex,
      iosTarget: iosTarget ?? this.iosTarget,
      targetPlatforms: targetPlatforms ?? this.targetPlatforms,
      excludedPackages: excludedPackages ?? this.excludedPackages,
      extraPackages: extraPackages ?? this.extraPackages,
      minimalScaffold: minimalScaffold ?? this.minimalScaffold,
      nichePack: nichePack ?? this.nichePack,
      firebaseConfig: firebaseConfig ?? this.firebaseConfig,
      seedMode: seedMode ?? this.seedMode,
      useCustomSeedForBoutique:
          useCustomSeedForBoutique ?? this.useCustomSeedForBoutique,
      includeOfflineVoicePack:
          includeOfflineVoicePack ?? this.includeOfflineVoicePack,
      useMaterialUiPackage: useMaterialUiPackage ?? this.useMaterialUiPackage,
    );
  }
}
