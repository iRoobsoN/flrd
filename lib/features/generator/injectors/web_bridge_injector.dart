import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../wizard/models/project_config.dart';

/// Injects Web Audio API chime, HTML5 voice clip playback, Web Notification bridge,
/// `<meta name="theme-color">`, background paint color, and `manifest.json` branding
/// for `PresetType.boutiqueService`.
class WebBridgeInjector {
  WebBridgeInjector._();

  static const String _startMarker = '<!-- FLRD_BOUTIQUE_BRIDGE_START -->';
  static const String _endMarker = '<!-- FLRD_BOUTIQUE_BRIDGE_END -->';

  /// Converts a snake_case [projectName] into a safe lowerCamelCase JS global prefix.
  static String jsPrefix(String projectName) {
    final parts = projectName
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'boutiqueApp';
    final buffer = StringBuffer(parts.first);
    for (var i = 1; i < parts.length; i++) {
      final segment = parts[i];
      buffer.write(segment[0].toUpperCase());
      if (segment.length > 1) {
        buffer.write(segment.substring(1));
      }
    }
    final result = buffer.toString();
    if (RegExp(r'^[0-9]').hasMatch(result)) {
      return 'app$result';
    }
    return result;
  }

  /// Updates `web/index.html` and `web/manifest.json` inside [projectRoot].
  ///
  /// Returns `true` when `web/index.html` was updated, or `false` if absent.
  static Future<bool> inject({
    required String projectRoot,
    required ProjectConfig config,
  }) async {
    final normalizedRoot =
        projectRoot.isEmpty ? '.' : projectRoot.replaceAll('\\', p.separator);
    final indexFile =
        File(p.normalize(p.join(normalizedRoot, 'web', 'index.html')));
    if (!await indexFile.exists()) {
      return false;
    }

    final niche = config.effectiveNichePack;
    final palette = config.effectiveBoutiquePalette;
    final title = _escapeHtml(niche.branding.defaultBusinessName);
    final themeHex = palette.primaryDark;
    final bgHex = palette.background;
    final prefix = jsPrefix(config.projectName);

    try {
      var html = await indexFile.readAsString();

      // 1. Update <title>...</title> cleanly
      final titlePattern = RegExp(r'<title>.*?</title>', dotAll: true);
      if (titlePattern.hasMatch(html)) {
        html = html.replaceFirst(titlePattern, '<title>$title</title>');
      }

      // 2. Replace any previous marker block for idempotency
      final markerPattern = RegExp(
        '${RegExp.escape(_startMarker)}.*?${RegExp.escape(_endMarker)}\\s*',
        dotAll: true,
      );
      html = html.replaceAll(markerPattern, '');

      final bridgeBlock = _buildBridgeBlock(
        prefix: prefix,
        themeHex: themeHex,
      );

      final headClose = html.indexOf('</head>');
      if (headClose != -1) {
        html =
            '${html.substring(0, headClose)}$bridgeBlock\n</head>${html.substring(headClose + 7)}';
      } else {
        html = '$bridgeBlock\n$html';
      }

      // 3. Ensure <body> paints the warm editorial background immediately
      final bodyTagPattern = RegExp(r'<body\b[^>]*>', caseSensitive: false);
      if (bodyTagPattern.hasMatch(html)) {
        html = html.replaceFirst(
          bodyTagPattern,
          '<body style="margin:0;background-color:$bgHex;">',
        );
      }

      await indexFile.writeAsString(html);
      await _updateManifestJson(
        normalizedRoot: normalizedRoot,
        businessName: niche.branding.defaultBusinessName,
        themeHex: themeHex,
        bgHex: bgHex,
      );
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static Future<void> _updateManifestJson({
    required String normalizedRoot,
    required String businessName,
    required String themeHex,
    required String bgHex,
  }) async {
    final manifestFile =
        File(p.normalize(p.join(normalizedRoot, 'web', 'manifest.json')));
    if (!await manifestFile.exists()) return;

    try {
      final raw = await manifestFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      decoded['name'] = businessName;
      decoded['short_name'] = businessName.length > 18
          ? businessName.substring(0, 18).trim()
          : businessName;
      decoded['theme_color'] = themeHex;
      decoded['background_color'] = bgHex;

      const encoder = JsonEncoder.withIndent('    ');
      await manifestFile.writeAsString('${encoder.convert(decoded)}\n');
    } catch (_) {
      // Preserve existing manifest if user customized it with non-JSON syntax.
    }
  }

  static String _buildBridgeBlock({
    required String prefix,
    required String themeHex,
  }) {
    return '''
  $_startMarker
  <meta name="theme-color" content="$themeHex">
  <script>
    (function () {
      var activeAudio = null;

      window.${prefix}PlayChime = function () {
        try {
          var AudioCtx = window.AudioContext || window.webkitAudioContext;
          if (!AudioCtx) return false;
          var ctx = new AudioCtx();
          var now = ctx.currentTime;
          [523.25, 659.25, 783.99].forEach(function (freq, idx) {
            var osc = ctx.createOscillator();
            var gain = ctx.createGain();
            osc.type = 'sine';
            osc.frequency.setValueAtTime(freq, now + idx * 0.08);
            gain.gain.setValueAtTime(0.001, now + idx * 0.08);
            gain.gain.exponentialRampToValueAtTime(0.12, now + idx * 0.08 + 0.02);
            gain.gain.exponentialRampToValueAtTime(0.0001, now + idx * 0.08 + 0.28);
            osc.connect(gain);
            gain.connect(ctx.destination);
            osc.start(now + idx * 0.08);
            osc.stop(now + idx * 0.08 + 0.3);
          });
          return true;
        } catch (_) {
          return false;
        }
      };

      window.${prefix}StopVoice = function () {
        try {
          if (activeAudio) {
            activeAudio.pause();
            activeAudio.currentTime = 0;
            activeAudio = null;
          }
          return true;
        } catch (_) {
          return false;
        }
      };

      window.${prefix}PlayVoice = function (clipId) {
        try {
          window.${prefix}StopVoice();
          if (!clipId) return false;
          var safeId = String(clipId).replace(/[^a-zA-Z0-9_-]/g, '');
          if (!safeId) return false;
          var audio = new Audio('assets/assets/audio/voice/' + safeId + '.mp3');
          activeAudio = audio;
          audio.onended = function () { activeAudio = null; };
          var promise = audio.play();
          if (promise && typeof promise.catch === 'function') {
            promise.catch(function () {
              activeAudio = null;
            });
          }
          return true;
        } catch (_) {
          return false;
        }
      };

      window.${prefix}NotifyPermissionStatus = function () {
        try {
          if (!('Notification' in window)) return 'unsupported';
          return Notification.permission || 'default';
        } catch (_) {
          return 'unsupported';
        }
      };

      window.${prefix}RequestNotifyPermission = function () {
        try {
          if (!('Notification' in window)) return Promise.resolve('unsupported');
          return Notification.requestPermission();
        } catch (_) {
          return Promise.resolve('denied');
        }
      };

      window.${prefix}Notify = function (title, body) {
        try {
          if (!('Notification' in window) || Notification.permission !== 'granted') {
            return false;
          }
          new Notification(String(title || ''), { body: String(body || '') });
          return true;
        } catch (_) {
          return false;
        }
      };
    })();
  </script>
  $_endMarker''';
  }

  static String _escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }
}
