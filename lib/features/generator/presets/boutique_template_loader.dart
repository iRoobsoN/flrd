import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Loads decoupled `.tmpl` assets for `PresetType.boutiqueService` seamlessly across:
/// - Flutter Desktop runtime & release bundles (`rootBundle`)
/// - Flutter unit/widget tests (`flutter test`)
/// - Pure CLI execution (`dart run bin/flrd.dart`) via filesystem lookup
class BoutiqueTemplateLoader {
  BoutiqueTemplateLoader._();

  static const String assetBasePrefix =
      'assets/templates/presets/boutique_service';

  /// Loads the UTF-8 template at [relativePath] under [assetBasePrefix].
  static Future<String> load(String relativePath) async {
    final normalizedRel = relativePath.replaceAll('\\', '/');
    final assetKey = '$assetBasePrefix/$normalizedRel';

    // 1. Check local filesystem candidates (supports CLI and live template editing).
    for (final root in _candidateRoots()) {
      final candidate = File(p.normalize(p.join(root, assetKey)));
      if (await candidate.exists()) {
        return candidate.readAsString();
      }
    }

    // 2. Fallback to Flutter asset bundle (supports packaged Desktop executables).
    try {
      return await rootBundle.loadString(assetKey);
    } catch (e) {
      throw FileSystemException(
        'Boutique Service OS template asset not found: "$assetKey" ($e)',
        assetKey,
      );
    }
  }

  /// Applies exact `{{TOKEN}}` replacements using a single pass over [tokens].
  static String render(String template, Map<String, String> tokens) {
    return template.replaceAllMapped(
      RegExp(r'\{\{([A-Z0-9_]+)\}\}'),
      (match) {
        final key = match.group(1);
        if (key != null && tokens.containsKey(key)) {
          return tokens[key]!;
        }
        return match.group(0)!;
      },
    );
  }

  static List<String> _candidateRoots() {
    final roots = <String>{Directory.current.path};
    try {
      final scriptFile = File.fromUri(Platform.script);
      var dir = scriptFile.parent;
      for (var depth = 0; depth < 4; depth++) {
        roots.add(dir.path);
        final parent = dir.parent;
        if (parent.path == dir.path) break;
        dir = parent;
      }
    } catch (_) {
      // Platform.script may not be a file URI on all platforms.
    }
    return roots.toList();
  }
}
