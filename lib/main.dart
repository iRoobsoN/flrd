import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'core/app_version.dart';
import 'core/localization/language_provider.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/window/custom_titlebar.dart';
import 'features/hub/presentation/hub_screen.dart';
import 'features/marketplace/presentation/marketplace_view.dart';
import 'features/projects/providers/projects_provider.dart';
import 'features/settings/presentation/settings_and_billing_dialog.dart';
import 'features/studio/presentation/app_studio_screen.dart';
import 'features/wizard/presentation/wizard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Versão da UI vem do pubspec via package info.
  await AppVersion.load();

  // Performance & Memory Cache Limits (40MB / 80 items max)
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 80;

  // Desktop Window Setup (Windows, macOS, Linux)
  if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      size: Size(1180, 780),
      minimumSize: Size(980, 640),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
      title: 'FLRD - Flutter Rapid Deployment',
    );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });

    // Global memory cleanup listener on desktop window minimize
    windowManager.addListener(const WindowMemoryOptimizationListener());
  }

  // Global memory cleanup callback on background / hidden lifecycle
  AppLifecycleListener(
    onHide: () {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );

  runApp(
    const ProviderScope(
      child: FLRDApp(),
    ),
  );
}

class WindowMemoryOptimizationListener with WindowListener {
  const WindowMemoryOptimizationListener();

  @override
  void onWindowMinimize() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }
}

class FLRDApp extends ConsumerWidget {
  const FLRDApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Idioma global: trocar no seletor reconstrói a árvore inteira,
    // então todo texto via tr()/AppStrings acompanha a seleção.
    ref.watch(appLanguageProvider);
    Widget getHomeScreen() {
      if (kIsWeb) {
        final screenParam = Uri.base.queryParameters['screen'] ?? '';
        if (screenParam == 'studio') {
          final projects = ref.watch(projectsProvider).projects;
          final sampleProject = projects.isNotEmpty ? projects.first : null;
          if (sampleProject != null) {
            return AppStudioScreen(project: sampleProject);
          }
        } else if (screenParam == 'marketplace') {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  const CustomTitleBar(showBackButton: true),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 32, vertical: 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1100),
                          child: const MarketplaceView(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else if (screenParam == 'wizard') {
          return const WizardScreen();
        } else if (screenParam == 'billing') {
          return const _BillingShowcaseWrapper();
        }
      }
      return const HubScreen();
    }

    return MaterialApp(
      title: 'FLRD - Flutter Rapid Deployment',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: getHomeScreen(),
    );
  }
}

class _BillingShowcaseWrapper extends StatefulWidget {
  const _BillingShowcaseWrapper();

  @override
  State<_BillingShowcaseWrapper> createState() =>
      _BillingShowcaseWrapperState();
}

class _BillingShowcaseWrapperState extends State<_BillingShowcaseWrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SettingsAndBillingDialog.show(context, initialTabIndex: 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return const HubScreen();
  }
}
