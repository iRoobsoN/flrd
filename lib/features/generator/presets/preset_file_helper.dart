import 'dart:io';
import 'package:path/path.dart' as p;

import '../../wizard/models/project_config.dart';

/// Resilient file writer for scaffolded presets.
///
/// Normalizes Windows vs POSIX path separators, creates parent directories
/// recursively, and provides actionable FileSystemException diagnostics.
class PresetFileHelper {
  PresetFileHelper._();

  /// Writes [content] to [relativePath] inside [projectRoot], ensuring parent
  /// directories exist and catching any FileSystemException.
  static Future<void> writeFile({
    required String projectRoot,
    required String relativePath,
    required String content,
  }) async {
    final fullPath = p.normalize(
      p.join(projectRoot.isEmpty ? '.' : projectRoot, relativePath),
    );
    final file = File(fullPath);

    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(content);
    } on FileSystemException catch (e) {
      throw FileSystemException(
        'Failed to write scaffolded preset file "$fullPath": ${e.message}',
        fullPath,
        e.osError,
      );
    }
  }

  /// Generates `lib/core/theme/app_theme.dart` respecting whether
  /// `google_fonts` was kept or excluded by advanced user options.
  static Future<void> writeAppTheme({
    required String targetPath,
    required ProjectConfig config,
  }) async {
    final seedHex =
        config.seedColor.toARGB32().toRadixString(16).padLeft(8, '0');
    final useGoogleFonts =
        config.resolvedPackagesToInstall.contains('google_fonts');

    final fontImport = useGoogleFonts
        ? "import 'package:google_fonts/google_fonts.dart';\n"
        : '';
    // Use fontFamily (String?) rather than GoogleFonts.*TextTheme(ThemeData...)
    // to avoid TextTheme type conflicts between flutter/material.dart and material_ui.
    final lightFontFamily = useGoogleFonts
        ? '      fontFamily: GoogleFonts.plusJakartaSans().fontFamily,\n'
        : '';
    final darkFontFamily = useGoogleFonts
        ? '      fontFamily: GoogleFonts.plusJakartaSans().fontFamily,\n'
        : '';

    await writeFile(
      projectRoot: targetPath,
      relativePath: 'lib/core/theme/app_theme.dart',
      content: '''
import 'package:flutter/material.dart';
$fontImport
class AppTheme {
  AppTheme._();

  static const Color seedColor = Color(0x$seedHex);

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
$lightFontFamily      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        centerTitle: true,
      ),
    );
  }

  static ThemeData get darkTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
$darkFontFamily      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        centerTitle: true,
      ),
    );
  }
}
''',
    );
  }

  /// Human-readable app title from a snake_case package name
  /// (my_awesome_app -> My Awesome App).
  static String displayName(String projectName) {
    return projectName
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  /// Replaces the default `flutter create` counter test (which references a
  /// `MyApp` class that presets do not generate, breaking `flutter test` on a
  /// brand-new project) with a valid smoke test, and writes a README that
  /// explains the generated preset instead of the stock Flutter template.
  static Future<void> writeSmokeTestAndReadme({
    required String targetPath,
    required ProjectConfig config,
    required String presetName,
    String extraReadmeSection = '',
  }) async {
    await writeFile(
      projectRoot: targetPath,
      relativePath: 'test/widget_test.dart',
      content: '''
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:${config.projectName}/core/theme/app_theme.dart';

void main() {
  testWidgets('App theme builds in light and dark mode',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        home: const Scaffold(body: Center(child: Text('FLRD'))),
      ),
    );

    expect(find.text('FLRD'), findsOneWidget);
  });
}
''',
    );

    await writeFile(
      projectRoot: targetPath,
      relativePath: 'README.md',
      content: '''
# ${displayName(config.projectName)}

Generated with [FLRD](https://github.com/iRoobsoN/flrd) using the
**$presetName** preset.

## Run

```bash
flutter pub get
flutter run
```

## Structure

- `lib/core/` — theme, router and shared services.
- `lib/features/` — feature-first screens and providers.
- `test/` — smoke test for the generated theme.

$extraReadmeSection
## Next steps

1. Rename the app title and icons for your product.
2. Replace the sample screens with your real flows.
3. Run `flutter analyze` and `flutter test` before shipping.
''',
    );
  }

  /// Generates a clean, polished minimal shell WITHOUT domain boilerplate when
  /// the user explicitly activates `minimalScaffold` or excludes required preset
  /// packages — still honoring [ProjectConfig.navigationStyle], [ProjectConfig.seedColor],
  /// and [ProjectConfig.enableDarkTheme] so no wizard selection is ever wasted.
  static Future<void> synthesizeMinimalApp({
    required String targetPath,
    required ProjectConfig config,
  }) async {
    await writeAppTheme(targetPath: targetPath, config: config);

    final escapedName = config.projectName.replaceAll("'", "\\'");
    final darkThemeLine =
        config.enableDarkTheme ? '      darkTheme: AppTheme.darkTheme,\n' : '';
    final themeMode =
        config.enableDarkTheme ? 'ThemeMode.system' : 'ThemeMode.light';
    final navStyleName = config.navigationStyle.name;

    await writeFile(
      projectRoot: targetPath,
      relativePath: 'lib/main.dart',
      content: '''
import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MainApp());
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  ThemeMode _themeMode = $themeMode;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '$escapedName',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
$darkThemeLine      themeMode: _themeMode,
      home: HomeScreen(
        onToggleTheme: ${config.enableDarkTheme ? '_toggleTheme' : 'null'},
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final VoidCallback? onToggleTheme;

  const HomeScreen({super.key, this.onToggleTheme});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _navigationMode = '$navStyleName';
  int _selectedIndex = 0;

  static const _destinations = [
    (label: 'Início', icon: Icons.home_outlined, activeIcon: Icons.home_rounded),
    (label: 'Explorar', icon: Icons.grid_view_outlined, activeIcon: Icons.grid_view_rounded),
    (label: 'Ajustes', icon: Icons.tune_outlined, activeIcon: Icons.tune_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isWide = MediaQuery.sizeOf(context).width >= 820;
    final useDrawer = _navigationMode == 'drawer';
    final useRail = _navigationMode == 'adaptiveRail' && isWide;

    final bodyContent = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(
                    _destinations[_selectedIndex].activeIcon,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _destinations[_selectedIndex].label,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Esqueleto mínimo pronto para desenvolver ($escapedName). '
                  'Cor primária, tema e navegação (${config.navigationStyle.ptLabel}) já configurados.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Seção ativa: \${_destinations[_selectedIndex].label}',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: const Text('Começar a construir'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('$escapedName'),
        actions: [
          if (widget.onToggleTheme != null)
            IconButton(
              tooltip: 'Alternar tema claro/escuro',
              onPressed: widget.onToggleTheme,
              icon: const Icon(Icons.brightness_6_outlined),
            ),
        ],
      ),
      drawer: useDrawer
          ? Drawer(
              child: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        '$escapedName',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: scheme.primary,
                            ),
                      ),
                    ),
                    const Divider(),
                    for (var i = 0; i < _destinations.length; i++)
                      ListTile(
                        leading: Icon(
                          i == _selectedIndex
                              ? _destinations[i].activeIcon
                              : _destinations[i].icon,
                        ),
                        title: Text(_destinations[i].label),
                        selected: i == _selectedIndex,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onTap: () {
                          setState(() => _selectedIndex = i);
                          Navigator.of(context).pop();
                        },
                      ),
                  ],
                ),
              ),
            )
          : null,
      body: useRail
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedIndex = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final d in _destinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.activeIcon),
                        label: Text(d.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: bodyContent),
              ],
            )
          : bodyContent,
      bottomNavigationBar: (!useDrawer && !useRail)
          ? NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              destinations: [
                for (final d in _destinations)
                  NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.activeIcon),
                    label: d.label,
                  ),
              ],
            )
          : null,
    );
  }
}
''',
    );
  }
}
