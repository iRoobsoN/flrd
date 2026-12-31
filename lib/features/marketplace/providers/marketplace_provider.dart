import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../wizard/models/project_config.dart';
import '../models/marketplace_template.dart';
import '../models/template_submission.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/language_provider.dart';

class MarketplaceState {
  final List<MarketplaceTemplate> templates;
  final String selectedCategory;
  final String searchQuery;
  final String? inspectingTemplateId;

  const MarketplaceState({
    required this.templates,
    this.selectedCategory = 'All',
    this.searchQuery = '',
    this.inspectingTemplateId,
  });

  List<MarketplaceTemplate> get filteredTemplates {
    return templates.where((template) {
      final matchesCategory = selectedCategory == 'All' ||
          selectedCategory == 'Todos' ||
          ((selectedCategory == 'Free' ||
                  selectedCategory == 'Gratuitos' ||
                  selectedCategory == 'Gratis') &&
              template.isFree) ||
          (selectedCategory == 'Premium' && !template.isFree) ||
          template.category == selectedCategory;

      final matchesSearch = searchQuery.isEmpty ||
          template.title.toLowerCase().contains(searchQuery.toLowerCase()) ||
          template.description
              .toLowerCase()
              .contains(searchQuery.toLowerCase()) ||
          template.tags
              .any((t) => t.toLowerCase().contains(searchQuery.toLowerCase()));

      return matchesCategory && matchesSearch;
    }).toList();
  }

  MarketplaceTemplate? get inspectingTemplate {
    if (inspectingTemplateId == null) return null;
    try {
      return templates.firstWhere((t) => t.id == inspectingTemplateId);
    } catch (_) {
      return null;
    }
  }

  MarketplaceState copyWith({
    List<MarketplaceTemplate>? templates,
    String? selectedCategory,
    String? searchQuery,
    String? inspectingTemplateId,
  }) {
    return MarketplaceState(
      templates: templates ?? this.templates,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      inspectingTemplateId: inspectingTemplateId ?? this.inspectingTemplateId,
    );
  }
}

class MarketplaceNotifier extends StateNotifier<MarketplaceState> {
  static const Set<String> _officialTemplateIds = {
    'saas-starter',
    'api-propria-starter',
    'offline-starter',
    'boutique-service-os',
    'loja-delivery-starter',
    'habitos-utilitario-starter',
  };

  MarketplaceNotifier()
      : super(
          MarketplaceState(
            templates: _buildOfficialTemplates(),
          ),
        );

