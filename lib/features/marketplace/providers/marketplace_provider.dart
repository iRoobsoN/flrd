import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../wizard/models/project_config.dart';
import '../models/marketplace_template.dart';
import '../models/template_submission.dart';
import '../../../core/localization/app_strings.dart';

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
          ((selectedCategory == 'Free' || selectedCategory == 'Gratuitos') &&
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
  MarketplaceNotifier()
      : super(
          MarketplaceState(
            templates: [
              MarketplaceTemplate(
                id: 'saas-starter',
                title: tr('SaaS Starter — Login e Painel',
                    'SaaS Starter — Login & Dashboard'),
                author: 'FLRD Team',
                category: 'SaaS',
                description: tr(
                    'Ponto de partida pra app online: splash, login, cadastro, home, explorar e perfil, com rotas protegidas. O login é mock, pronto pra ligar no seu Supabase.',
                    'Starting point for an online app: splash, login, sign-up, home, explore and profile, with protected routes. Login is a mock, ready to connect to your Supabase.'),
                priceUsd: 0.0,
                rating: 0,
                reviewsCount: 0,
                downloadsCount: 0,
                screensCount: 6,
                preset: PresetType.saas,
                navigationStyle: NavigationStyle.adaptiveRail,
                tags: const [
                  'SaaS',
                  'Riverpod',
                  'GoRouter',
                  'Supabase',
                  'Official'
                ],
                features: [
                  tr('6 telas: Splash, Login, Cadastro, Home, Explorar e Perfil',
                      '6 screens: Splash, Login, Register, Home, Explore and Profile'),
                  tr('Rotas protegidas: sem login, volta pra tela de entrada',
                      'Protected routes: signed out, you are sent back to login'),
                  tr('Login mock + ponto de configuração do Supabase (.env.example)',
                      'Mock login + Supabase config point (.env.example)'),
                  tr('Navegação adaptativa: barra no celular, rail no desktop',
                      'Adaptive navigation: bottom bar on mobile, rail on desktop'),
                ],
                accentColor: const Color(0xFF6366F1),
                icon: Icons.rocket_launch_rounded,
                manifest: const TemplateManifestContext(
                  designSystem: 'Material 3 • seed color from wizard',
                  stateManagement: 'Riverpod + ChangeNotifier auth',
                  routingPattern: 'GoRouter with auth guard redirect',
                  screenNames: [
                    'SplashScreen',
                    'LoginScreen',
                    'RegisterScreen',
                    'HomeScreen',
                    'ExploreScreen',
                    'ProfileScreen'
                  ],
                  aiPromptRules:
                      'Keep Riverpod + GoRouter auth guard. New screens go inside the shell routes.',
                ),
              ),
              MarketplaceTemplate(
                id: 'api-propria-starter',
                title: tr('App com API Própria — Clean-Lite',
                    'Custom API App — Clean-Lite'),
                author: 'FLRD Team',
                category: 'Clean-Lite',
                description: tr(
                    'Ponto de partida pra quem já tem backend: arquitetura por funcionalidade, BLoC, Dio e GetIt. Vem com splash, login, home e ajustes; você liga na sua API.',
                    'Starting point if you already have a backend: feature-first architecture, BLoC, Dio and GetIt. Comes with splash, login, home and settings; you connect your API.'),
                priceUsd: 0.0,
                rating: 0,
                reviewsCount: 0,
                downloadsCount: 0,
                screensCount: 4,
                preset: PresetType.cleanLite,
                navigationStyle: NavigationStyle.tabs,
                tags: const ['Clean-Lite', 'BLoC', 'Dio', 'GetIt', 'Official'],
                features: [
                  tr('4 telas: Splash, Login, Home e Ajustes',
                      '4 screens: Splash, Login, Home and Settings'),
                  tr('BLoC para estados previsíveis',
                      'BLoC for predictable state'),
                  tr('Dio preparado para chamar sua API REST',
                      'Dio ready to call your REST API'),
                  tr('Pastas por funcionalidade, fácil de crescer em time',
                      'Feature-first folders, easy to grow with a team'),
                ],
                accentColor: const Color(0xFF0EA5E9),
                icon: Icons.layers_rounded,
                manifest: const TemplateManifestContext(
                  designSystem: 'Material 3 • seed color from wizard',
                  stateManagement: 'BLoC + GetIt DI',
                  routingPattern: 'GoRouter feature routes',
                  screenNames: [
                    'SplashScreen',
                    'LoginScreen',
                    'HomeScreen',
                    'SettingsScreen'
                  ],
                  aiPromptRules:
                      'Follow BLoC event/state pattern and feature-first folders.',
                ),
              ),
              MarketplaceTemplate(
                id: 'offline-starter',
                title: tr('App Offline Simples', 'Simple Offline App'),
                author: 'FLRD Team',
                category: 'Offline',
                description: tr(
                    'Ponto de partida pra app que funciona sem internet: lista de itens salva no aparelho com SQLite e tela de ajustes. Ideal pra notas, tarefas e controle pessoal.',
                    'Starting point for an app that works without internet: item list saved on the device with SQLite, plus a settings screen. Ideal for notes, tasks and personal tracking.'),
                priceUsd: 0.0,
                rating: 0,
                reviewsCount: 0,
                downloadsCount: 0,
                screensCount: 2,
                preset: PresetType.offline,
                navigationStyle: NavigationStyle.tabs,
                tags: const ['Offline', 'SQLite', 'Provider', 'Official'],
                features: [
                  tr('2 telas: Itens e Ajustes',
                      '2 screens: Items and Settings'),
                  tr('Dados salvos no aparelho com SQLite (sqflite)',
                      'Data saved on device with SQLite (sqflite)'),
                  tr('Sem servidor e sem custo de nuvem',
                      'No server and no cloud cost'),
                  tr('Funciona no modo avião', 'Works in airplane mode'),
                ],
                accentColor: const Color(0xFF38BDF8),
                icon: Icons.wifi_off_rounded,
                manifest: const TemplateManifestContext(
                  designSystem: 'Material 3 • seed color from wizard',
                  stateManagement: 'Provider + SQLite',
                  routingPattern: 'GoRouter shell routes',
                  screenNames: ['ItemsScreen', 'SettingsScreen'],
                  aiPromptRules:
                      'Offline-first: keep data in local SQLite, no network dependencies by default.',
                ),
              ),
              MarketplaceTemplate(
                id: 'boutique-service-os',
                title: tr('Negócio de Serviço — Boutique Whitelabel',
                    'Service Business — Boutique Whitelabel'),
                author: 'FLRD Team',
                category: 'Whitelabel',
                description: tr(
                    'Motor whitelabel oficial e auditado para negócios de serviço recorrente (Estética, Barbearia, Odontologia, Pet Shop, Pilates, Psicologia ou qualquer nicho via Gemini JSON). Inclui 6 telas, 9 modais adaptativos, link público /#/agendar (0 créditos IA), Radar de Retorno no WhatsApp, voz offline e sync Firestore com política zero-segredos.',
                    'Whitelabel starting point for recurring service businesses (aesthetics, barbershop, dentistry, pet shop, pilates, psychology). 6 screens, public booking link, WhatsApp win-back radar and Firestore sync.'),
                priceUsd: 0.0,
                rating: 0,
                reviewsCount: 0,
                downloadsCount: 0,
                screensCount: 6,
                preset: PresetType.boutiqueService,
                navigationStyle: NavigationStyle.adaptiveRail,
                tags: const [
                  'Whitelabel',
                  'Multi-Nicho',
                  'Firestore',
                  'Agendamento',
                  'WhatsApp',
                  'Official',
                ],
                features: [
                  tr('6 telas + 9 modais adaptativos (celular e desktop)',
                      '6 screens + 9 adaptive modals (mobile and desktop)'),
                  tr('6 nichos prontos + gerador de nicho via Gemini JSON',
                      '6 ready niches + niche generator via Gemini JSON'),
                  tr('Link público /#/agendar com aprovação anti-spam',
                      'Public /#/agendar booking link with anti-spam approval'),
                  tr('Radar de retorno com mensagens WhatsApp em 1 clique',
                      'Win-back radar with 1-click WhatsApp messages'),
                  tr('Sync com Firestore, sem guardar segredos no banco',
                      'Firestore sync, with no secrets stored in the database'),
                ],
                accentColor: const Color(0xFF9E6B5B),
                icon: Icons.storefront_rounded,
                initialNichePack: NichePack.defaultPack,
                manifest: const TemplateManifestContext(
                  designSystem:
                      'Boutique Editorial • Playfair Display + Plus Jakarta Sans • Warm Surface Cards (radius 22)',
                  stateManagement:
                      'BusinessStore (ChangeNotifier) + SharedPreferences + Cloud Firestore Realtime',
                  routingPattern:
                      'Dual Route (Admin HomeShell \'/\' + Public Zero-AI Booking \'/#/agendar\')',
                  screenNames: [
                    'DashboardScreen',
                    'AgendaScreen',
                    'CustomersScreen',
                    'ServicesFinanceScreen',
                    'AiStudioScreen',
                    'PublicBookingScreen',
                  ],
                  aiPromptRules:
                      'Consumir sempre AppColors, AppTheme.displayStyle() e AppShadows. Usar LuxuryLayout.scrollableBottomPadding/fixedViewportBottomPadding e showAdaptiveLuxuryModal. NUNCA persistir geminiApiKey no Firestore. Manter fluxos determinísticos com 0 créditos IA.',
                ),
              ),
              MarketplaceTemplate(
                id: 'loja-delivery-starter',
                title: tr('Loja & Delivery — Ponto de Partida',
                    'Store & Delivery — Starting Point'),
                author: 'FLRD Team',
                category: 'SaaS',
                description: tr(
                    'Base SaaS com abas pra você construir sua loja ou delivery. Não vem com catálogo nem carrinho prontos: vem login, home, explorar e perfil pra começar sem travar.',
                    'SaaS base with tabs to build your store or delivery app. No ready-made catalog or cart: you get login, home, explore and profile to start without getting stuck.'),
                priceUsd: 0.0,
                rating: 0,
                reviewsCount: 0,
                downloadsCount: 0,
                screensCount: 6,
                preset: PresetType.saas,
                navigationStyle: NavigationStyle.tabs,
                tags: const ['SaaS', 'Tabs', 'Riverpod', 'Official'],
                features: [
                  tr('Mesma base do SaaS Starter, com navegação por abas',
                      'Same base as SaaS Starter, with tab navigation'),
                  tr('Login mock + configuração do Supabase',
                      'Mock login + Supabase configuration'),
                  tr('Você adiciona catálogo, carrinho e pedidos',
                      'You add catalog, cart and orders'),
                  tr('Bom pra validar a ideia antes de investir pesado',
                      'Good for validating the idea before heavy investment'),
                ],
                accentColor: const Color(0xFFF59E0B),
                icon: Icons.storefront_rounded,
                manifest: const TemplateManifestContext(
                  designSystem: 'Material 3 • seed color from wizard',
                  stateManagement: 'Riverpod + ChangeNotifier auth',
                  routingPattern: 'GoRouter tabs shell',
                  screenNames: [
                    'SplashScreen',
                    'LoginScreen',
                    'RegisterScreen',
                    'HomeScreen',
                    'ExploreScreen',
                    'ProfileScreen'
                  ],
                  aiPromptRules:
                      'Keep tab shell and auth guard; add catalog/cart as new features.',
                ),
              ),
              MarketplaceTemplate(
                id: 'habitos-utilitario-starter',
                title: tr('Hábitos & Utilitário Pessoal',
                    'Habits & Personal Utility'),
                author: 'FLRD Team',
                category: 'Offline',
                description: tr(
                    'Base offline com menu lateral pra hábitos, notas, gastos ou checklist. A lista local já salva no aparelho; você troca os itens pelo seu uso.',
                    'Offline base with a side menu for habits, notes, expenses or checklists. The local list already saves on device; you adapt the items to your use.'),
                priceUsd: 0.0,
                rating: 0,
                reviewsCount: 0,
                downloadsCount: 0,
                screensCount: 2,
                preset: PresetType.offline,
                navigationStyle: NavigationStyle.drawer,
                tags: const ['Offline', 'SQLite', 'Drawer', 'Official'],
                features: [
                  tr('Mesma base offline, com menu lateral (drawer)',
                      'Same offline base, with a side drawer menu'),
                  tr('Lista salva localmente com SQLite',
                      'List saved locally with SQLite'),
                  tr('Sem login e sem internet',
                      'No login and no internet needed'),
                  tr('Troque os itens por hábitos, notas ou gastos',
                      'Swap items for habits, notes or expenses'),
                ],
                accentColor: const Color(0xFFEC4899),
                icon: Icons.check_circle_rounded,
                manifest: const TemplateManifestContext(
                  designSystem: 'Material 3 • seed color from wizard',
                  stateManagement: 'Provider + SQLite',
                  routingPattern: 'GoRouter drawer shell',
                  screenNames: ['ItemsScreen', 'SettingsScreen'],
                  aiPromptRules:
                      'Offline-first with drawer navigation; keep local persistence.',
                ),
              ),
            ],
          ),
        );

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
  return MarketplaceNotifier();
});

// Fingerprints only for templates with a real, recognizable generated
// structure. Simple starters share generic preset screens, so they are
// intentionally not fingerprinted.
final marketplaceKnownFingerprintsProvider =
    Provider<List<TemplateFingerprint>>((ref) {
  return [
    const TemplateFingerprint(
      templateId: 'Boutique Service OS — Whitelabel Multi-Nicho',
      classDeclarations: {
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
      widgetDeclarations: {
        'LuxuryCard',
        'LuxuryModalFrame',
        'LuxuryPillSwitch',
        'LuxuryKpiTile',
      },
      routePaths: {'/', '/agendar'},
      relativeFilePaths: {
        'lib/main.dart',
        'lib/screens/home_shell.dart',
        'lib/screens/dashboard_screen.dart',
        'lib/screens/public_booking_screen.dart',
        'lib/state/business_store.dart',
      },
    ),
  ];
});
