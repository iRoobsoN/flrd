import 'package:package_info_plus/package_info_plus.dart';

/// Versão do app lida do package info (vem do pubspec no build),
/// pra UI nunca dessincronizar da versão real.
class AppVersion {
  AppVersion._();

  static String _version = '';

  /// Ex.: '0.3.1'. Vazio até [load] completar ou se a plataforma
  /// não informar.
  static String get version => _version;

  /// Ex.: 'v0.3.1'. Vazio quando desconhecida (UI esconde o selo).
  static String get display => _version.isEmpty ? '' : 'v$_version';

  static Future<void> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = info.version;
    } catch (_) {
      _version = '';
    }
  }
}