  static List<MarketplaceTemplate> _buildOfficialTemplates() {
    final officialAuthor = tr('Equipe FLRD', 'FLRD Team', 'Equipo FLRD');
    final officialTag = tr('Oficial', 'Official', 'Oficial');
    final m3DesignSystem = tr(
      'Material 3 • cor base definida no assistente',
      'Material 3 • seed color from wizard',
      'Material 3 • color base definido en el asistente',
    );

    return [
      MarketplaceTemplate(
        id: 'saas-starter',
        title: tr(
          'SaaS Starter — Login e Painel',
          'SaaS Starter — Login & Dashboard',
          'SaaS Starter — Inicio de Sesión y Panel',
        ),
        author: officialAuthor,
        category: 'SaaS',
        description: tr(
          'Ponto de partida pra app online: splash, login, cadastro, home, explorar e perfil, com rotas protegidas. O login é mock, pronto pra ligar no seu Supabase.',
          'Starting point for an online app: splash, login, sign-up, home, explore and profile, with protected routes. Login is a mock, ready to connect to your Supabase.',
          'Punto de partida para una app en línea: splash, inicio de sesión, registro, inicio, explorar y perfil, con rutas protegidas. El inicio de sesión es simulado, listo para conectar con tu Supabase.',
        ),
        priceUsd: 0.0,
        rating: 0,
        reviewsCount: 0,
        downloadsCount: 0,
        screensCount: 6,
        preset: PresetType.saas,
        navigationStyle: NavigationStyle.adaptiveRail,
        tags: ['SaaS', 'Riverpod', 'GoRouter', 'Supabase', officialTag],
        features: [
          tr(
            '6 telas: Splash, Login, Cadastro, Home, Explorar e Perfil',
            '6 screens: Splash, Login, Register, Home, Explore and Profile',
            '6 pantallas: Splash, Inicio de sesión, Registro, Inicio, Explorar y Perfil',
          ),
          tr(
            'Rotas protegidas: sem login, volta pra tela de entrada',
            'Protected routes: signed out, you are sent back to login',
            'Rutas protegidas: sin sesión iniciada, vuelve a la pantalla de acceso',
          ),
          tr(
            'Login mock + ponto de configuração do Supabase (.env.example)',
            'Mock login + Supabase config point (.env.example)',
            'Inicio de sesión simulado + punto de configuración de Supabase (.env.example)',
          ),
          tr(
            'Navegação adaptativa: barra no celular, rail no desktop',
            'Adaptive navigation: bottom bar on mobile, rail on desktop',
            'Navegación adaptativa: barra inferior en móvil, riel en escritorio',
          ),
        ],
        accentColor: const Color(0xFF6366F1),
        icon: Icons.rocket_launch_rounded,
        manifest: TemplateManifestContext(
          designSystem: m3DesignSystem,
          stateManagement: tr(
            'Riverpod + autenticação com ChangeNotifier',
            'Riverpod + ChangeNotifier auth',
            'Riverpod + autenticación con ChangeNotifier',
          ),
          routingPattern: tr(
            'GoRouter com redirecionamento por guarda de autenticação',
            'GoRouter with auth guard redirect',
            'GoRouter con redirección por guardia de autenticación',
          ),
          screenNames: const [
            'SplashScreen',
            'LoginScreen',
            'RegisterScreen',
            'HomeScreen',
            'ExploreScreen',
            'ProfileScreen',
          ],
          aiPromptRules:
              'Keep Riverpod + GoRouter auth guard. New screens go inside the shell routes.',
        ),
      ),
      MarketplaceTemplate(
        id: 'api-propria-starter',
        title: tr(
          'App com API Própria — Clean-Lite',
          'Custom API App — Clean-Lite',
          'App con API Propia — Clean-Lite',
        ),
        author: officialAuthor,
        category: 'Clean-Lite',
        description: tr(
          'Ponto de partida pra quem já tem backend: arquitetura por funcionalidade, BLoC, Dio e GetIt. Vem com splash, login, home e ajustes; você liga na sua API.',
          'Starting point if you already have a backend: feature-first architecture, BLoC, Dio and GetIt. Comes with splash, login, home and settings; you connect your API.',
          'Punto de partida si ya tienes backend: arquitectura por funcionalidad, BLoC, Dio y GetIt. Incluye splash, inicio de sesión, inicio y ajustes; solo lo conectas a tu API.',
        ),
        priceUsd: 0.0,
        rating: 0,
        reviewsCount: 0,
        downloadsCount: 0,
        screensCount: 4,
        preset: PresetType.cleanLite,
        navigationStyle: NavigationStyle.tabs,
        tags: ['Clean-Lite', 'BLoC', 'Dio', 'GetIt', officialTag],
        features: [
          tr(
            '4 telas: Splash, Login, Home e Ajustes',
            '4 screens: Splash, Login, Home and Settings',
            '4 pantallas: Splash, Inicio de sesión, Inicio y Ajustes',
          ),
          tr(
            'BLoC para estados previsíveis',
            'BLoC for predictable state',
            'BLoC para estados predecibles',
          ),
          tr(
            'Dio preparado para chamar sua API REST',
            'Dio ready to call your REST API',
            'Dio listo para consumir tu API REST',
          ),
          tr(
            'Pastas por funcionalidade, fácil de crescer em time',
            'Feature-first folders, easy to grow with a team',
            'Carpetas por funcionalidad, fácil de escalar en equipo',
          ),
        ],
        accentColor: const Color(0xFF0EA5E9),
        icon: Icons.layers_rounded,
        manifest: TemplateManifestContext(
          designSystem: m3DesignSystem,
          stateManagement: tr(
            'BLoC + injeção de dependências com GetIt',
            'BLoC + GetIt DI',
            'BLoC + inyección de dependencias con GetIt',
          ),
          routingPattern: tr(
            'GoRouter com rotas por funcionalidade',
            'GoRouter feature routes',
            'GoRouter con rutas por funcionalidad',
          ),
          screenNames: const [
            'SplashScreen',
            'LoginScreen',
            'HomeScreen',
            'SettingsScreen',
          ],
          aiPromptRules:
              'Follow BLoC event/state pattern and feature-first folders.',
        ),
      ),
      MarketplaceTemplate(
        id: 'offline-starter',
        title: tr(
          'App Offline Simples',
          'Simple Offline App',
          'App Offline Simple',
        ),
        author: officialAuthor,
        category: 'Offline',
        description: tr(
          'Ponto de partida pra app que funciona sem internet: lista de itens salva no aparelho com SQLite e tela de ajustes. Ideal pra notas, tarefas e controle pessoal.',
          'Starting point for an app that works without internet: item list saved on the device with SQLite, plus a settings screen. Ideal for notes, tasks and personal tracking.',
          'Punto de partida para una app que funciona sin internet: lista de elementos guardada en el dispositivo con SQLite y pantalla de ajustes. Ideal para notas, tareas y control personal.',
        ),
        priceUsd: 0.0,
        rating: 0,
        reviewsCount: 0,
        downloadsCount: 0,
        screensCount: 2,
        preset: PresetType.offline,
        navigationStyle: NavigationStyle.tabs,
        tags: ['Offline', 'SQLite', 'Provider', officialTag],
        features: [
          tr(
            '2 telas: Itens e Ajustes',
            '2 screens: Items and Settings',
            '2 pantallas: Elementos y Ajustes',
          ),
          tr(
            'Dados salvos no aparelho com SQLite (sqflite)',
            'Data saved on device with SQLite (sqflite)',
            'Datos guardados en el dispositivo con SQLite (sqflite)',
          ),
          tr(
            'Sem servidor e sem custo de nuvem',
            'No server and no cloud cost',
            'Sin servidor y sin costos de nube',
          ),
          tr(
            'Funciona no modo avião',
            'Works in airplane mode',
            'Funciona en modo avión',
          ),
        ],
        accentColor: const Color(0xFF38BDF8),
        icon: Icons.wifi_off_rounded,
        manifest: TemplateManifestContext(
          designSystem: m3DesignSystem,
          stateManagement: tr(
            'Provider + SQLite local',
            'Provider + SQLite',
            'Provider + SQLite local',
          ),
          routingPattern: tr(
            'GoRouter com rotas em shell',
            'GoRouter shell routes',
            'GoRouter con rutas en shell',
          ),
          screenNames: const ['ItemsScreen', 'SettingsScreen'],
          aiPromptRules:
              'Offline-first: keep data in local SQLite, no network dependencies by default.',
        ),
      ),
      MarketplaceTemplate(
        id: 'boutique-service-os',
        title: tr(
          'Negócio de Serviço — Boutique Whitelabel',
          'Service Business — Boutique Whitelabel',
          'Negocio de Servicios — Boutique Whitelabel',
        ),
        author: officialAuthor,
        category: 'Whitelabel',
        description: tr(
          'Motor whitelabel oficial e auditado para negócios de serviço recorrente (Estética, Barbearia, Odontologia, Pet Shop, Pilates, Psicologia ou qualquer nicho via Gemini JSON). Inclui 6 telas, 9 modais adaptativos, link público /#/agendar (0 créditos IA), Radar de Retorno no WhatsApp, voz offline e sync Firestore com política zero-segredos.',
          'Official audited whitelabel starting point for recurring service businesses (aesthetics, barbershop, dentistry, pet shop, pilates, psychology, or any niche via Gemini JSON). Includes 6 screens, 9 adaptive modals, public /#/agendar booking link (0 AI credits), WhatsApp win-back radar, offline voice, and zero-secret Firestore sync.',
          'Motor whitelabel oficial y auditado para negocios de servicios recurrentes (estética, barbería, odontología, tienda de mascotas, pilates, psicología o cualquier nicho vía Gemini JSON). Incluye 6 pantallas, 9 modales adaptativos, enlace público /#/agendar (0 créditos de IA), radar de retorno por WhatsApp, voz offline y sincronización con Firestore con política cero secretos.',
        ),
        priceUsd: 0.0,
        rating: 0,
        reviewsCount: 0,
        downloadsCount: 0,
        screensCount: 6,
        preset: PresetType.boutiqueService,
        navigationStyle: NavigationStyle.adaptiveRail,
        tags: [
          'Whitelabel',
          tr('Multi-Nicho', 'Multi-Niche', 'Multi-Nicho'),
          'Firestore',
          tr('Agendamento', 'Booking', 'Reservas'),
          'WhatsApp',
          officialTag,
        ],
        features: [
          tr(
            '6 telas + 9 modais adaptativos (celular e desktop)',
            '6 screens + 9 adaptive modals (mobile and desktop)',
            '6 pantallas + 9 modales adaptativos (móvil y escritorio)',
          ),
          tr(
            '6 nichos prontos + gerador de nicho via Gemini JSON',
            '6 ready niches + niche generator via Gemini JSON',
            '6 nichos listos + generador de nichos vía Gemini JSON',
          ),
          tr(
            'Link público /#/agendar com aprovação anti-spam',
            'Public /#/agendar booking link with anti-spam approval',
            'Enlace público /#/agendar con aprobación antispam',
          ),
          tr(
            'Radar de retorno com mensagens WhatsApp em 1 clique',
            'Win-back radar with 1-click WhatsApp messages',
            'Radar de retorno con mensajes de WhatsApp en 1 clic',
          ),
          tr(
            'Sync com Firestore, sem guardar segredos no banco',
            'Firestore sync, with no secrets stored in the database',
            'Sincronización con Firestore, sin guardar secretos en la base de datos',
          ),
        ],
        accentColor: const Color(0xFF9E6B5B),
        icon: Icons.storefront_rounded,
        initialNichePack: NichePack.defaultPack,
        manifest: TemplateManifestContext(
          designSystem: tr(
            'Editorial Boutique • Playfair Display + Plus Jakarta Sans • Cartões com superfície acolhedora (raio 22)',
            'Boutique Editorial • Playfair Display + Plus Jakarta Sans • Warm Surface Cards (radius 22)',
            'Editorial Boutique • Playfair Display + Plus Jakarta Sans • Tarjetas de superficie cálida (radio 22)',
          ),
          stateManagement: tr(
            'BusinessStore (ChangeNotifier) + SharedPreferences + Cloud Firestore em tempo real',
            'BusinessStore (ChangeNotifier) + SharedPreferences + Cloud Firestore Realtime',
            'BusinessStore (ChangeNotifier) + SharedPreferences + Cloud Firestore en tiempo real',
          ),
          routingPattern: tr(
            'Rota dupla (Painel Admin HomeShell \'/\' + Agendamento Público sem IA \'/#/agendar\')',
            'Dual Route (Admin HomeShell \'/\' + Public Zero-AI Booking \'/#/agendar\')',
            'Ruta doble (Panel Admin HomeShell \'/\' + Reserva Pública sin IA \'/#/agendar\')',
          ),
          screenNames: const [
            'DashboardScreen',
            'AgendaScreen',
            'CustomersScreen',
            'ServicesFinanceScreen',
            'AiStudioScreen',
            'PublicBookingScreen',
          ],
          aiPromptRules:
              'Always consume AppColors, AppTheme.displayStyle(), and AppShadows. Use LuxuryLayout.scrollableBottomPadding/fixedViewportBottomPadding and showAdaptiveLuxuryModal. NEVER persist geminiApiKey in Firestore. Keep deterministic flows at 0 AI credits.',
        ),
      ),
      MarketplaceTemplate(
        id: 'loja-delivery-starter',
        title: tr(
          'Loja & Delivery — Ponto de Partida',
          'Store & Delivery — Starting Point',
          'Tienda y Delivery — Punto de Partida',
        ),
        author: officialAuthor,
        category: 'SaaS',
        description: tr(
          'Base SaaS com abas pra você construir sua loja ou delivery. Não vem com catálogo nem carrinho prontos: vem login, home, explorar e perfil pra começar sem travar.',
          'SaaS base with tabs to build your store or delivery app. No ready-made catalog or cart: you get login, home, explore and profile to start without getting stuck.',
          'Base SaaS con pestañas para construir tu tienda o app de delivery. No trae catálogo ni carrito listos: incluye inicio de sesión, inicio, explorar y perfil para empezar sin bloqueos.',
        ),
        priceUsd: 0.0,
        rating: 0,
        reviewsCount: 0,
        downloadsCount: 0,
        screensCount: 6,
        preset: PresetType.saas,
        navigationStyle: NavigationStyle.tabs,
        tags: [
          'SaaS',
          tr('Abas', 'Tabs', 'Pestañas'),
          'Riverpod',
          officialTag,
        ],
        features: [
          tr(
            'Mesma base do SaaS Starter, com navegação por abas',
            'Same base as SaaS Starter, with tab navigation',
            'Misma base que SaaS Starter, con navegación por pestañas',
          ),
          tr(
            'Login mock + configuração do Supabase',
            'Mock login + Supabase configuration',
            'Inicio de sesión simulado + configuración de Supabase',
          ),
          tr(
            'Você adiciona catálogo, carrinho e pedidos',
            'You add catalog, cart and orders',
            'Tú agregas catálogo, carrito y pedidos',
          ),
          tr(
            'Bom pra validar a ideia antes de investir pesado',
            'Good for validating the idea before heavy investment',
            'Ideal para validar la idea antes de invertir fuerte',
          ),
        ],
        accentColor: const Color(0xFFF59E0B),
        icon: Icons.storefront_rounded,
        manifest: TemplateManifestContext(
          designSystem: m3DesignSystem,
          stateManagement: tr(
            'Riverpod + autenticação com ChangeNotifier',
            'Riverpod + ChangeNotifier auth',
            'Riverpod + autenticación con ChangeNotifier',
          ),
          routingPattern: tr(
            'GoRouter com shell de abas',
            'GoRouter tabs shell',
            'GoRouter con shell de pestañas',
          ),
          screenNames: const [
            'SplashScreen',
            'LoginScreen',
            'RegisterScreen',
            'HomeScreen',
            'ExploreScreen',
            'ProfileScreen',
          ],
          aiPromptRules:
              'Keep tab shell and auth guard; add catalog/cart as new features.',
        ),
      ),
      MarketplaceTemplate(
        id: 'habitos-utilitario-starter',
        title: tr(
          'Hábitos & Utilitário Pessoal',
          'Habits & Personal Utility',
          'Hábitos y Utilidad Personal',
        ),
        author: officialAuthor,
        category: 'Offline',
        description: tr(
          'Base offline com menu lateral pra hábitos, notas, gastos ou checklist. A lista local já salva no aparelho; você troca os itens pelo seu uso.',
          'Offline base with a side menu for habits, notes, expenses or checklists. The local list already saves on device; you adapt the items to your use.',
          'Base offline con menú lateral para hábitos, notas, gastos o listas de verificación. La lista local ya guarda en el dispositivo; solo adaptas los elementos a tu uso.',
        ),
        priceUsd: 0.0,
        rating: 0,
        reviewsCount: 0,
        downloadsCount: 0,
        screensCount: 2,
        preset: PresetType.offline,
        navigationStyle: NavigationStyle.drawer,
        tags: [
          'Offline',
          'SQLite',
          tr('Menu Lateral', 'Drawer', 'Menú Lateral'),
          officialTag,
        ],
        features: [
          tr(
            'Mesma base offline, com menu lateral (drawer)',
            'Same offline base, with a side drawer menu',
            'Misma base offline, con menú lateral (drawer)',
          ),
          tr(
            'Lista salva localmente com SQLite',
            'List saved locally with SQLite',
            'Lista guardada localmente con SQLite',
          ),
          tr(
            'Sem login e sem internet',
            'No login and no internet needed',
            'Sin inicio de sesión y sin internet',
          ),
          tr(
            'Troque os itens por hábitos, notas ou gastos',
            'Swap items for habits, notes or expenses',
            'Cambia los elementos por hábitos, notas o gastos',
          ),
        ],
        accentColor: const Color(0xFFEC4899),
        icon: Icons.check_circle_rounded,
        manifest: TemplateManifestContext(
          designSystem: m3DesignSystem,
          stateManagement: tr(
            'Provider + SQLite local',
            'Provider + SQLite',
            'Provider + SQLite local',
          ),
          routingPattern: tr(
            'GoRouter com shell de menu lateral',
            'GoRouter drawer shell',
            'GoRouter con shell de menú lateral',
          ),
          screenNames: const ['ItemsScreen', 'SettingsScreen'],
          aiPromptRules:
              'Offline-first with drawer navigation; keep local persistence.',
        ),
      ),
    ];
  }

