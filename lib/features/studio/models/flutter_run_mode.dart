import '../../../core/localization/app_strings.dart';

/// Build mode used when FLRD launches a project on an Android device.
///
/// Mirrors the `flutter run` modes. Only [debug] supports Hot Reload /
/// Hot Restart; [profile] keeps the VM Service for performance tooling and
/// [release] matches the optimized build users install from a store, which
/// is the mode that reproduces release-only startup crashes.
enum FlutterRunMode {
  debug,
  profile,
  release;

  /// Short label shown in the run-mode selector.
  String get label => switch (this) {
        FlutterRunMode.debug => 'Debug',
        FlutterRunMode.profile => 'Profile',
        FlutterRunMode.release => 'Release',
      };

  /// `flutter run` flag for this mode, or `null` for the default (debug).
  String? get flutterFlag => switch (this) {
        FlutterRunMode.debug => null,
        FlutterRunMode.profile => '--profile',
        FlutterRunMode.release => '--release',
      };

  /// Hot Reload / Hot Restart only exist in debug builds.
  bool get supportsHotReload => this == FlutterRunMode.debug;

  /// Whether the VM Service (DevTools, live screen tracking) is available.
  bool get supportsVmService => this != FlutterRunMode.release;

  /// One-line explanation shown in the selector menu.
  String get description => switch (this) {
        FlutterRunMode.debug => tr(
            'Hot Reload, DevTools e rastreamento de tela ao vivo',
            'Hot Reload, DevTools and live screen tracking',
            'Hot Reload, DevTools y rastreo de pantalla en vivo',
          ),
        FlutterRunMode.profile => tr(
            'Build otimizado com VM Service para análise de desempenho',
            'Optimized build with VM Service for performance checks',
            'Compilación optimizada con VM Service para pruebas de rendimiento',
          ),
        FlutterRunMode.release => tr(
            'Build otimizado de loja; use para reproduzir crashes de release',
            'Store-like optimized build; use it to reproduce release crashes',
            'Compilación optimizada de tienda; úsala para reproducir fallos de release',
          ),
      };
}