  /// Rebuilds the official templates using the active locale while preserving
  /// any custom user-published templates and current search/category filters.
  void refreshOfficialTemplatesForLocale() {
    final existingById = {for (final t in state.templates) t.id: t};
    final refreshedOfficial = _buildOfficialTemplates().map((fresh) {
      final existing = existingById[fresh.id];
      if (existing == null) return fresh;
      return fresh.copyWith(
        isLocked: existing.isLocked,
        priceUsd: existing.priceUsd,
      );
    }).toList();

    final customTemplates = state.templates
        .where((t) => !_officialTemplateIds.contains(t.id))
        .toList();

    state = state.copyWith(
      templates: [...refreshedOfficial, ...customTemplates],
    );
  }

  void setCategory(String category) {
    state = state.copyWith(selectedCategory: category);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setInspectingTemplate(String? id) {
    state = state.copyWith(inspectingTemplateId: id);
  }
}

final marketplaceProvider =
    StateNotifierProvider<MarketplaceNotifier, MarketplaceState>((ref) {
  final notifier = MarketplaceNotifier();
  ref.listen<AppLanguage>(appLanguageProvider, (_, __) {
    notifier.refreshOfficialTemplatesForLocale();
  });
  return notifier;
});

// Fingerprints only for templates with a real, recognizable generated
// structure. Simple starters share generic preset screens, so they are
// intentionally not fingerprinted.
final marketplaceKnownFingerprintsProvider =
    Provider<List<TemplateFingerprint>>((ref) {
  ref.watch(appLanguageProvider);
  return [
    TemplateFingerprint(
      templateId: tr(
        'Boutique Service OS — Whitelabel Multi-Nicho',
        'Boutique Service OS — Multi-Niche Whitelabel',
        'Boutique Service OS — Whitelabel Multi-Nicho',
      ),
      classDeclarations: const {
        'BoutiqueServiceApp',
        'HomeShell',
        'DashboardScreen',
        'AgendaScreen',
        'CustomersScreen',
        'ServicesFinanceScreen',
        'AiStudioScreen',
        'PublicBookingScreen',
        'BusinessStore',
      },
      widgetDeclarations: const {
        'LuxuryCard',
        'LuxuryModalFrame',
        'LuxuryPillSwitch',
        'LuxuryKpiTile',
      },
      routePaths: const {'/', '/agendar'},
      relativeFilePaths: const {
        'lib/main.dart',
        'lib/screens/home_shell.dart',
        'lib/screens/dashboard_screen.dart',
        'lib/screens/public_booking_screen.dart',
        'lib/state/business_store.dart',
      },
    ),
  ];
});
