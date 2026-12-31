import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../../core/localization/app_strings.dart';
import '../../wizard/models/project_config.dart';
import '../../studio/domain/screen_material.dart';
import '../../studio/domain/widget_variation.dart';
import '../../studio/models/route_node.dart';
import '../../studio/services/diagnostic_code_fix_service.dart';
import '../models/ai_execution_plan.dart';
import '../providers/ai_settings_provider.dart';
import 'project_context_snapshot_service.dart';

/// Encapsulates the output of a generated screen operation.
class GeneratedScreenResult {
  final String code;
  final String filePath;
  final String absolutePath;

  const GeneratedScreenResult({
    required this.code,
    required this.filePath,
    required this.absolutePath,
  });

  @override
  String toString() =>
      'GeneratedScreenResult(filePath: $filePath, absolutePath: $absolutePath, codeLength: ${code.length})';
}

/// Service providing AI-powered Flutter screen and widget synthesis using Google Gemini 2.5
/// with Plan-First outcome transparency and legacy offline fallback helpers.
class GeminiAiService {
  GeminiAiService._();

  static const String defaultModel = AiSettingsState.geminiFlashModel;

  static const List<String> _generationModelCascade = [
    AiSettingsState.geminiFlashModel,
    AiSettingsState.geminiProModel,
  ];

  static String _activeOutputLanguageName() {
    return tr(
      'Portuguese (PT-BR)',
      'English (US)',
      'Spanish (ES)',
    );
  }

  /// Builds an ordered, deduplicated Gemini model cascade prioritizing [preferredModel].
  static List<String> buildModelCascade([
    String? preferredModel = defaultModel,
  ]) {
    final normalized = AiSettingsState.normalizeModel(preferredModel);
    final models = <String>[normalized];
    for (final candidate in _generationModelCascade) {
      if (!models.contains(candidate)) {
        models.add(candidate);
      }
    }
    return List<String>.unmodifiable(models);
  }

  static bool _hasValidApiKey(String? apiKey) {
    if (apiKey == null) return false;
    final trimmed = apiKey.trim();
    return trimmed.isNotEmpty && trimmed != 'null' && trimmed != 'undefined';
  }

  /// Generates a complete Flutter screen widget file using Gemini 2.5 or
  /// an architectural synthesis fallback when offline or lacking an API key.
  ///
  /// Extracts compilable Dart code, writes the file to the target project directory,
  /// and returns a [GeneratedScreenResult].
  static Future<GeneratedScreenResult> generateScreen({
    required String projectPath,
    required String screenClassName,
    required String routePath,
    required String prompt,
    required PresetType preset,
    List<RouteNode>? existingRoutes,
    List<ScreenMaterialItem>? materials,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? httpClient,
  }) async {
    String rawCode = '';

    if (_hasValidApiKey(apiKey)) {
      var routeContext = '';
      if (existingRoutes != null && existingRoutes.isNotEmpty) {
        final routesSummary =
            existingRoutes.map((r) => '${r.title} (${r.path})').join(', ');
        routeContext =
            ' Known app navigation routes for context.go / context.push: $routesSummary.';
      }

      final systemPrompt =
          'You are an expert Flutter engineer. Output ONLY valid, compilable Dart code within ```dart codeblock. Screen class name: $screenClassName. Route: $routePath.$routeContext Preset: $preset. Use AppColors tokens and standard Flutter Material 3 widgets.';

      final requestPayload = {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'text':
                    '$systemPrompt\n\nUser Request / Screen Requirements:\n$prompt',
              }
            ]
          }
        ],
        'system_instruction': {
          'parts': [
            {'text': systemPrompt}
          ]
        }
      };

      final cascadeResult = await _executeGeminiCascade<String>(
        apiKey: apiKey!,
        models: buildModelCascade(preferredModel),
        requestPayload: requestPayload,
        client: httpClient,
        timeout: const Duration(seconds: 15),
        parser: (rawText) {
          final cleaned = extractDartCode(rawText);
          return cleaned.trim().isNotEmpty ? rawText : null;
        },
      );
      if (cascadeResult.value != null) {
        rawCode = cascadeResult.value!;
      }
    }

    // Fallback to architectural code synthesis generator if API key is absent, offline, or call failed
    if (rawCode.trim().isEmpty) {
      rawCode = synthesizeScreenCode(
        screenClassName: screenClassName,
        routePath: routePath,
        prompt: prompt,
        preset: preset,
        existingRoutes: existingRoutes,
        materials: materials,
      );
    }

    var cleanDartCode = extractDartCode(rawCode);
    if (cleanDartCode.trim().isEmpty) {
      cleanDartCode = synthesizeScreenCode(
        screenClassName: screenClassName,
        routePath: routePath,
        prompt: prompt,
        preset: preset,
        existingRoutes: existingRoutes,
        materials: materials,
      );
    }

    var featureFolder = screenClassName.toLowerCase().replaceAll('screen', '');
    if (featureFolder.isEmpty) {
      featureFolder = screenClassName.toLowerCase();
    }

    final relativeFilePath =
        'lib/features/$featureFolder/presentation/${screenClassName.toLowerCase()}.dart';
    final targetFile = File(p.join(projectPath, relativeFilePath));

    await targetFile.parent.create(recursive: true);
    await targetFile.writeAsString(cleanDartCode);

    return GeneratedScreenResult(
      code: cleanDartCode,
      filePath: relativeFilePath,
      absolutePath: targetFile.absolute.path,
    );
  }

  /// Extracts clean Dart code from markdown code fences (e.g. ```dart ... ```).
  static String extractDartCode(String raw) {
    final trimmed = raw.trim();
    final codeBlockRegex =
        RegExp(r'```(?:dart)?\s*([\s\S]*?)```', multiLine: true);
    final match = codeBlockRegex.firstMatch(trimmed);
    if (match != null) {
      return match.group(1)!.trim();
    }
    return trimmed;
  }

  /// Parses JSON variations from Gemini response, handling markdown fences and partial JSON.
  static List<WidgetVariation>? _parseVariationsJson(String rawText) {
    if (rawText.trim().isEmpty) return null;
    try {
      final decoded = _decodeRelaxedJson(rawText);
      if (decoded is List && decoded.isNotEmpty) {
        final results = <WidgetVariation>[];
        for (int i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is Map<String, dynamic>) {
            results.add(WidgetVariation(
              id: item['id']?.toString() ?? 'var_${i + 1}',
              title: item['title']?.toString() ??
                  tr(
                    'Variação ${i + 1}',
                    'Variation ${i + 1}',
                    'Variación ${i + 1}',
                  ),
              styleTag: item['styleTag']?.toString() ??
                  (i == 0
                      ? 'Glassmorphism Card'
                      : i == 1
                          ? 'Bento Grid Tile'
                          : 'Hero Action Banner'),
              description: item['description']?.toString() ?? '',
              dartCode: extractDartCode(item['dartCode']?.toString() ?? ''),
              techApproach: item['techApproach']?.toString() ??
                  (i == 0
                      ? 'Glassmorphism Card'
                      : i == 1
                          ? 'Bento Grid'
                          : 'Hero Action Banner'),
              icon: i == 0
                  ? Icons.auto_awesome_rounded
                  : i == 1
                      ? Icons.grid_view_rounded
                      : Icons.view_carousel_rounded,
            ));
          }
        }
        if (results.length >= 2) {
          return results;
        }
      }
    } catch (e) {
      debugPrint('GeminiAiService: Error parsing widget variations JSON: $e');
    }
    return null;
  }

  /// Generates 3 distinct widget variations using Gemini 2.5 cascade (when apiKey provided)
  /// or falls back to diverse architectural synthesis.
  static Future<List<WidgetVariation>> generateWidgetVariations({
    required String prompt,
    required PresetType preset,
    RouteNode? routeNode,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? httpClient,
  }) async {
    if (_hasValidApiKey(apiKey)) {
      final routeContext = routeNode != null
          ? ' Target screen: "${routeNode.title}" (${routeNode.path}).'
          : '';

      const systemPrompt =
          'You are an expert Flutter engineer and UI/UX designer. '
          'Given the user widget prompt, generate exactly 3 REAL, DIVERSE, PRODUCTION-GRADE Flutter widget variations in JSON format tailored to the user prompt.\n'
          'Each variation must use a distinct visual design, layout architecture, and Flutter widget composition:\n'
          '- Variation 1: Glassmorphism style (subtle borders, translucent background, refined typography, glow effects).\n'
          '- Variation 2: Bento Grid / Modern Card style (clean rounded container, pill badges, structured stats, compact layout).\n'
          '- Variation 3: Hero Action Banner style (vibrant gradients, prominent focal point, interactive action button).\n'
          'CRITICAL ANIMATION REQUIREMENT: If the user prompt asks for animations, physics, bouncing ball, pulses, bounce, or dynamic movement, you MUST output animated Flutter code (using AnimationController, CurvedAnimation, TweenAnimationBuilder, or StatefulBuilder with curves like Curves.bounceOut, Curves.elasticOut).\n'
          'Output ONLY a valid JSON array of 3 objects with keys: "id", "title", "styleTag", "description", "techApproach", "dartCode".\n'
          'Each "dartCode" MUST be a complete, self-contained, compilable Flutter widget snippet (e.g. Container(...), TweenAnimationBuilder(...), StatefulBuilder(...)). Do NOT wrap in markdown other than optional ```json.';

      final requestPayload = {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'text':
                    '$systemPrompt\n\nUser Widget Prompt: "$prompt"\nPreset: ${preset.name}.$routeContext',
              }
            ]
          }
        ],
        'system_instruction': {
          'parts': [
            {'text': systemPrompt}
          ]
        }
      };

      final cascadeResult = await _executeGeminiCascade<List<WidgetVariation>>(
        apiKey: apiKey!,
        models: buildModelCascade(preferredModel),
        requestPayload: requestPayload,
        client: httpClient,
        timeout: const Duration(seconds: 15),
        parser: _parseVariationsJson,
      );
      if (cascadeResult.value != null && cascadeResult.value!.isNotEmpty) {
        return cascadeResult.value!;
      }
    }

    return synthesizeWidgetVariations(
      prompt: prompt,
      preset: preset,
      routeNode: routeNode,
    );
  }

  /// Synthesizes 3 distinct visual and structural widget variations offline.
  static List<WidgetVariation> synthesizeWidgetVariations({
    required String prompt,
    required PresetType preset,
    RouteNode? routeNode,
  }) {
    final lower = prompt.toLowerCase();

    final isProfile = lower.contains('perfil') ||
        lower.contains('profile') ||
        lower.contains('foto') ||
        lower.contains('avatar') ||
        lower.contains('usuário') ||
        lower.contains('usuario') ||
        lower.contains('user') ||
        lower.contains('bem vindo') ||
        lower.contains('bem-vindo') ||
        lower.contains('boas-vindas') ||
        lower.contains('logado');

    final isPayment = lower.contains('pix') ||
        lower.contains('pagamento') ||
        lower.contains('payment') ||
        lower.contains('cartão') ||
        lower.contains('cartao') ||
        (lower.contains('fatura') && !lower.contains('faturamento')) ||
        lower.contains('cobrança') ||
        lower.contains('cobranca');

    final isMetrics = lower.contains('métrica') ||
        lower.contains('metrica') ||
        lower.contains('lucro') ||
        lower.contains('vendas') ||
        lower.contains('analytics') ||
        lower.contains('faturamento') ||
        lower.contains('renda') ||
        lower.contains('dashboard');

    final isSearch = lower.contains('busca') ||
        lower.contains('search') ||
        lower.contains('filtro') ||
        lower.contains('pesquisa') ||
        lower.contains('procurar');

    final isCounter = lower.contains('contador') ||
        lower.contains('counter') ||
        lower.contains('increment') ||
        lower.contains('contar');

    final isBounce = lower.contains('bola') ||
        lower.contains('pingando') ||
        lower.contains('quicando') ||
        lower.contains('bounce') ||
        lower.contains('animad') ||
        lower.contains('física') ||
        lower.contains('fisica') ||
        lower.contains('pular') ||
        lower.contains('pulando');

    // -------------------------------------------------------------------------
    // 1. BOUNCING PHYSICS BALL & ANIMATIONS
    // -------------------------------------------------------------------------
    if (isBounce) {
      return [
        WidgetVariation(
          id: 'var_bounce_physics_1',
          title: 'Bouncing Physics Ball',
          styleTag: 'Physics Animation',
          description: tr(
            'Bola que fica pingando com física vertical Curves.bounceOut e sombra sincronizada no chão.',
            'Bouncing ball with vertical Curves.bounceOut physics and synchronized ground shadow.',
            'Pelota que rebota con física vertical Curves.bounceOut y sombra sincronizada en el suelo.',
          ),
          techApproach:
              'CurvedAnimation(curve: Curves.bounceOut) + Ground Shadow',
          icon: Icons.sports_soccer_rounded,
          dartCode: '''TweenAnimationBuilder<double>(
  tween: Tween<double>(begin: 0.0, end: 1.0),
  duration: const Duration(milliseconds: 1400),
  curve: Curves.bounceOut,
  builder: (context, value, child) {
    final double ballY = (1.0 - value) * -90.0;
    final double shadowScale = 0.4 + (value * 0.6);
    final double shadowOpacity = (0.2 + (value * 0.6)).clamp(0.0, 1.0);
    return Container(
      height: 190,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF141B2D).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.2),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  bottom: 12,
                  child: Container(
                    width: 56 * shadowScale,
                    height: 12 * shadowScale,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: shadowOpacity),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: shadowOpacity * 0.4),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: 24 - ballY,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [Color(0xFF818CF8), Color(0xFF4F46E5), Color(0xFF312E81)],
                        center: Alignment(-0.3, -0.4),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.55),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(Icons.sports_soccer_rounded, color: Colors.white, size: 28),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Física de Salto Real • Curves.bounceOut',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  },
)''',
        ),
        WidgetVariation(
          id: 'var_bounce_pulse_2',
          title: 'Glowing Pulse Sphere',
          styleTag: 'Neon Pulse Sphere',
          description: tr(
            'Esfera com escala animada contínua, aura neon luminosa e visual futurista.',
            'Sphere with continuous animated scaling, glowing neon aura, and futuristic styling.',
            'Esfera con escala animada continua, aura neón luminosa y estilo futurista.',
          ),
          techApproach: 'TweenAnimationBuilder + Scale & Neon Aura',
          icon: Icons.blur_on_rounded,
          dartCode: '''TweenAnimationBuilder<double>(
  tween: Tween<double>(begin: 0.85, end: 1.15),
  duration: const Duration(milliseconds: 900),
  curve: Curves.easeInOut,
  builder: (context, scale, child) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF111726),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.scale(
            scale: scale,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [Color(0xFF38BDF8), Color(0xFF0284C7), Color(0xFF0F172A)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.65),
                    blurRadius: 26 * scale,
                    spreadRadius: 4 * scale,
                  ),
                ],
              ),
              child: const Center(
                child: Icon(Icons.blur_on_rounded, color: Colors.white, size: 34),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Esfera de Pulso Neon',
            style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Escala pulsante contínua com aura holográfica',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
          ),
        ],
      ),
    );
  },
)''',
        ),
        WidgetVariation(
          id: 'var_bounce_spring_3',
          title: 'Interactive Spring Ball',
          styleTag: 'Interactive Spring Ball',
          description: tr(
            'Bola interativa que dispara salto elástico Curves.elasticOut ao toque do usuário.',
            'Interactive ball that triggers an elastic Curves.elasticOut bounce on user tap.',
            'Pelota interactiva que dispara un salto elástico Curves.elasticOut al toque del usuario.',
          ),
          techApproach: 'Tap-to-Bounce + Curves.elasticOut Physics',
          icon: Icons.touch_app_rounded,
          dartCode: '''StatefulBuilder(
  builder: (context, setState) {
    bool isBouncing = false;
    return GestureDetector(
      onTap: () => setState(() => isBouncing = !isBouncing),
      child: TweenAnimationBuilder<double>(
        key: ValueKey(isBouncing),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 750),
        curve: Curves.elasticOut,
        builder: (context, value, child) {
          final double offsetY = -35.0 * (1.0 - value);
          return Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF4338CA)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF818CF8).withValues(alpha: 0.4)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Transform.translate(
                  offset: Offset(0, offsetY),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [Color(0xFFF43F5E), Color(0xFFBE123C)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFF43F5E).withValues(alpha: 0.5),
                          blurRadius: 14,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(Icons.touch_app_rounded, color: Colors.white, size: 28),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text(
                        'Spring Ball Interativo',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14.5),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Toque no card para ativar o efeito elástico',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Toque Aqui',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  },
)''',
        ),
      ];
    }

    if (isProfile) {
      return [
        WidgetVariation(
          id: 'var_profile_glass',
          title: 'Glassmorphism Profile Card',
          styleTag: 'Glassmorphism Oval',
          description: tr(
            'Card translúcido com CircleAvatar em borda luminosa, saudação e selo de status.',
            'Translucent card with glowing CircleAvatar border, greeting, and status badge.',
            'Tarjeta translúcida con CircleAvatar de borde luminoso, saludo e insignia de estado.',
          ),
          techApproach: 'CircleAvatar + Glow + Row',
          icon: Icons.account_circle_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF141B2D).withValues(alpha: 0.85),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35), width: 1.5),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF6366F1).withValues(alpha: 0.2),
        blurRadius: 18,
        offset: const Offset(0, 4),
      ),
    ],
  ),
  child: Row(
    children: [
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [Color(0xFF6366F1), Color(0xFF38BDF8)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6366F1).withValues(alpha: 0.45),
              blurRadius: 10,
              spreadRadius: 1,
            ),
          ],
        ),
        child: const CircleAvatar(
          radius: 26,
          backgroundColor: Color(0xFF090D16),
          child: Icon(Icons.person_rounded, size: 28, color: Color(0xFFF8FAFC)),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text(
                  'Olá, Alex!',
                  style: TextStyle(
                    color: Color(0xFFF8FAFC),
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    'PRO',
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Bem-vindo de volta ao seu painel',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
      IconButton(
        onPressed: () {},
        icon: const Icon(Icons.notifications_none_rounded, color: Color(0xFF94A3B8), size: 20),
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_profile_bento',
          title: 'Bento Grid Profile Tile',
          styleTag: 'Bento Grid Profile',
          description: tr(
            'Bloco modular com ClipRRect, moldura oval, indicador online e métricas compactas.',
            'Modular tile with ClipRRect, oval frame, online indicator, and stat pills.',
            'Bloque modular con ClipRRect, marco ovalado, indicador en línea y métricas compactas.',
          ),
          techApproach: 'ClipRRect + Bento Grid',
          icon: Icons.grid_view_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF111726),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0x1FFFFFFF)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: 48,
                      height: 48,
                      color: const Color(0xFF1E293B),
                      child: const Icon(
                        Icons.person_outline_rounded,
                        size: 26,
                        color: Color(0xFF38BDF8),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF111726), width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Usuário Conectado',
                    style: TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Online agora',
                    style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF38BDF8).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.bolt_rounded, size: 14, color: Color(0xFF38BDF8)),
                SizedBox(width: 4),
                Text(
                  'Nível 12',
                  style: TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF141B2D),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: const [
            Text('Projetos: 14', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            Text('Tarefas: 38', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            Text('Pontos: 1.250', style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_profile_hero',
          title: tr(
            'Banner Hero de Boas-Vindas',
            'Welcome Hero Banner',
            'Banner Hero de Bienvenida',
          ),
          styleTag: 'Hero Banner',
          description: tr(
            'Banner com gradiente de destaque, moldura de avatar realçada e botão de ação.',
            'Accent gradient banner with highlighted avatar frame and action button.',
            'Banner con degradado destacado, marco de avatar resaltado y botón de acción.',
          ),
          techApproach: 'Gradient Container + Action Button',
          icon: Icons.view_carousel_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFF4F46E5), Color(0xFF7C3AED), Color(0xFF06B6D4)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(20),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF4F46E5).withValues(alpha: 0.35),
        blurRadius: 18,
        offset: const Offset(0, 5),
      ),
    ],
  ),
  child: Row(
    children: [
      Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.3),
        ),
        child: const CircleAvatar(
          radius: 26,
          backgroundColor: Colors.white,
          child: Icon(Icons.person_rounded, size: 30, color: Color(0xFF4F46E5)),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              'Bem-vindo de volta!',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 3),
            Text(
              'Pronto para criar novidades hoje?',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      ElevatedButton(
        onPressed: () {},
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF4F46E5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          elevation: 0,
        ),
        child: const Text('Acessar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    ],
  ),
)''',
        ),
      ];
    }

    if (isPayment) {
      return [
        WidgetVariation(
          id: 'var_payment_1',
          title: tr(
            'Card Pix Copia e Cola',
            'Pix Copy-and-Paste Card',
            'Tarjeta Pix Copiar y Pegar',
          ),
          styleTag: 'Glassmorphism Card',
          description: tr(
            'Card translúcido com chave Pix Copia e Cola, badge instantâneo e taxa zero.',
            'Translucent card with Pix copy-and-paste key, instant badge, and zero fee.',
            'Tarjeta translúcida con clave Pix para copiar y pegar, insignia instantánea y cero comisión.',
          ),
          techApproach: 'CircleAvatar + Glow + Row',
          icon: Icons.pix_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF141B2D).withValues(alpha: 0.9),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.35)),
  ),
  child: Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.pix_rounded, color: Color(0xFF10B981), size: 28),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Pagamento via Pix', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 15)),
            SizedBox(height: 2),
            Text('Chave: contato@flrd.dev', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          ],
        ),
      ),
      IconButton(
        onPressed: () {},
        icon: const Icon(Icons.copy_rounded, color: Color(0xFF10B981), size: 20),
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_payment_2',
          title: tr(
            'Seletor de Cartão de Crédito',
            'Credit Card Radio Tile',
            'Selector de Tarjeta de Crédito',
          ),
          styleTag: 'Hero Credit Card Tile',
          description: tr(
            'Tile de seleção de cartão com bandeira, número mascarado e botão de seleção ativo.',
            'Card selector tile with brand icon, masked number, and selected radio button.',
            'Bloque selector de tarjeta con marca, número enmascarado y opción seleccionada.',
          ),
          techApproach: 'RadioListTile + Chip EMV Badge',
          icon: Icons.credit_card_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF141B2D).withValues(alpha: 0.9),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF6366F1).withValues(alpha: 0.15),
        blurRadius: 14,
        offset: const Offset(0, 3),
      ),
    ],
  ),
  child: Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.credit_card_rounded, color: Colors.white, size: 24),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Mastercard •••• 4289', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 14.5)),
            SizedBox(height: 2),
            Text('Expira em 08/29 • Débito e Crédito', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
          ],
        ),
      ),
      Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF6366F1),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: const Icon(Icons.check, size: 14, color: Colors.white),
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_payment_3',
          title: 'Bento Payment Method Grid',
          styleTag: 'Bento Grid Tile',
          description: tr(
            'Grade modular Bento Grid com opções Pix, Cartão e Boleto organizadas visualmente.',
            'Modular Bento Grid with Pix, Card, and Bank Slip options arranged visually.',
            'Cuadrícula modular Bento Grid con opciones Pix, Tarjeta y Boleto organizadas visualmente.',
          ),
          techApproach: 'ClipRRect + Bento Grid',
          icon: Icons.grid_view_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF111726),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0x1FFFFFFF)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Métodos de Pagamento',
        style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 14),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
              ),
              child: Column(
                children: const [
                  Icon(Icons.pix_rounded, color: Color(0xFF10B981), size: 24),
                  SizedBox(height: 6),
                  Text('Pix (0%)', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 11)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF141B2D),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
              ),
              child: Column(
                children: const [
                  Icon(Icons.credit_card_rounded, color: Color(0xFF818CF8), size: 24),
                  SizedBox(height: 6),
                  Text('Cartão', style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 11)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF141B2D),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF64748B).withValues(alpha: 0.3)),
              ),
              child: Column(
                children: const [
                  Icon(Icons.receipt_long_rounded, color: Color(0xFF94A3B8), size: 24),
                  SizedBox(height: 6),
                  Text('Boleto', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  ),
)''',
        ),
      ];
    }

    if (isMetrics) {
      String metricTitle = 'Faturamento & Lucro';
      if (lower.contains('faturamento') &&
          lower.contains('mensal') &&
          lower.contains('lucro')) {
        metricTitle = 'Faturamento Mensal & Lucro';
      } else if (lower.contains('faturamento') && lower.contains('lucro')) {
        metricTitle = 'Faturamento & Lucro';
      } else if (lower.contains('faturamento')) {
        metricTitle = 'Faturamento Mensal';
      } else if (lower.contains('lucro')) {
        metricTitle = 'Lucro Líquido';
      } else if (lower.contains('financeiro')) {
        metricTitle = 'Painel Financeiro';
      }

      return [
        WidgetVariation(
          id: 'var_metrics_1',
          title: '$metricTitle KPI Card',
          styleTag: 'Glassmorphism KPI',
          description: tr(
            'Card translúcido KPI com indicador de crescimento percentual e sparkline.',
            'Translucent KPI card with percentage growth indicator and sparkline.',
            'Tarjeta KPI translúcida con indicador de crecimiento porcentual y minigráfico.',
          ),
          techApproach: 'CircleAvatar + Glow + Row',
          icon: Icons.trending_up_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF141B2D).withValues(alpha: 0.9),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
  ),
  child: Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF6366F1).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.insights_rounded, color: Color(0xFF38BDF8), size: 26),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('$metricTitle', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            SizedBox(height: 2),
            Text('R\$ 48.920,00', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.arrow_upward_rounded, color: Color(0xFF10B981), size: 13),
            SizedBox(width: 3),
            Text('+24.8%', style: TextStyle(color: Color(0xFF10B981), fontSize: 11, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_metrics_2',
          title: '$metricTitle Bento Tile',
          styleTag: 'Bento Grid Tile',
          description: tr(
            'Grid Bento com 3 métricas-chave divididas em blocos modulares de alta legibilidade.',
            'Bento Grid with 3 key metrics organized into high-legibility modular blocks.',
            'Cuadrícula Bento con 3 métricas clave divididas en bloques modulares de alta legibilidad.',
          ),
          techApproach: 'ClipRRect + Bento Grid',
          icon: Icons.bar_chart_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF111726),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0x1FFFFFFF)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: const [
          Text('$metricTitle', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 14)),
          Icon(Icons.more_horiz_rounded, color: Color(0xFF64748B), size: 18),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF141B2D), borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Vendas', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                  SizedBox(height: 3),
                  Text('1.420', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF141B2D), borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Margem', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                  SizedBox(height: 3),
                  Text('38.2%', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF141B2D), borderRadius: BorderRadius.circular(10)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Lucro', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                  SizedBox(height: 3),
                  Text('R\$ 18k', style: TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold, fontSize: 15)),
                ],
              ),
            ),
          ),
        ],
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_metrics_3',
          title: 'Hero $metricTitle Banner',
          styleTag: 'Hero Action Banner',
          description: tr(
            'Banner hero consolidado com gradiente e botão direto para download de relatórios.',
            'Consolidated hero banner with gradient styling and direct report download button.',
            'Banner hero consolidado con degradado y botón directo para descargar informes.',
          ),
          techApproach: 'Gradient Container + Action Button',
          icon: Icons.insights_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFF1E1B4B), Color(0xFF312E81), Color(0xFF4338CA)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
  ),
  child: Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Faturamento Total Acumulado', style: TextStyle(color: Colors.white70, fontSize: 12)),
            SizedBox(height: 4),
            Text('R\$ 284.150,00', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
      ),
      ElevatedButton.icon(
        onPressed: () {},
        icon: const Icon(Icons.file_download_outlined, size: 16),
        label: const Text('Exportar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF6366F1),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          elevation: 0,
        ),
      ),
    ],
  ),
)''',
        ),
      ];
    }

    if (isSearch) {
      return [
        WidgetVariation(
          id: 'var_search_1',
          title: tr(
            'Barra de Busca Glassmorphism',
            'Glassmorphism Search Bar',
            'Barra de Búsqueda Glassmorphism',
          ),
          styleTag: 'Glassmorphism Card',
          description: tr(
            'Barra de pesquisa em vidro escuro com ícone integrado e filtro rápido.',
            'Dark glass search bar with integrated icon and quick filter.',
            'Barra de búsqueda en cristal oscuro con ícono integrado y filtro rápido.',
          ),
          techApproach: 'TextField + Glass Container',
          icon: Icons.search_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  decoration: BoxDecoration(
    color: const Color(0xFF141B2D).withValues(alpha: 0.85),
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
  ),
  child: Row(
    children: const [
      Icon(Icons.search_rounded, color: Color(0xFF38BDF8), size: 22),
      SizedBox(width: 10),
      Expanded(
        child: TextField(
          decoration: InputDecoration(
            hintText: 'Pesquise por nome, tag ou categoria...',
            hintStyle: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            border: InputBorder.none,
            isDense: true,
          ),
          style: TextStyle(color: Color(0xFFF8FAFC), fontSize: 13),
        ),
      ),
      Icon(Icons.mic_none_rounded, color: Color(0xFF94A3B8), size: 20),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_search_2',
          title: tr(
            'Bento Grid de Filtros e Busca',
            'Bento Grid Search & Filters',
            'Bento Grid de Filtros y Búsqueda',
          ),
          styleTag: 'Bento Grid Tile',
          description: tr(
            'Grid modular com chips de categorias e contador de itens encontrados.',
            'Modular grid with category chips and matching items counter.',
            'Cuadrícula modular con chips de categorías y contador de elementos encontrados.',
          ),
          techApproach: 'ClipRRect + Bento Grid',
          icon: Icons.tune_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: const Color(0xFF111726),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0x1FFFFFFF)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: const [
          Text('Filtros Populares', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 13)),
          Text('128 resultados', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
        ],
      ),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFF6366F1), borderRadius: BorderRadius.circular(8)),
              child: const Text('Todos', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFF141B2D), borderRadius: BorderRadius.circular(8)),
              child: const Text('Recentes', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFF141B2D), borderRadius: BorderRadius.circular(8)),
              child: const Text('Favoritos', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
            ),
          ],
        ),
      ),
    ],
  ),
)''',
        ),
        WidgetVariation(
          id: 'var_search_3',
          title: 'Hero Search Action Banner',
          styleTag: 'Hero Action Banner',
          description: tr(
            'Cabeçalho dinâmico com campo amplo de busca, gradiente de destaque e tags de filtro.',
            'Dynamic header with wide search field, accent gradient, and filter tags.',
            'Encabezado dinámico con campo amplio de búsqueda, degradado destacado y etiquetas de filtro.',
          ),
          techApproach: 'Gradient Container + Action Button',
          icon: Icons.filter_list_rounded,
          dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
    ),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.35)),
  ),
  child: Row(
    children: [
      Expanded(
        child: Row(
          children: const [
            Icon(Icons.search_rounded, color: Color(0xFF38BDF8), size: 22),
            SizedBox(width: 10),
            Text('Buscar no sistema...', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF38BDF8),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text('Filtrar', style: TextStyle(color: Color(0xFF090D16), fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    ],
  ),
)''',
        ),
      ];
    }

    // -------------------------------------------------------------------------
    // 6. INTERACTIVE COUNTER WIDGETS
    // -------------------------------------------------------------------------
    if (isCounter) {
      return [
        WidgetVariation(
          id: 'var_counter_1',
          title: 'Stepper Counter Glassmorphism',
          styleTag: 'Glassmorphism Stepper',
          description: tr(
            'Contador interativo com botões de incremento/decremento e indicador de quantidade.',
            'Interactive counter with increment/decrement buttons and quantity indicator.',
            'Contador interactivo con botones de incremento/decremento e indicador de cantidad.',
          ),
          techApproach: 'StatefulBuilder + Stepper Controls',
          icon: Icons.exposure_rounded,
          dartCode: '''StatefulBuilder(
  builder: (context, setState) {
    int counter = 1;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF141B2D).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: const [
              Icon(Icons.inventory_2_outlined, color: Color(0xFF38BDF8), size: 22),
              SizedBox(width: 10),
              Text(
                'Quantidade:',
                style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() { if (counter > 0) counter--; }),
                icon: const Icon(Icons.remove_circle_outline_rounded, color: Color(0xFF94A3B8), size: 22),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
                ),
                child: Text(
                  '\$counter',
                  style: const TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => counter++),
                icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF10B981), size: 22),
              ),
            ],
          ),
        ],
      ),
    );
  },
)''',
        ),
        WidgetVariation(
          id: 'var_counter_2',
          title: 'Bento Goal Counter Tile',
          styleTag: 'Bento Grid Goal Counter',
          description: tr(
            'Tile modular com meta numérica, barra de progresso calculada e botões de atalho (+1, +5).',
            'Modular tile with numeric target, computed progress bar, and shortcut buttons (+1, +5).',
            'Bloque modular con meta numérica, barra de progreso calculada y botones rápidos (+1, +5).',
          ),
          techApproach: 'StatefulBuilder + Progress Bar',
          icon: Icons.sports_score_rounded,
          dartCode: '''StatefulBuilder(
  builder: (context, setState) {
    int count = 15;
    const int target = 50;
    final double progress = (count / target).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111726),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Meta Diária', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 14)),
              Text('\$count de \$target', style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: const Color(0xFF1E293B),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF38BDF8)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => setState(() => count = (count + 1).clamp(0, target)),
                child: const Text('+1'),
              ),
              const SizedBox(width: 6),
              ElevatedButton(
                onPressed: () => setState(() => count = (count + 5).clamp(0, target)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF38BDF8),
                  foregroundColor: const Color(0xFF090D16),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('+5', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  },
)''',
        ),
        WidgetVariation(
          id: 'var_counter_3',
          title: 'Hero Interactive Counter Banner',
          styleTag: 'Hero Action Counter',
          description: tr(
            'Banner de destaque com contador em tempo real, gradiente dinâmico e controle de zerar.',
            'Featured banner with real-time counter, dynamic gradient, and reset control.',
            'Banner destacado con contador en tiempo real, degradado dinámico y control de reinicio.',
          ),
          techApproach: 'StatefulBuilder + Hero Banner',
          icon: Icons.view_carousel_rounded,
          dartCode: '''StatefulBuilder(
  builder: (context, setState) {
    int total = 42;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F46E5).withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '\$total',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 24),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('Contador de Ações', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                SizedBox(height: 2),
                Text('Clique em adicionar para somar', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () => setState(() => total++),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF4F46E5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              elevation: 0,
            ),
            child: const Text('+ Somar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        ],
      ),
    );
  },
)''',
        ),
      ];
    }

    // -------------------------------------------------------------------------
    // 7. CUSTOM KEYWORD-AWARE PROMPT SYNTHESIS
    // -------------------------------------------------------------------------
    final stopWords = {
      'um',
      'uma',
      'uns',
      'umas',
      'o',
      'a',
      'os',
      'as',
      'de',
      'do',
      'da',
      'dos',
      'das',
      'com',
      'para',
      'em',
      'no',
      'na',
      'nos',
      'nas',
      'por',
      'sem',
      'sobre',
      'e',
      'ou',
      'que',
      'se',
      'seu',
      'sua',
      'meu',
      'minha',
      'card',
      'widget',
      'tela',
      'caixa',
      'caixinha',
    };
    final words = prompt
        .split(RegExp(r'\s+'))
        .map((w) =>
            w.replaceAll(RegExp(r'[^a-zA-Z0-9áéíóúÁÉÍÓÚãõÃÕâêîôûÂÊÎÔÛçÇ]'), ''))
        .where((w) => w.length > 2 && !stopWords.contains(w.toLowerCase()))
        .toList();

    String smartTitle =
        prompt.length > 24 ? '${prompt.substring(0, 24)}...' : prompt;
    if (words.isNotEmpty) {
      smartTitle = words.take(3).map((w) {
        if (w.isEmpty) return '';
        return '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';
      }).join(' ');
    }

    return [
      WidgetVariation(
        id: 'var_custom_1',
        title: '$smartTitle Glass Card',
        styleTag: 'Glassmorphism Card',
        description: tr(
          'Card translúcido com borda sutil neon e layout refinado para $smartTitle.',
          'Translucent card with subtle neon border and refined layout for $smartTitle.',
          'Tarjeta translúcida con borde neón sutil y diseño refinado para $smartTitle.',
        ),
        techApproach: 'CircleAvatar + Glow + Row',
        icon: Icons.auto_awesome_rounded,
        dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF141B2D).withValues(alpha: 0.85),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
  ),
  child: Row(
    children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF6366F1).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.auto_awesome_rounded, color: Color(0xFF38BDF8), size: 22),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('$smartTitle', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 15)),
            SizedBox(height: 2),
            Text('Componente customizado com IA', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
          ],
        ),
      ),
    ],
  ),
)''',
      ),
      WidgetVariation(
        id: 'var_custom_2',
        title: '$smartTitle Bento Tile',
        styleTag: 'Bento Grid Tile',
        description: tr(
          'Layout modular Bento Grid com bordas arredondadas e organização compacta.',
          'Modular Bento Grid layout with rounded corners and compact organization.',
          'Diseño modular Bento Grid con bordes redondeados y organización compacta.',
        ),
        techApproach: 'ClipRRect + Bento Grid',
        icon: Icons.grid_view_rounded,
        dartCode: '''Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFF111726),
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0x1FFFFFFF)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: const [
      Text('$smartTitle', style: TextStyle(color: Color(0xFFF8FAFC), fontWeight: FontWeight.bold, fontSize: 14)),
      SizedBox(height: 6),
      Text('Visual modular, responsivo e contextual.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
    ],
  ),
)''',
      ),
      WidgetVariation(
        id: 'var_custom_3',
        title: '$smartTitle Hero Banner',
        styleTag: 'Hero Action Banner',
        description: tr(
          'Banner imersivo com gradiente de alta energia e botão de ação interativo.',
          'Immersive banner with vibrant gradient and interactive action button.',
          'Banner inmersivo con degradado vibrante y botón de acción interactivo.',
        ),
        techApproach: 'Gradient Container + Action Button',
        icon: Icons.view_carousel_rounded,
        dartCode: '''Container(
  padding: const EdgeInsets.all(18),
  decoration: BoxDecoration(
    gradient: const LinearGradient(
      colors: [Color(0xFF4F46E5), Color(0xFF06B6D4)],
    ),
    borderRadius: BorderRadius.circular(18),
  ),
  child: Row(
    children: [
      Expanded(
        child: Text('$smartTitle', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
      ),
      ElevatedButton(
        onPressed: () {},
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF4F46E5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          elevation: 0,
        ),
        child: const Text('Executar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    ],
  ),
)''',
      ),
    ];
  }

  /// Generates clean, architectural, compilable Dart code adhering to the FLRD Obsidian Glass design
  /// system and the selected project architecture preset.
  static String synthesizeScreenCode({
    required String screenClassName,
    required String routePath,
    required String prompt,
    required PresetType preset,
    List<RouteNode>? existingRoutes,
    List<ScreenMaterialItem>? materials,
  }) {
    final featureName = screenClassName.replaceAll('Screen', '');
    final displayTitle = featureName.isEmpty ? 'Custom' : featureName;
    final routesComment = (existingRoutes != null && existingRoutes.isNotEmpty)
        ? '\n/// App Navigation Routes: ${existingRoutes.map((r) => "${r.title} (${r.path})").join(", ")}'
        : '';

    // Format multi-line prompts so every line starts with '/// ', ensuring valid Dart doc comments
    final formattedPromptComment = prompt.split('\n').map((line) {
      final trimmed = line.trimRight();
      return trimmed.isEmpty ? '///' : '/// $trimmed';
    }).join('\n');

    final cleanDescription = _extractCleanDescription(prompt, displayTitle);
    final escapedCleanDesc = _escape(cleanDescription);

    // Resolve effective materials from argument or parse from prompt
    final effectiveMaterials = (materials != null && materials.isNotEmpty)
        ? materials
        : _parseMaterialsFromPrompt(prompt);

    final materialsDirectives = effectiveMaterials
        .map((m) => '${m.label} ${m.hint ?? ""} ${m.note ?? ""}')
        .join(' ');
    final fullDirectiveContext = '$prompt $materialsDirectives'.toLowerCase();

    // Directive checks:
    // a) Title cycling / random dynamic title
    final hasDynamicTitle = fullDirectiveContext.contains('trocando de nome') ||
        fullDirectiveContext.contains('troca de nome') ||
        fullDirectiveContext.contains('trocar de nome') ||
        fullDirectiveContext.contains('trocar nome') ||
        fullDirectiveContext.contains('mudar nome') ||
        fullDirectiveContext.contains('aleatoriamente') ||
        fullDirectiveContext.contains('random') ||
        (fullDirectiveContext.contains('troca') &&
            !fullDirectiveContext.contains('cor')) ||
        (fullDirectiveContext.contains('nome') &&
            (fullDirectiveContext.contains('troca') ||
                fullDirectiveContext.contains('alternar') ||
                fullDirectiveContext.contains('ciclo') ||
                fullDirectiveContext.contains('aleat') ||
                fullDirectiveContext.contains('appbar') ||
                fullDirectiveContext.contains('título') ||
                fullDirectiveContext.contains('titulo'))) ||
        effectiveMaterials.any((m) =>
            m.note != null &&
            (m.note!.toLowerCase().contains('nome') ||
                m.note!.toLowerCase().contains('troca') ||
                m.note!.toLowerCase().contains('random') ||
                m.note!.toLowerCase().contains('aleatoriamente')));

    // b) Centered alignment
    final isCentered = fullDirectiveContext.contains('centralizado') ||
        fullDirectiveContext.contains('centralizar') ||
        fullDirectiveContext.contains('meio da tela') ||
        fullDirectiveContext.contains('center') ||
        fullDirectiveContext.contains('central');

    // c) Color toggle
    final hasColorToggle = fullDirectiveContext.contains('trocar de cor') ||
        fullDirectiveContext.contains('troque de cor') ||
        fullDirectiveContext.contains('mudar de cor') ||
        fullDirectiveContext.contains('muda de cor') ||
        fullDirectiveContext.contains('troca de cor') ||
        fullDirectiveContext.contains('cor') ||
        fullDirectiveContext.contains('azul');

    // d) Filter body materials
    final bodyMaterials = effectiveMaterials
        .where((m) => m.type != ScreenMaterialType.appBar)
        .toList();

    final materialCardsCode = bodyMaterials
        .map((m) => _buildObsidianCardForMaterial(
              m,
              isCentered: isCentered,
              hasColorToggle: hasColorToggle,
            ))
        .where((code) => code.trim().isNotEmpty)
        .join('\n              const SizedBox(height: 16),\n              ');

    final materialsSection = materialCardsCode.isNotEmpty
        ? '''const SizedBox(height: 20),
              // Obsidian Materials
              $materialCardsCode,'''
        : '';

    final appBarWidget = hasDynamicTitle
        ? '''appBar: AppBar(
        title: InkWell(
          onTap: () {
            setState(() {
              _titleIndex = (_titleIndex + 1) % _titles.length;
            });
          },
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _titles[_titleIndex],
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.shuffle_rounded,
                  size: 16,
                  color: AppColors.secondary,
                ),
              ],
            ),
          ),
        ),
        backgroundColor: AppColors.backgroundSecondary,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),'''
        : '''appBar: AppBar(
        title: const Text(
          '$displayTitle',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppColors.backgroundSecondary,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),''';

    final headerCardCode = isCentered
        ? '''Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A6366F1),
                      blurRadius: 16,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Center(child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.auto_awesome_rounded,
                              color: AppColors.secondary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const Text(
                                '$displayTitle Module',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Route: $routePath',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(child: Text(
                        '$escapedCleanDesc',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              )'''
        : '''Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A6366F1),
                      blurRadius: 16,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: AppColors.secondary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '$displayTitle Module',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Route: $routePath',
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$escapedCleanDesc',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              )''';

    final interactiveCardCode = isCentered
        ? '''Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Center(child: Text(
                        'Ações e Controles',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ${hasColorToggle ? '_buttonColor' : 'AppColors.primary'},
                          foregroundColor: AppColors.textPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isLoading ? null : _handlePrimaryAction,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.textPrimary,
                                ),
                              )
                            : const Icon(Icons.bolt_rounded),
                        label: Text(
                          _isLoading ? 'Processando...' : 'Executar $displayTitle',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              )'''
        : '''Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ações e Controles',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ${hasColorToggle ? '_buttonColor' : 'AppColors.primary'},
                        foregroundColor: AppColors.textPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _isLoading ? null : _handlePrimaryAction,
                      icon: _isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.textPrimary,
                              ),
                            )
                          : const Icon(Icons.bolt_rounded),
                      label: Text(
                        _isLoading ? 'Processando...' : 'Executar $displayTitle',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              )''';

    return '''import 'package:flutter/material.dart';

/// Obsidian Glass Color Tokens for $screenClassName
class AppColors {
  static const Color background = Color(0xFF090D16);
  static const Color backgroundSecondary = Color(0xFF0D121F);
  static const Color surface = Color(0xFF111726);
  static const Color surfaceCard = Color(0xFF141B2D);
  static const Color border = Color(0x1FFFFFFF);
  static const Color primary = Color(0xFF6366F1);
  static const Color secondary = Color(0xFF38BDF8);
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color success = Color(0xFF10B981);
}

/// Generated by FLRD AI Screen Studio
/// Route: $routePath
/// Preset: ${preset.name} (${preset.tagline})$routesComment
///
$formattedPromptComment
class $screenClassName extends StatefulWidget {
  const $screenClassName({super.key});

  @override
  State<$screenClassName> createState() => _${screenClassName}State();
}

class _${screenClassName}State extends State<$screenClassName> {
  bool _isLoading = false;
  final TextEditingController _textController = TextEditingController();
  bool _obscurePassword = true;
  bool _switchValue = true;
  bool _checkboxValue = true;
  ${hasColorToggle ? "Color _buttonColor = AppColors.primary;\n  " : ""}${hasDynamicTitle ? """int _titleIndex = 0;
  final List<String> _titles = const [
    '$displayTitle',
    'Explorar',
    'Novidades',
    'Destaques',
  ];
  """ : ""}
  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _handlePrimaryAction() async {
    setState(() {
      _isLoading = true;
      ${hasColorToggle ? "_buttonColor = _buttonColor == AppColors.primary ? AppColors.secondary : AppColors.primary;" : ""}
    });
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() => _isLoading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: const [
            Icon(Icons.check_circle_rounded, color: AppColors.success),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                '$displayTitle ação executada com sucesso!',
                style: TextStyle(color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.surfaceCard,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      $appBarWidget
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: ${isCentered ? 'CrossAxisAlignment.center' : 'CrossAxisAlignment.stretch'},
            children: [
              // Header Card
              $headerCardCode,
              $materialsSection
              const SizedBox(height: 20),

              // Interactive Card
              $interactiveCardCode,
            ],
          ),
        ),
      ),
    );
  }
}
''';
  }

  static String _extractCleanDescription(String prompt, String displayTitle) {
    final fluxoRegex = RegExp(
      r'(?:Descrição do fluxo|Flow description|Descripción del flujo):\s*([^\r\n]+)',
      caseSensitive: false,
    );
    final match = fluxoRegex.firstMatch(prompt);
    if (match != null) {
      final desc = match.group(1)?.trim();
      if (desc != null && desc.isNotEmpty) {
        return desc;
      }
    }
    final trimmed = prompt.trim();
    final lowerTrimmed = trimmed.toLowerCase();
    if (!trimmed.contains('\n') &&
        !trimmed.contains('###') &&
        !lowerTrimmed.contains('crie uma tela') &&
        !lowerTrimmed.contains('create a complete') &&
        !lowerTrimmed.contains('crea una pantalla') &&
        trimmed.length <= 120 &&
        trimmed.isNotEmpty) {
      return trimmed;
    }
    return tr(
      '$displayTitle - Módulo interativo e responsivo',
      '$displayTitle - Interactive responsive module',
      '$displayTitle - Módulo interactivo y responsivo',
    );
  }

  static String _escape(String text) {
    return text.replaceAll("'", r"\'").replaceAll(r"$", r"\$");
  }

  static List<ScreenMaterialItem> _parseMaterialsFromPrompt(String prompt) {
    final list = <ScreenMaterialItem>[];
    final lines = prompt.split('\n');
    final regex = RegExp(r'^\s*\d+\.\s+([^:]+):\s*(.+)$');
    for (final line in lines) {
      final match = regex.firstMatch(line);
      if (match != null) {
        final category = match.group(1)!.trim().toLowerCase();
        final details = match.group(2)!.trim();

        String? note;
        final noteMatch = RegExp(
          r'\((?:Nota do Usu[aá]rio|User Note|Nota del Usuario):\s*["“](.+?)["”]\)',
          caseSensitive: false,
        ).firstMatch(details);
        if (noteMatch != null) {
          note = noteMatch.group(1);
        }

        String label = tr('Componente', 'Component', 'Componente');
        final labelMatch = RegExp(
          r'(?:Título|Titulo|Title|Rótulo|Rotulo|Label|Etiqueta)?\s*["“](.+?)["”]',
          caseSensitive: false,
        ).firstMatch(details);
        if (labelMatch != null) {
          label = labelMatch.group(1)!;
        }

        String? hint;
        final hintMatch = RegExp(
          r'(?:placeholder|texto de ayuda)\s*["“](.+?)["”]',
          caseSensitive: false,
        ).firstMatch(details);
        if (hintMatch != null) {
          hint = hintMatch.group(1);
        }

        ScreenMaterialType type = ScreenMaterialType.containerCard;
        if (category.contains('appbar') ||
            category.contains('barra superior') ||
            category.contains('top bar')) {
          type = ScreenMaterialType.appBar;
        } else if (category.contains('header') ||
            category.contains('destaque') ||
            category.contains('destacado') ||
            category.contains('título de destaque')) {
          type = ScreenMaterialType.headerText;
        } else if (category.contains('subtítulo') ||
            category.contains('subtitulo') ||
            category.contains('subtitle')) {
          type = ScreenMaterialType.subtitleText;
        } else if (category.contains('senha') ||
            category.contains('password') ||
            category.contains('contraseña') ||
            category.contains('contrasena')) {
          type = ScreenMaterialType.passwordInput;
        } else if (category.contains('texto') ||
            category.contains('text field') ||
            category.contains('input') ||
            category.contains('campo')) {
          type = ScreenMaterialType.textInput;
        } else if (category.contains('social')) {
          type = ScreenMaterialType.socialButton;
        } else if (category.contains('secundário') ||
            category.contains('secundario') ||
            category.contains('secondary')) {
          type = ScreenMaterialType.secondaryButton;
        } else if (category.contains('botão') ||
            category.contains('botao') ||
            category.contains('botón') ||
            category.contains('boton') ||
            category.contains('button')) {
          type = ScreenMaterialType.primaryButton;
        } else if (category.contains('switch') ||
            category.contains('interruptor')) {
          type = ScreenMaterialType.switchTile;
        } else if (category.contains('checkbox') ||
            category.contains('casilla')) {
          type = ScreenMaterialType.checkboxTile;
        } else if (category.contains('ícone') ||
            category.contains('icone') ||
            category.contains('ícono') ||
            category.contains('icono') ||
            category.contains('icon')) {
          type = ScreenMaterialType.icon;
        } else if (category.contains('card') ||
            category.contains('container') ||
            category.contains('tarjeta') ||
            category.contains('contenedor')) {
          type = ScreenMaterialType.containerCard;
        }

        list.add(ScreenMaterialItem(
          id: 'parsed_mat_${list.length}',
          type: type,
          label: label,
          hint: hint,
          note: note,
        ));
      }
    }
    return list;
  }

  static String _buildObsidianCardForMaterial(
    ScreenMaterialItem item, {
    required bool isCentered,
    required bool hasColorToggle,
  }) {
    final noteComment = (item.note != null && item.note!.trim().isNotEmpty)
        ? '/// Note: ${_escape(item.note!.trim().replaceAll(RegExp(r"[\r\n]+"), " "))}\n              '
        : '';
    final alignCenter =
        isCentered ? 'CrossAxisAlignment.center' : 'CrossAxisAlignment.start';
    final textAlign = isCentered ? 'TextAlign.center' : 'TextAlign.start';

    switch (item.type) {
      case ScreenMaterialType.appBar:
        return '';
      case ScreenMaterialType.headerText:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: $alignCenter,
                  children: [
                    Text(
                      '${_escape(item.label)}',
                      textAlign: $textAlign,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),''';
      case ScreenMaterialType.subtitleText:
        return '''${noteComment}Container(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  '${_escape(item.label)}',
                  textAlign: $textAlign,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ),''';
      case ScreenMaterialType.textInput:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(18.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_escape(item.label)}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _textController,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: '${_escape(item.hint ?? "Digite aqui...")}',
                        hintStyle: const TextStyle(color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.edit_note_rounded, color: AppColors.secondary),
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),''';
      case ScreenMaterialType.passwordInput:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(18.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_escape(item.label)}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      obscureText: _obscurePassword,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: '${_escape(item.hint ?? "••••••••")}',
                        hintStyle: const TextStyle(color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.secondary),
                        suffixIcon: IconButton(
                          icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility, color: AppColors.textMuted),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),''';
      case ScreenMaterialType.primaryButton:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ${hasColorToggle ? '_buttonColor' : 'AppColors.primary'},
                    foregroundColor: AppColors.textPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: ${isCentered ? 'Center(child: Text(\'${_escape(item.label)}\', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)))' : 'Row(mainAxisAlignment: MainAxisAlignment.center, children: const [Icon(Icons.bolt_rounded, size: 18), SizedBox(width: 8), Text(\'${_escape(item.label)}\', style: TextStyle(fontWeight: FontWeight.bold))])'},
                ),
              ),''';
      case ScreenMaterialType.secondaryButton:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: OutlinedButton(
                  onPressed: () {},
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: ${isCentered ? 'Center(child: Text(\'${_escape(item.label)}\', textAlign: TextAlign.center))' : 'Row(mainAxisAlignment: MainAxisAlignment.center, children: const [Icon(Icons.link_rounded, size: 18), SizedBox(width: 8), Text(\'${_escape(item.label)}\')])'},
                ),
              ),''';
      case ScreenMaterialType.socialButton:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.g_mobiledata_rounded, size: 24, color: AppColors.secondary),
                  label: Text('${_escape(item.label)}', style: const TextStyle(color: AppColors.textPrimary, fontSize: 15)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: AppColors.border),
                    backgroundColor: AppColors.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),''';
      case ScreenMaterialType.containerCard:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: $alignCenter,
                  children: [
                    Text(
                      '${_escape(item.label)}',
                      textAlign: $textAlign,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${_escape(item.hint ?? "Obsidian Card Component")}',
                      textAlign: $textAlign,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),''';
      case ScreenMaterialType.icon:
        return '''${noteComment}Container(
                padding: const EdgeInsets.all(20.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Center(
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 40,
                    color: AppColors.secondary,
                  ),
                ),
              ),''';
      case ScreenMaterialType.switchTile:
        return '''${noteComment}Container(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: SwitchListTile(
                  title: Text(
                    '${_escape(item.label)}',
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                  ),
                  value: _switchValue,
                  onChanged: (val) => setState(() => _switchValue = val),
                  activeColor: AppColors.primary,
                  contentPadding: EdgeInsets.zero,
                ),
              ),''';
      case ScreenMaterialType.checkboxTile:
        return '''${noteComment}Container(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: CheckboxListTile(
                  title: Text(
                    '${_escape(item.label)}',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                  ),
                  value: _checkboxValue,
                  onChanged: (val) => setState(() => _checkboxValue = val ?? false),
                  activeColor: AppColors.primary,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ),''';
    }
  }

  /// Generates a standalone, focused Flutter widget code snippet based on a material and note.
  static Future<String> generateWidgetSnippet({
    required ScreenMaterialItem material,
    required PresetType preset,
    RouteNode? routeNode,
    List<RouteNode>? existingRoutes,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? httpClient,
  }) async {
    String rawCode = '';

    final prompt = ScreenMaterialCodeUpdater.generateWidgetSpecificPrompt(
      material,
      routeNode: routeNode,
      existingRoutes: existingRoutes,
      preset: preset,
    );

    if (_hasValidApiKey(apiKey)) {
      final systemPrompt =
          'You are an expert Flutter engineer. Output ONLY a single, focused, standalone, and compilable Flutter widget code snippet within ```dart codeblock based on the requested component and behavioral prompt. Component: ${material.label} (${material.type.displayName}). Preset: $preset. Use AppColors tokens and standard Flutter Material 3 widgets.';

      final requestPayload = {
        'contents': [
          {
            'role': 'user',
            'parts': [
              {
                'text': '$systemPrompt\n\nWidget Requirements:\n$prompt',
              }
            ]
          }
        ],
        'system_instruction': {
          'parts': [
            {'text': systemPrompt}
          ]
        }
      };

      final cascadeResult = await _executeGeminiCascade<String>(
        apiKey: apiKey!,
        models: buildModelCascade(preferredModel),
        requestPayload: requestPayload,
        client: httpClient,
        timeout: const Duration(seconds: 15),
        parser: (rawText) {
          final cleaned = extractDartCode(rawText);
          return cleaned.trim().isNotEmpty ? rawText : null;
        },
      );
      if (cascadeResult.value != null) {
        rawCode = cascadeResult.value!;
      }
    }

    if (rawCode.trim().isEmpty) {
      rawCode = synthesizeWidgetSnippet(
        material: material,
        preset: preset,
        routeNode: routeNode,
        existingRoutes: existingRoutes,
      );
    }

    var cleanDartCode = extractDartCode(rawCode);
    if (cleanDartCode.trim().isEmpty) {
      cleanDartCode = synthesizeWidgetSnippet(
        material: material,
        preset: preset,
        routeNode: routeNode,
        existingRoutes: existingRoutes,
      );
    }

    return cleanDartCode;
  }

  /// Synthesizes a focused, standalone Flutter widget code snippet for offline or fallback usage.
  static String synthesizeWidgetSnippet({
    required ScreenMaterialItem material,
    required PresetType preset,
    RouteNode? routeNode,
    List<RouteNode>? existingRoutes,
  }) {
    final widgetName =
        _pascalCase(material.label.replaceAll(RegExp(r'[^a-zA-Z0-9]'), ''));
    final className = widgetName.isNotEmpty
        ? '${widgetName}Widget'
        : 'Custom${material.type.name}Widget';
    final userNote = material.note?.trim() ?? '';
    final noteComment = userNote.isNotEmpty ? '\n/// User Note: $userNote' : '';
    final routeComment = routeNode != null
        ? '\n/// Target Route: ${routeNode.path} (${routeNode.title})'
        : '';

    return '''import 'package:flutter/material.dart';

/// Obsidian Glass Focused Component: ${material.label} (${material.type.displayName})$routeComment$noteComment
class $className extends StatefulWidget {
  final VoidCallback? onTap;
  const $className({super.key, this.onTap});

  @override
  State<$className> createState() => _${className}State();
}

class _${className}State extends State<$className> {
  bool _isHovered = false;
  bool _isActive = true;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: _isHovered ? const Color(0xFF1E293B) : const Color(0xFF141B2D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _isHovered ? const Color(0xFF6366F1) : const Color(0x1FFFFFFF),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: InkWell(
        onTap: () {
          setState(() => _isActive = !_isActive);
          widget.onTap?.call();
        },
        onHover: (hovered) => setState(() => _isHovered = hovered),
        borderRadius: BorderRadius.circular(12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome_rounded, color: Color(0xFF38BDF8), size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${material.label}',
                    style: const TextStyle(
                      color: Color(0xFFF8FAFC),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if ('${material.hint ?? ""}'.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '${material.hint ?? ""}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            if ('$userNote'.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Custom Note',
                  style: TextStyle(color: Color(0xFF818CF8), fontSize: 11),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
''';
  }

  static String _pascalCase(String text) {
    if (text.isEmpty) return '';
    return text.split(' ').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1);
    }).join();
  }

  static const List<String> _diagnosticModelCascade = [
    AiSettingsState.geminiProModel,
    AiSettingsState.geminiFlashModel,
  ];

  // ===========================================================================
  // PLAN-FIRST & OUTCOME-TRANSPARENT GEMINI 2.5 APIS
  // ===========================================================================

  /// Plans a Flutter widget creation/modification request before codegen,
  /// returning a structured [AiExecutionPlan] grounded in [projectContext]
  /// and [userPlacementHint]. Never returns fake offline templates as AI.
  static Future<AiGenerationOutcome<AiExecutionPlan>> planWidgetCreation({
    required String prompt,
    String? userPlacementHint,
    required PresetType preset,
    RouteNode? routeNode,
    ProjectContextSnapshot? projectContext,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? client,
  }) async {
    if (!_hasValidApiKey(apiKey)) {
      return AiGenerationOutcome<AiExecutionPlan>(
        source: AiResultSource.unconfiguredKey,
        errorMessage: tr(
          'Chave Gemini API (BYOK) não configurada.',
          'Gemini API Key (BYOK) is not configured.',
          'Clave de Gemini API (BYOK) no configurada.',
        ),
      );
    }

    final trimmedPrompt = prompt.trim();
    if (trimmedPrompt.isEmpty) {
      return AiGenerationOutcome<AiExecutionPlan>(
        source: AiResultSource.error,
        errorMessage: tr(
          'Descreva o widget antes de gerar o plano de execução.',
          'Describe the widget before generating the execution plan.',
          'Describe el widget antes de generar el plan de ejecución.',
        ),
      );
    }

    final grounding = _buildProjectGroundingSection(
      preset: preset,
      routeNode: routeNode,
      projectContext: projectContext,
      userPlacementHint: userPlacementHint,
    );

    final outputLang = _activeOutputLanguageName();
    final systemPrompt =
        'You are a Principal Flutter Architect. Analyze the user request, natural-language placement hint, and ProjectContextSnapshot BEFORE writing UI code. '
        'Output ONLY a single valid JSON object representing an AiExecutionPlan with exact keys:\n'
        '{\n'
        '  "goalSummary": "concise summary of widget purpose and behavior",\n'
        '  "widgetName": "ValidPascalCaseWidgetName",\n'
        '  "architectureType": "statefulWidgetClass | statelessSnippet | fullScreen | codePatch",\n'
        '  "stateFields": ["DateTime _now", "Timer? _timer", "int _styleIndex"],\n'
        '  "interactions": ["onTap cycles visual style"],\n'
        '  "requiredImports": ["dart:async", "package:flutter/material.dart"],\n'
        '  "requiredPackages": [],\n'
        '  "placementStrategy": "separateWidgetFile | inlineInScreen | customPath",\n'
        '  "targetFilePath": "lib/.../screen.dart",\n'
        '  "extractedWidgetFilePath": "lib/.../widgets/widget_name.dart",\n'
        '  "visualAnchorDescription": "exact human-readable placement matching the target screen tree",\n'
        '  "insertionAnchorHint": "top_of_column | bottom_of_column | center_body | after_text:ExactText | before_text:ExactText"\n'
        '}\n'
        'RULES:\n'
        '1. Use architectureType "statefulWidgetClass" whenever the widget needs Timer/clock ticks, animations, user tap/click interactions, style cycling, counters, or mutable state fields.\n'
        '2. Respect installed packages and Theme.of(context) vs AppColors rules from ProjectContextSnapshot strictly.\n'
        '3. visualAnchorDescription and insertionAnchorHint MUST accurately reflect the user placement hint and the real widget tree in targetScreenSource. Anchor needle text must be unique in the screen, copied exactly, and must NOT include a trailing comma or semicolon.\n'
        '4. Write human-readable fields ("goalSummary", "interactions", "visualAnchorDescription") in $outputLang (keeping Dart identifiers, paths, and insertionAnchorHint prefixes intact).';

    final userPrompt = '''
$grounding

=== USER WIDGET REQUEST ===
$trimmedPrompt
''';

    final requestPayload = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt}
          ]
        }
      ],
      'system_instruction': {
        'parts': [
          {'text': systemPrompt}
        ]
      },
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.25,
      },
    };

    final fallbackTargetPath =
        projectContext?.targetScreenPath ?? routeNode?.filePath;

    final cascadeResult = await _executeGeminiCascade<AiExecutionPlan>(
      apiKey: apiKey!,
      models: buildModelCascade(preferredModel),
      requestPayload: requestPayload,
      client: client,
      parser: (rawText) => _parseExecutionPlanJson(
        rawText,
        fallbackTargetPath: fallbackTargetPath,
      ),
    );

    if (cascadeResult.value != null) {
      return AiGenerationOutcome<AiExecutionPlan>(
        data: cascadeResult.value,
        source: AiResultSource.liveAi,
        modelUsed: cascadeResult.modelUsed,
        plan: cascadeResult.value,
      );
    }

    return AiGenerationOutcome<AiExecutionPlan>(
      source: AiResultSource.error,
      modelUsed: cascadeResult.modelUsed,
      errorMessage: cascadeResult.errorMessage,
    );
  }

  /// Convenience alias for [planWidgetCreation] returning [AiGenerationOutcome<AiExecutionPlan>].
  static Future<AiGenerationOutcome<AiExecutionPlan>> planWidgetWithOutcome({
    required String prompt,
    String? userPlacementHint,
    required PresetType preset,
    RouteNode? routeNode,
    ProjectContextSnapshot? projectContext,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? client,
  }) {
    return planWidgetCreation(
      prompt: prompt,
      userPlacementHint: userPlacementHint,
      preset: preset,
      routeNode: routeNode,
      projectContext: projectContext,
      apiKey: apiKey,
      preferredModel: preferredModel,
      client: client,
    );
  }

  /// Generates a compile-ready [WidgetVariation] implementing an approved [AiExecutionPlan]
  /// grounded in [projectContext]. Never falls back to offline generic mockups.
  static Future<AiGenerationOutcome<WidgetVariation>> generateWidgetFromPlan({
    required AiExecutionPlan plan,
    required String originalPrompt,
    String? userPlacementHint,
    required PresetType preset,
    RouteNode? routeNode,
    ProjectContextSnapshot? projectContext,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? client,
  }) async {
    if (!_hasValidApiKey(apiKey)) {
      return AiGenerationOutcome<WidgetVariation>(
        source: AiResultSource.unconfiguredKey,
        errorMessage: tr(
          'Chave Gemini API (BYOK) não configurada.',
          'Gemini API Key (BYOK) is not configured.',
          'Clave de Gemini API (BYOK) no configurada.',
        ),
        plan: plan,
      );
    }

    final grounding = _buildProjectGroundingSection(
      preset: preset,
      routeNode: routeNode,
      projectContext: projectContext,
      userPlacementHint: userPlacementHint,
    );
    final planJson = const JsonEncoder.withIndent('  ').convert(plan.toJson());
    final widgetClassName = plan.sanitizedWidgetName;
    final outputLang = _activeOutputLanguageName();

    final systemPrompt =
        'You are a Principal Flutter Engineer. Implement the approved AiExecutionPlan as a complete, compile-ready Flutter widget.\n'
        'Output ONLY a valid JSON object with exact keys:\n'
        '{\n'
        '  "id": "planned_var_1",\n'
        '  "title": "Descriptive Widget Title",\n'
        '  "styleTag": "Visual Style Tag",\n'
        '  "description": "What the widget does and where it is placed",\n'
        '  "techApproach": "State/architecture summary",\n'
        '  "requiredImports": ["dart:async", "package:flutter/material.dart"],\n'
        '  "extractedWidgetCode": "complete standalone Dart code for the widget class",\n'
        '  "callSiteSnippet": "$widgetClassName()"\n'
        '}\n'
        'STRICT RULES:\n'
        '1. When architectureType == "statefulWidgetClass", extractedWidgetCode MUST define a complete StatefulWidget named $widgetClassName and its State class, implementing every stateField and interaction, with proper initState/dispose cleanup (e.g. Timer?.cancel()).\n'
        '2. Respect Theme.of(context).colorScheme / textTheme vs AppColors rules strictly from ProjectContextSnapshot.\n'
        '3. Respect go_router vs Navigator rules and installed packages strictly.\n'
        '4. Never output placeholder cards or generic static mockups.\n'
        '5. Write "title", "styleTag", "description", and "techApproach" in $outputLang.';

    final userPrompt = '''
$grounding

=== APPROVED EXECUTION PLAN ===
$planJson

=== ORIGINAL USER PROMPT ===
$originalPrompt
''';

    final requestPayload = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt}
          ]
        }
      ],
      'system_instruction': {
        'parts': [
          {'text': systemPrompt}
        ]
      },
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.35,
        'maxOutputTokens': 8192,
      },
    };

    final cascadeResult = await _executeGeminiCascade<WidgetVariation>(
      apiKey: apiKey!,
      models: buildModelCascade(preferredModel),
      requestPayload: requestPayload,
      client: client,
      parser: (rawText) => _parseSingleVariationJson(rawText, plan),
    );

    if (cascadeResult.value != null) {
      return AiGenerationOutcome<WidgetVariation>(
        data: cascadeResult.value,
        source: AiResultSource.liveAi,
        modelUsed: cascadeResult.modelUsed,
        plan: plan,
      );
    }

    return AiGenerationOutcome<WidgetVariation>(
      source: AiResultSource.error,
      modelUsed: cascadeResult.modelUsed,
      errorMessage: cascadeResult.errorMessage,
      plan: plan,
    );
  }

  /// Executes the full Plan-First widget pipeline:
  /// 1) [planWidgetCreation] to obtain an [AiExecutionPlan], then
  /// 2) generates compile-ready widget variations adhering to that plan.
  /// Never returns silent placeholder cards from [synthesizeWidgetVariations].
  static Future<AiGenerationOutcome<List<WidgetVariation>>>
      generatePlannedWidgetVariationsWithOutcome({
    required String prompt,
    String? userPlacementHint,
    required PresetType preset,
    RouteNode? routeNode,
    ProjectContextSnapshot? projectContext,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? client,
  }) async {
    if (!_hasValidApiKey(apiKey)) {
      return AiGenerationOutcome<List<WidgetVariation>>(
        source: AiResultSource.unconfiguredKey,
        errorMessage: tr(
          'Chave Gemini API (BYOK) não configurada.',
          'Gemini API Key (BYOK) is not configured.',
          'Clave de Gemini API (BYOK) no configurada.',
        ),
      );
    }

    final trimmedPrompt = prompt.trim();
    if (trimmedPrompt.isEmpty) {
      return AiGenerationOutcome<List<WidgetVariation>>(
        source: AiResultSource.error,
        errorMessage: tr(
          'Descreva o widget antes de gerar variações com IA.',
          'Describe the widget before generating AI variations.',
          'Describe el widget antes de generar variaciones con IA.',
        ),
      );
    }

    final planOutcome = await planWidgetCreation(
      prompt: trimmedPrompt,
      userPlacementHint: userPlacementHint,
      preset: preset,
      routeNode: routeNode,
      projectContext: projectContext,
      apiKey: apiKey,
      preferredModel: preferredModel,
      client: client,
    );

    if (!planOutcome.isSuccess || planOutcome.data == null) {
      return AiGenerationOutcome<List<WidgetVariation>>(
        source: planOutcome.source == AiResultSource.liveAi
            ? AiResultSource.error
            : planOutcome.source,
        modelUsed: planOutcome.modelUsed,
        errorMessage: planOutcome.errorMessage ??
            tr(
              'Falha ao gerar o plano de execução do widget.',
              'Failed to generate the widget execution plan.',
              'Error al generar el plan de ejecución del widget.',
            ),
        plan: planOutcome.plan,
      );
    }

    final plan = planOutcome.data!;
    final grounding = _buildProjectGroundingSection(
      preset: preset,
      routeNode: routeNode,
      projectContext: projectContext,
      userPlacementHint: userPlacementHint,
    );
    final planJson = const JsonEncoder.withIndent('  ').convert(plan.toJson());
    final widgetClassName = plan.sanitizedWidgetName;
    final outputLang = _activeOutputLanguageName();

    final systemPrompt =
        'You are a Principal Flutter Engineer and UI Designer. '
        'Generate 3 distinct, production-ready Flutter widget variations that ALL implement the approved AiExecutionPlan.\n'
        'Output ONLY a valid JSON array of variation objects, each with keys:\n'
        '"id", "title", "styleTag", "description", "techApproach", "requiredImports", "extractedWidgetCode", "callSiteSnippet", "dartCode".\n'
        'STRICT RULES:\n'
        '1. When plan.architectureType == "statefulWidgetClass", EVERY variation MUST implement a complete compile-ready StatefulWidget named $widgetClassName (with State, initState/dispose, timers/listeners, and interactive tap handlers matching plan.stateFields and plan.interactions).\n'
        '2. Obey Theme.of(context) vs AppColors rules and go_router vs Navigator rules from ProjectContextSnapshot strictly.\n'
        '3. Zero generic placeholder cards or unrequested mock text.\n'
        '4. Write "title", "styleTag", "description", and "techApproach" in $outputLang.';

    final userPrompt = '''
$grounding

=== APPROVED EXECUTION PLAN ===
$planJson

=== USER WIDGET REQUEST ===
$trimmedPrompt
''';

    final requestPayload = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt}
          ]
        }
      ],
      'system_instruction': {
        'parts': [
          {'text': systemPrompt}
        ]
      },
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.45,
      },
    };

    final cascadeResult = await _executeGeminiCascade<List<WidgetVariation>>(
      apiKey: apiKey!,
      models: buildModelCascade(preferredModel),
      requestPayload: requestPayload,
      client: client,
      parser: (rawText) => _parsePlannedVariationsJson(rawText, plan),
    );

    if (cascadeResult.value != null && cascadeResult.value!.isNotEmpty) {
      return AiGenerationOutcome<List<WidgetVariation>>(
        data: cascadeResult.value,
        source: AiResultSource.liveAi,
        modelUsed: cascadeResult.modelUsed,
        plan: plan,
      );
    }

    return AiGenerationOutcome<List<WidgetVariation>>(
      source: AiResultSource.error,
      modelUsed: cascadeResult.modelUsed,
      errorMessage: cascadeResult.errorMessage,
      plan: plan,
    );
  }

  /// Generates a complete Flutter screen grounded in [projectContext] and
  /// [existingRoutes] with transparent [AiGenerationOutcome] reporting.
  /// Never returns [synthesizeScreenCode] templates disguised as live AI.
  static Future<AiGenerationOutcome<String>> generateScreenWithOutcome({
    required String prompt,
    String? userPlacementHint,
    required PresetType preset,
    RouteNode? routeNode,
    ProjectContextSnapshot? projectContext,
    List<String> existingRoutes = const [],
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? client,
  }) async {
    if (!_hasValidApiKey(apiKey)) {
      return AiGenerationOutcome<String>(
        source: AiResultSource.unconfiguredKey,
        errorMessage: tr(
          'Chave Gemini API (BYOK) não configurada.',
          'Gemini API Key (BYOK) is not configured.',
          'Clave de Gemini API (BYOK) no configurada.',
        ),
      );
    }

    final trimmedPrompt = prompt.trim();
    if (trimmedPrompt.isEmpty) {
      return AiGenerationOutcome<String>(
        source: AiResultSource.error,
        errorMessage: tr(
          'Descreva a tela antes de gerar código com IA.',
          'Describe the screen before generating code with AI.',
          'Describe la pantalla antes de generar código con IA.',
        ),
      );
    }

    final grounding = _buildProjectGroundingSection(
      preset: preset,
      routeNode: routeNode,
      projectContext: projectContext,
      userPlacementHint: userPlacementHint,
      existingRoutes: existingRoutes,
    );

    const systemPrompt =
        'You are a Principal Flutter Engineer. Generate a complete, compilable Flutter screen widget inside a single ```dart codeblock.\n'
        'STRICT RULES:\n'
        '1. Follow every package, Theme.of(context) vs AppColors, and Navigator vs go_router rule in ProjectContextSnapshot.\n'
        '2. Never reference undefined classes, undefined AppColors tokens, or uninstalled packages.\n'
        '3. Implement complete state management, lifecycle cleanup (dispose), and responsive Material 3 layout.';

    final userPrompt = '''
$grounding

=== SCREEN REQUIREMENTS ===
$trimmedPrompt
''';

    final requestPayload = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt}
          ]
        }
      ],
      'system_instruction': {
        'parts': [
          {'text': systemPrompt}
        ]
      },
      'generationConfig': {
        'temperature': 0.35,
      },
    };

    final cascadeResult = await _executeGeminiCascade<String>(
      apiKey: apiKey!,
      models: buildModelCascade(preferredModel),
      requestPayload: requestPayload,
      client: client,
      parser: (rawText) {
        final cleaned = extractDartCode(rawText);
        if (cleaned.trim().isEmpty) return null;
        if (!cleaned.contains('class ') && !cleaned.contains('Widget ')) {
          return null;
        }
        return cleaned;
      },
    );

    if (cascadeResult.value != null) {
      return AiGenerationOutcome<String>(
        data: cascadeResult.value,
        source: AiResultSource.liveAi,
        modelUsed: cascadeResult.modelUsed,
      );
    }

    return AiGenerationOutcome<String>(
      source: AiResultSource.error,
      modelUsed: cascadeResult.modelUsed,
      errorMessage: cascadeResult.errorMessage,
    );
  }

  static Future<({T? value, String? modelUsed, String? errorMessage})>
      _executeGeminiCascade<T>({
    required String apiKey,
    required List<String> models,
    required Map<String, dynamic> requestPayload,
    required T? Function(String rawText) parser,
    http.Client? client,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final activeClient = client ?? http.Client();
    final trimmedKey = apiKey.trim();
    String? lastModelTried;
    String? lastErrorMessage;

    try {
      for (final modelId in models) {
        lastModelTried = modelId;
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent?key=$trimmedKey',
        );

        try {
          final response = await activeClient
              .post(
                uri,
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode(requestPayload),
              )
              .timeout(timeout);

          if (response.statusCode < 200 || response.statusCode >= 300) {
            lastErrorMessage = _formatGeminiHttpError(
              modelId: modelId,
              statusCode: response.statusCode,
              responseBody: response.body,
            );
            continue;
          }

          final rawText = _extractGeminiCandidateText(response);
          if (rawText == null || rawText.trim().isEmpty) {
            lastErrorMessage = tr(
              'Resposta vazia retornada pelo modelo $modelId.',
              'Empty response returned by model $modelId.',
              'Respuesta vacía devuelta por el modelo $modelId.',
            );
            continue;
          }

          final parsed = parser(rawText);
          if (parsed != null) {
            return (value: parsed, modelUsed: modelId, errorMessage: null);
          }

          lastErrorMessage = tr(
            'Resposta do modelo $modelId não pôde ser interpretada no formato esperado.',
            'Response from model $modelId could not be parsed into the expected format.',
            'La respuesta del modelo $modelId no pudo interpretarse en el formato esperado.',
          );
        } catch (e) {
          lastErrorMessage = tr(
            'Falha ao consultar o modelo $modelId: $e',
            'Failed to query model $modelId: $e',
            'Error al consultar el modelo $modelId: $e',
          );
        }
      }
    } finally {
      if (client == null) {
        activeClient.close();
      }
    }

    return (
      value: null,
      modelUsed: lastModelTried,
      errorMessage: lastErrorMessage ??
          tr(
            'Não foi possível obter resposta válida dos modelos Gemini.',
            'Could not obtain a valid response from the Gemini models.',
            'No se pudo obtener una respuesta válida de los modelos Gemini.',
          ),
    );
  }

  static String _formatGeminiHttpError({
    required String modelId,
    required int statusCode,
    required String responseBody,
  }) {
    var apiDetail = '';
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, dynamic> && decoded['error'] is Map) {
        final message = (decoded['error'] as Map)['message']?.toString().trim();
        if (message != null && message.isNotEmpty) {
          apiDetail = ': $message';
        }
      }
    } catch (_) {
      final trimmed = responseBody.trim();
      if (trimmed.isNotEmpty && trimmed.length <= 200) {
        apiDetail = ': $trimmed';
      }
    }

    if (statusCode == 401 || statusCode == 403) {
      return tr(
        'Autenticação recusada pela API Gemini (HTTP $statusCode, modelo $modelId)$apiDetail. Verifique sua chave API (BYOK).',
        'Authentication rejected by Gemini API (HTTP $statusCode, model $modelId)$apiDetail. Check your API key (BYOK).',
        'Autenticación rechazada por la API de Gemini (HTTP $statusCode, modelo $modelId)$apiDetail. Verifica tu clave API (BYOK).',
      );
    }
    if (statusCode == 404) {
      return tr(
        'Modelo Gemini "$modelId" indisponível ou não encontrado (HTTP 404)$apiDetail.',
        'Gemini model "$modelId" is unavailable or not found (HTTP 404)$apiDetail.',
        'El modelo Gemini "$modelId" no está disponible o no fue encontrado (HTTP 404)$apiDetail.',
      );
    }
    if (statusCode == 429) {
      return tr(
        'Cota ou limite de requisições atingido na API Gemini (HTTP 429, modelo $modelId)$apiDetail.',
        'Quota or rate limit reached on Gemini API (HTTP 429, model $modelId)$apiDetail.',
        'Se alcanzó la cuota o el límite de solicitudes en la API de Gemini (HTTP 429, modelo $modelId)$apiDetail.',
      );
    }
    return tr(
      'Erro HTTP $statusCode na API Gemini (modelo $modelId)$apiDetail.',
      'HTTP $statusCode error on Gemini API (model $modelId)$apiDetail.',
      'Error HTTP $statusCode en la API de Gemini (modelo $modelId)$apiDetail.',
    );
  }

  static String _buildProjectGroundingSection({
    required PresetType preset,
    RouteNode? routeNode,
    ProjectContextSnapshot? projectContext,
    String? userPlacementHint,
    List<String> existingRoutes = const [],
  }) {
    final buffer = StringBuffer();
    buffer.writeln('Preset: ${preset.name} (${preset.tagline})');
    if (routeNode != null) {
      buffer.writeln(
        'Target Route: "${routeNode.title}" (${routeNode.path}, file: ${routeNode.filePath})',
      );
    }
    if (existingRoutes.isNotEmpty) {
      buffer.writeln('Known App Routes: ${existingRoutes.join(', ')}');
    }
    if (userPlacementHint != null && userPlacementHint.trim().isNotEmpty) {
      buffer.writeln(
        'User Placement Hint (Natural Language): "${userPlacementHint.trim()}"',
      );
    }
    if (projectContext != null) {
      buffer.writeln();
      buffer.writeln(projectContext.toPromptSummary());
    } else {
      buffer.writeln();
      buffer.writeln('=== THEME & NAVIGATION DEFAULTS ===');
      buffer.writeln(
        '- Unless AppColors is explicitly defined in the target file, ALWAYS use Theme.of(context).colorScheme and Theme.of(context).textTheme.',
      );
      buffer.writeln(
        '- Only import dart:* and package:flutter/* packages unless explicitly listed in pubspec.yaml.',
      );
    }
    return buffer.toString().trimRight();
  }

  static String _stripMarkdownCodeFences(String raw) {
    var text = raw.trim();
    if (text.startsWith('```')) {
      final firstNewline = text.indexOf('\n');
      if (firstNewline != -1) {
        text = text.substring(firstNewline + 1);
      } else {
        text = text.replaceFirst(RegExp(r'^```[a-zA-Z]*'), '');
      }
      final lastFence = text.lastIndexOf('```');
      if (lastFence != -1) {
        text = text.substring(0, lastFence);
      }
    }
    return text.trim();
  }

  static dynamic _decodeRelaxedJson(String rawText) {
    final cleaned = _stripMarkdownCodeFences(rawText);
    if (cleaned.isEmpty) return null;

    try {
      return jsonDecode(cleaned);
    } catch (_) {}

    final objStart = cleaned.indexOf('{');
    final arrStart = cleaned.indexOf('[');
    var candidate = cleaned;

    if (objStart != -1 && (arrStart == -1 || objStart < arrStart)) {
      final objEnd = cleaned.lastIndexOf('}');
      if (objEnd > objStart) {
        candidate = cleaned.substring(objStart, objEnd + 1);
      }
    } else if (arrStart != -1) {
      final arrEnd = cleaned.lastIndexOf(']');
      if (arrEnd > arrStart) {
        candidate = cleaned.substring(arrStart, arrEnd + 1);
      } else {
        final lastObj = cleaned.lastIndexOf('}');
        if (lastObj > arrStart) {
          candidate = '${cleaned.substring(arrStart, lastObj + 1)}]';
        }
      }
    }

    try {
      return jsonDecode(candidate);
    } catch (_) {}

    final withoutTrailingCommas =
        candidate.replaceAll(RegExp(r',\s*([\]}])'), r'$1');
    try {
      return jsonDecode(withoutTrailingCommas);
    } catch (_) {
      return null;
    }
  }

  static AiExecutionPlan? _parseExecutionPlanJson(
    String rawText, {
    String? fallbackTargetPath,
  }) {
    final decoded = _decodeRelaxedJson(rawText);
    Map<String, dynamic>? map;
    if (decoded is Map<String, dynamic>) {
      if (decoded['plan'] is Map<String, dynamic>) {
        map = decoded['plan'] as Map<String, dynamic>;
      } else {
        map = decoded;
      }
    } else if (decoded is Map) {
      final coerced = Map<String, dynamic>.from(decoded);
      if (coerced['plan'] is Map) {
        map = Map<String, dynamic>.from(coerced['plan'] as Map);
      } else {
        map = coerced;
      }
    } else if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      map = Map<String, dynamic>.from(decoded.first as Map);
    }

    if (map == null) return null;

    final rawGoal =
        (map['goalSummary'] ?? map['goal_summary'])?.toString().trim() ?? '';
    final rawWidgetName =
        (map['widgetName'] ?? map['widget_name'])?.toString().trim() ?? '';
    if (rawGoal.isEmpty && rawWidgetName.isEmpty) {
      return null;
    }

    var plan = AiExecutionPlan.fromJson(map);
    if ((plan.targetFilePath == null || plan.targetFilePath!.trim().isEmpty) &&
        fallbackTargetPath != null &&
        fallbackTargetPath.trim().isNotEmpty) {
      plan = plan.copyWith(targetFilePath: fallbackTargetPath.trim());
    }
    return plan;
  }

  /// Tolerant extraction of the "extractedWidgetCode" JSON string field.
  /// Models often emit Dart code with invalid JSON escapes (e.g. R\$ for
  /// currency), which makes strict jsonDecode fail on an otherwise complete
  /// response. Scan the string manually, preserving unknown escapes.
  static String? _salvageExtractedWidgetCode(String rawText) {
    final marker = rawText.indexOf('"extractedWidgetCode"');
    if (marker < 0) return null;
    final colon = rawText.indexOf(':', marker);
    if (colon < 0) return null;
    var i = rawText.indexOf('"', colon);
    if (i < 0) return null;
    i++;
    final buf = StringBuffer();
    while (i < rawText.length) {
      final ch = rawText[i];
      if (ch == '\\' && i + 1 < rawText.length) {
        final next = rawText[i + 1];
        switch (next) {
          case 'n':
            buf.write('\n');
          case 't':
            buf.write('\t');
          case 'r':
            buf.write('\r');
          case '"':
            buf.write('"');
          case '\\':
            buf.write('\\');
          case '/':
            buf.write('/');
          default:
            // Invalid JSON escape such as \$ in Dart string interpolation:
            // keep both characters so the Dart code stays intact.
            buf.write('\\');
            buf.write(next);
        }
        i += 2;
        continue;
      }
      if (ch == '"') break;
      buf.write(ch);
      i++;
    }
    final code = buf.toString().trim();
    return code.isEmpty ? null : code;
  }

  static WidgetVariation? _parseSingleVariationJson(
    String rawText,
    AiExecutionPlan plan,
  ) {
    final decoded = _decodeRelaxedJson(rawText);
    Map<String, dynamic>? map;
    if (decoded is Map<String, dynamic>) {
      if (decoded['variation'] is Map<String, dynamic>) {
        map = decoded['variation'] as Map<String, dynamic>;
      } else {
        map = decoded;
      }
    } else if (decoded is Map) {
      final coerced = Map<String, dynamic>.from(decoded);
      if (coerced['variation'] is Map) {
        map = Map<String, dynamic>.from(coerced['variation'] as Map);
      } else {
        map = coerced;
      }
    } else if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      map = Map<String, dynamic>.from(decoded.first as Map);
    }

    if (map == null) {
      // Fallback: some models return raw Dart (or JSON with unescaped code)
      // instead of valid JSON. If the response contains the planned widget
      // class, salvage it instead of failing the whole generation.
      final salvaged =
          _salvageExtractedWidgetCode(rawText) ?? extractDartCode(rawText);
      if (salvaged.contains('class ${plan.sanitizedWidgetName}')) {
        return _coerceVariationFromMap(
          {'extractedWidgetCode': salvaged},
          0,
          plan,
        );
      }
      return null;
    }
    return _coerceVariationFromMap(map, 0, plan);
  }

  static List<WidgetVariation>? _parsePlannedVariationsJson(
    String rawText,
    AiExecutionPlan plan,
  ) {
    final decoded = _decodeRelaxedJson(rawText);
    final rawItems = <Map<String, dynamic>>[];

    if (decoded is List) {
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          rawItems.add(item);
        } else if (item is Map) {
          rawItems.add(Map<String, dynamic>.from(item));
        }
      }
    } else if (decoded is Map) {
      final map = decoded is Map<String, dynamic>
          ? decoded
          : Map<String, dynamic>.from(decoded);
      if (map['variations'] is List) {
        for (final item in map['variations'] as List) {
          if (item is Map<String, dynamic>) {
            rawItems.add(item);
          } else if (item is Map) {
            rawItems.add(Map<String, dynamic>.from(item));
          }
        }
      } else {
        rawItems.add(map);
      }
    }

    if (rawItems.isEmpty) return null;

    final results = <WidgetVariation>[];
    for (var i = 0; i < rawItems.length; i++) {
      final variation = _coerceVariationFromMap(rawItems[i], i, plan);
      if (variation != null) {
        results.add(variation);
      }
    }
    return results.isNotEmpty ? results : null;
  }

  static WidgetVariation? _coerceVariationFromMap(
    Map<String, dynamic> item,
    int index,
    AiExecutionPlan plan,
  ) {
    final rawDart = item['dartCode']?.toString() ?? '';
    var dartCode = extractDartCode(rawDart);
    final rawExtracted =
        (item['extractedWidgetCode'] ?? item['extracted_widget_code'])
                ?.toString() ??
            '';
    var extractedWidgetCode =
        rawExtracted.trim().isNotEmpty ? extractDartCode(rawExtracted) : null;

    if (dartCode.trim().isEmpty &&
        extractedWidgetCode != null &&
        extractedWidgetCode.trim().isNotEmpty) {
      dartCode = extractedWidgetCode;
    }
    if (dartCode.trim().isEmpty) {
      return null;
    }

    if (plan.architectureType == 'statefulWidgetClass' &&
        extractedWidgetCode == null) {
      extractedWidgetCode = dartCode;
    }

    final mergedImports = <String>[];
    void addImport(String value) {
      final clean = value.trim();
      if (clean.isNotEmpty &&
          clean != 'null' &&
          !mergedImports.contains(clean)) {
        mergedImports.add(clean);
      }
    }

    for (final imp in plan.requiredImports) {
      addImport(imp);
    }
    final rawImports = item['requiredImports'] ?? item['required_imports'];
    if (rawImports is Iterable) {
      for (final entry in rawImports) {
        if (entry != null) addImport(entry.toString());
      }
    } else if (rawImports is String && rawImports.trim().isNotEmpty) {
      for (final part in rawImports.split(RegExp(r'[\r\n,;]+'))) {
        addImport(part);
      }
    }

    final rawCallSite = (item['callSiteSnippet'] ?? item['call_site_snippet'])
        ?.toString()
        .trim();
    final callSiteSnippet = (rawCallSite != null && rawCallSite.isNotEmpty)
        ? rawCallSite
        : (plan.architectureType == 'statefulWidgetClass'
            ? '${plan.sanitizedWidgetName}()'
            : null);

    final id = item['id']?.toString().trim();
    final title = item['title']?.toString().trim();
    final styleTag = item['styleTag']?.toString().trim();
    final description = item['description']?.toString().trim();
    final techApproach = item['techApproach']?.toString().trim();

    return WidgetVariation(
      id: (id != null && id.isNotEmpty) ? id : 'planned_var_${index + 1}',
      title: (title != null && title.isNotEmpty)
          ? title
          : '${plan.sanitizedWidgetName} (${index + 1})',
      styleTag: (styleTag != null && styleTag.isNotEmpty)
          ? styleTag
          : (index == 0
              ? tr('Planejada Principal', 'Primary Planned',
                  'Planificada Principal')
              : index == 1
                  ? tr('Variante Compacta', 'Compact Variant',
                      'Variante Compacta')
                  : tr('Variante Expressiva', 'Expressive Variant',
                      'Variante Expresiva')),
      description: (description != null && description.isNotEmpty)
          ? description
          : plan.goalSummary,
      dartCode: dartCode,
      techApproach: (techApproach != null && techApproach.isNotEmpty)
          ? techApproach
          : plan.architectureType,
      icon: index == 0
          ? Icons.auto_awesome_rounded
          : index == 1
              ? Icons.grid_view_rounded
              : Icons.view_carousel_rounded,
      requiredImports: mergedImports.isEmpty
          ? const []
          : List<String>.unmodifiable(mergedImports),
      extractedWidgetCode: extractedWidgetCode,
      callSiteSnippet: callSiteSnippet,
      plan: plan,
    );
  }

  /// Analyzes an Android build, install, or runtime crash together with deep
  /// local project context (Dart, Kotlin/Java, C++/JNI, nested submodules such
  /// as `ggml-vulkan.cpp`, and `.cxx/CMakeCache.txt`) and returns both a
  /// localized engineering diagnosis and verified, previewable [DiagnosticFilePatch] edits.
  static Future<AppFixAnalysisResult> analyzeAndBuildAppFix({
    required String projectPath,
    required String issueTitle,
    required List<String> crashLogs,
    String? affectedLocation,
    String? apiKey,
    http.Client? httpClient,
  }) async {
    final projectContext = DiagnosticCodeFixService.collectDiagnosticContext(
      projectPath,
      crashLogs: crashLogs,
      affectedLocation: affectedLocation,
    );

    final localBaseline = DiagnosticCodeFixService.analyzeProjectLocally(
      projectPath: projectPath,
      issueTitle: issueTitle,
      crashLogs: crashLogs,
      affectedLocation: affectedLocation,
      precollectedContext: projectContext,
    );

    final cappedLogs = _formatCappedCrashLogs(crashLogs);

    if (_hasValidApiKey(apiKey)) {
      final client = httpClient ?? http.Client();
      try {
        final systemPrompt = tr(
          'Você é um engenheiro sênior topo de linha especialista em Flutter, Android NDK (C++/JNI), '
              'Vulkan/Adreno GPU, Kotlin, Gradle/CMake e depuração mobile. '
              'Analise os logs de erro/crash e os trechos reais dos arquivos enviados (incluindo submódulos nativos e caches CMake). '
              'Responda EXCLUSIVAMENTE em Português (PT-BR), de forma cirúrgica e concreta:\n'
              '1. **Causa Raiz Exata** (apontando arquivo, função, linha/símbolo e flags reais observadas)\n'
              '2. **Por que o erro ocorreu**\n'
              '3. **Correção Recomendada (Passo a Passo + Trecho Exato)**\n'
              '4. **Validação rápida**\n'
              'Se puder propor edições exatas nos trechos lidos, inclua ao final UM bloco fenced '
              '```json\n{"patches":[{"relativePath":"caminho/relativo","description":"resumo curto","searchText":"trecho EXATO existente","replaceText":"novo trecho"}]}\n``` '
              'usando somente `searchText` idêntico ao código enviado.',
          'You are a top-tier senior engineer specializing in Flutter, Android NDK (C++/JNI), '
              'Vulkan/Adreno GPU, Kotlin, Gradle/CMake, and mobile debugging. '
              'Analyze the error/crash logs and real project file snippets provided (including native submodules and CMake caches). '
              'Respond EXCLUSIVELY in English (US), surgically and concretely:\n'
              '1. **Exact Root Cause** (pointing out file, function, line/symbol, and observed flags)\n'
              '2. **Why the Error Occurred**\n'
              '3. **Recommended Fix (Step-by-Step + Exact Snippet)**\n'
              '4. **Quick Verification**\n'
              'If you can propose exact edits to the provided snippets, include at the end ONE fenced block '
              '```json\n{"patches":[{"relativePath":"relative/path","description":"short summary","searchText":"EXACT existing snippet","replaceText":"new snippet"}]}\n``` '
              'using only `searchText` identical to the supplied code.',
          'Eres un ingeniero sénior de primer nivel especialista en Flutter, Android NDK (C++/JNI), '
              'GPU Vulkan/Adreno, Kotlin, Gradle/CMake y depuración móvil. '
              'Analiza los logs de error/crash y los fragmentos reales de los archivos enviados (incluyendo submódulos nativos y cachés CMake). '
              'Responde EXCLUSIVAMENTE en Español, de forma quirúrgica y concreta:\n'
              '1. **Causa Raíz Exacta** (señalando archivo, función, línea/símbolo y flags reales observadas)\n'
              '2. **Por qué ocurrió el error**\n'
              '3. **Corrección Recomendada (Paso a Paso + Fragmento Exacto)**\n'
              '4. **Validación rápida**\n'
              'Si puedes proponer ediciones exactas en los fragmentos leídos, incluye al final UN bloque fenced '
              '```json\n{"patches":[{"relativePath":"ruta/relativa","description":"resumen corto","searchText":"fragmento EXACTO existente","replaceText":"nuevo fragmento"}]}\n``` '
              'usando solo `searchText` idéntico al código enviado.',
        );

        final locationInfo =
            (affectedLocation != null && affectedLocation.trim().isNotEmpty)
                ? tr(
                    '\nLocal / Stack detectado: ${affectedLocation.trim()}',
                    '\nDetected Location / Stack: ${affectedLocation.trim()}',
                    '\nUbicación / Stack detectado: ${affectedLocation.trim()}',
                  )
                : '';

        final filesSection = projectContext.formattedContext.isNotEmpty
            ? tr(
                '\n\nArquivos locais relevantes do projeto:\n${projectContext.formattedContext}',
                '\n\nRelevant local project files:\n${projectContext.formattedContext}',
                '\n\nArchivos locales relevantes del proyecto:\n${projectContext.formattedContext}',
              )
            : tr(
                '\n\n(Nenhum arquivo local adicional encontrado no caminho informado.)',
                '\n\n(No additional local files found at the provided path.)',
                '\n\n(No se encontraron archivos locales adicionales en la ruta indicada.)',
              );

        final userPrompt = tr(
          'Título do Diagnóstico: $issueTitle$locationInfo\n\nLogs capturados:\n```\n$cappedLogs\n```$filesSection',
          'Diagnostic Title: $issueTitle$locationInfo\n\nCaptured logs:\n```\n$cappedLogs\n```$filesSection',
          'Título del Diagnóstico: $issueTitle$locationInfo\n\nLogs capturados:\n```\n$cappedLogs\n```$filesSection',
        );

        final requestPayload = {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': userPrompt}
              ]
            }
          ],
          'system_instruction': {
            'parts': [
              {'text': systemPrompt}
            ]
          }
        };

        for (final modelId in _diagnosticModelCascade) {
          final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$modelId:generateContent?key=${apiKey!.trim()}',
          );
          final response = await client
              .post(
                uri,
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode(requestPayload),
              )
              .timeout(const Duration(seconds: 25));

          final rawText = _extractGeminiCandidateText(response);
          if (rawText != null) {
            final parsedAi =
                DiagnosticCodeFixService.extractAndValidateAiResponse(
              rawAiText: rawText,
              projectPath: projectPath,
              inspectedFiles: projectContext.inspectedFiles,
            );
            final mergedPatches =
                DiagnosticCodeFixService.mergeValidatedPatches(
              projectPath: projectPath,
              primary: parsedAi.patches,
              secondary: localBaseline.patches,
            );
            return AppFixAnalysisResult(
              explanationMarkdown: parsedAi.explanationMarkdown,
              patches: mergedPatches,
              inspectedFiles: projectContext.inspectedFiles,
            );
          }

          if (response.statusCode < 400) break;
        }
      } catch (_) {
        // Fall back cleanly to structured code-aware offline engineering diagnosis
      } finally {
        if (httpClient == null) {
          client.close();
        }
      }
    }

    return localBaseline;
  }

  static String? _extractGeminiCandidateText(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> &&
          decoded['candidates'] is List &&
          (decoded['candidates'] as List).isNotEmpty) {
        final candidate = (decoded['candidates'] as List).first;
        if (candidate is Map<String, dynamic> &&
            candidate['content'] is Map<String, dynamic>) {
          final content = candidate['content'] as Map<String, dynamic>;
          if (content['parts'] is List &&
              (content['parts'] as List).isNotEmpty) {
            final part = (content['parts'] as List).first;
            if (part is Map<String, dynamic> && part['text'] is String) {
              final text = (part['text'] as String).trim();
              if (text.isNotEmpty) return text;
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Analyzes an Android build, install, or runtime crash together with relevant
  /// local project files and returns a structured root-cause explanation and
  /// concrete fix in the active FLRD language.
  static Future<String> diagnoseAndSuggestAppFix({
    required String projectPath,
    required String issueTitle,
    required List<String> crashLogs,
    String? affectedLocation,
    String? apiKey,
    http.Client? httpClient,
  }) async {
    final result = await analyzeAndBuildAppFix(
      projectPath: projectPath,
      issueTitle: issueTitle,
      crashLogs: crashLogs,
      affectedLocation: affectedLocation,
      apiKey: apiKey,
      httpClient: httpClient,
    );
    return result.explanationMarkdown;
  }

  /// Generates a thorough offline engineering diagnosis and fix guide in
  /// the active FLRD language when no Gemini API key is configured or when offline.
  static String synthesizeAppFixDiagnosis({
    required String issueTitle,
    required List<String> crashLogs,
    String? affectedLocation,
    List<String> inspectedFiles = const [],
    Map<String, String> fileSnippets = const {},
  }) {
    final virtualContext = CollectedDiagnosticContext(
      formattedContext: '',
      inspectedFiles: inspectedFiles,
      snippetsByPath: fileSnippets,
    );
    return DiagnosticCodeFixService.analyzeProjectLocally(
      projectPath: '',
      issueTitle: issueTitle,
      crashLogs: crashLogs,
      affectedLocation: affectedLocation,
      precollectedContext: virtualContext,
    ).explanationMarkdown;
  }

  static String _formatCappedCrashLogs(List<String> crashLogs) {
    if (crashLogs.isEmpty) {
      return tr(
        '(sem logs capturados)',
        '(no logs captured)',
        '(sin logs capturados)',
      );
    }
    final tail = crashLogs.length > 65
        ? crashLogs.sublist(crashLogs.length - 65)
        : crashLogs;
    var text = tail.join('\n');
    if (text.length > 5000) {
      text = text.substring(text.length - 5000);
    }
    return text;
  }

  /// Generates a structured whitelabel [NichePack] JSON for `PresetType.boutiqueService`
  /// from any free-form niche description in a single Gemini call, with a deterministic
  /// offline fallback when no API key is configured or when the call fails.
  static Future<AiGenerationOutcome<NichePack>> generateNichePack({
    required String nicheDescription,
    String? businessName,
    String? ownerName,
    String? assistantName,
    String? apiKey,
    String preferredModel = defaultModel,
    http.Client? httpClient,
  }) async {
    final fallbackPack = NichePack.customFromPrompt(
      nicheDescription,
      businessName: businessName,
      ownerName: ownerName,
      assistantName: assistantName,
    );

    if (!_hasValidApiKey(apiKey)) {
      return AiGenerationOutcome<NichePack>(
        data: fallbackPack,
        source: AiResultSource.offlineFallback,
        errorMessage: tr(
          'API Key do Gemini não configurada; usando NichePack determinístico offline.',
          'Gemini API Key not configured; using deterministic offline NichePack.',
          'Clave API de Gemini no configurada; usando NichePack determinístico sin conexión.',
        ),
      );
    }

    const systemPrompt =
        'Você é um arquiteto de produto e designer de sistemas whitelabel. '
        'Retorne EXCLUSIVAMENTE um objeto JSON válido (sem explicações extras) '
        'no schema NichePack em português do Brasil (pt-BR). '
        'Escolha uma paleta editorial boutique harmônica em hex #RRGGBB garantindo '
        'contraste WCAG >= 4.5:1 entre "ink" e "background"/"surface". '
        'Use brandIcon apenas entre: spa_outlined, content_cut_rounded, '
        'medical_services_outlined, pets_rounded, fitness_center_rounded, '
        'psychology_outlined, brush_rounded, storefront_rounded, auto_awesome_rounded, build_rounded. '
        'Inclua exatamente 6 itens realistas em seedCatalog (com price numérico, durationMinutes 15..180, '
        'returnCycleDays 7..180, description e restrictions) e 4 itens em seedCustomers '
        '(com daysSinceLastVisit que disparem ao menos 2 oportunidades no radar de retorno).';

    final userPrompt = '''
Gere o JSON NichePack para o nicho: "${nicheDescription.trim()}"
${businessName != null && businessName.trim().isNotEmpty ? 'Nome do negócio preferido: "${businessName.trim()}"' : ''}
${ownerName != null && ownerName.trim().isNotEmpty ? 'Nome do profissional/dono(a): "${ownerName.trim()}"' : ''}
${assistantName != null && assistantName.trim().isNotEmpty ? 'Nome da assistente IA: "${assistantName.trim()}"' : ''}

Schema obrigatório:
{
  "nicheId": "slug_snake_case",
  "nicheLabel": "Nome Curto do Nicho",
  "locale": "pt-BR",
  "currencySymbol": "R\$",
  "branding": {
    "defaultBusinessName": "...",
    "defaultOwnerName": "...",
    "defaultAssistantName": "...",
    "brandIcon": "storefront_rounded",
    "displayFont": "Playfair Display",
    "bodyFont": "Plus Jakarta Sans",
    "palette": {
      "background": "#FAF6F2", "surface": "#FFFFFF", "surfaceWarm": "#F3ECE5",
      "border": "#E9DFD6", "primary": "#9E6B5B", "primaryDark": "#734A3D",
      "primarySoft": "#F4EAE6", "secondary": "#5B7368", "secondarySoft": "#EBF1EE",
      "accent": "#C69C6D", "accentSoft": "#F8F0E5", "ink": "#2B211E",
      "muted": "#7B6D68", "alert": "#B84A4A", "alertSoft": "#FBECEC"
    }
  },
  "vocabulary": {
    "businessSingular": "...", "professionalTitle": "...",
    "customerSingular": "...", "customerPlural": "...",
    "serviceSingular": "...", "servicePlural": "...",
    "recordSectionTitle": "...", "profileTagLabel": "...",
    "profileTagDefault": "...", "criticalAlertLabel": "...",
    "specialFlagLabel": "...", "restrictionsLabel": "...",
    "publicRoute": "/agendar",
    "tabLabels": ["Meu Dia", "Agenda", "Clientes", "Serviços & Caixa", "IA & Zap"],
    "tabIcons": ["wb_sunny", "calendar_month", "people", "storefront", "auto_awesome"]
  },
  "publicCopy": {
    "welcomeGreeting": "... {businessName} ...",
    "awayWhatsappTemplate": "... {businessName} ... {publicUrl}",
    "instagramBioTemplate": "... {publicUrl}",
    "returnMessageTemplate": "... {customerFirstName} ... {ownerName} ... {businessName} ... {daysAgo} ... {lastServiceName} ... {price} ... {slotHint}"
  },
  "seedCatalog": [
    {"id": "srv_1", "name": "...", "price": 150.0, "durationMinutes": 60, "returnCycleDays": 30, "description": "...", "restrictions": "..."}
  ],
  "seedCustomers": [
    {"id": "cli_1", "name": "...", "phone": "11999990001", "profileTag": "...", "criticalAlertText": "...", "specialFlag": false, "recordNotes": "...", "daysSinceLastVisit": 40, "lastServiceId": "srv_1"}
  ]
}
''';

    final requestPayload = {
      'system_instruction': {
        'parts': [
          {'text': systemPrompt},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt},
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.5,
        'responseMimeType': 'application/json',
      },
    };

    final cascade = await _executeGeminiCascade<NichePack>(
      apiKey: apiKey!,
      models: buildModelCascade(preferredModel),
      requestPayload: requestPayload,
      client: httpClient,
      timeout: const Duration(seconds: 25),
      parser: (rawText) => _parseNichePackJson(
        rawText,
        fallback: fallbackPack,
        businessNameOverride: businessName,
        ownerNameOverride: ownerName,
        assistantNameOverride: assistantName,
      ),
    );

    if (cascade.value != null) {
      return AiGenerationOutcome<NichePack>(
        data: cascade.value,
        source: AiResultSource.liveAi,
        modelUsed: cascade.modelUsed,
      );
    }

    return AiGenerationOutcome<NichePack>(
      data: fallbackPack,
      source: AiResultSource.offlineFallback,
      modelUsed: cascade.modelUsed,
      errorMessage: cascade.errorMessage,
    );
  }

  static NichePack? _parseNichePackJson(
    String rawText, {
    required NichePack fallback,
    String? businessNameOverride,
    String? ownerNameOverride,
    String? assistantNameOverride,
  }) {
    try {
      var cleaned = rawText.trim();
      final fenceMatch =
          RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false)
              .firstMatch(cleaned);
      if (fenceMatch != null && fenceMatch.group(1) != null) {
        cleaned = fenceMatch.group(1)!.trim();
      }
      final startIdx = cleaned.indexOf('{');
      final endIdx = cleaned.lastIndexOf('}');
      if (startIdx == -1 || endIdx <= startIdx) return null;

      final decoded = jsonDecode(cleaned.substring(startIdx, endIdx + 1));
      if (decoded is! Map) return null;

      var parsed = NichePack.fromJson(
        Map<String, dynamic>.from(decoded),
        fallback: fallback,
      );

      // Guard WCAG readability (ink vs background >= 4.5:1)
      final ratio = NichePalette.contrastRatio(
        parsed.branding.palette.inkColor,
        parsed.branding.palette.backgroundColor,
      );
      if (ratio < 4.5) {
        parsed = NichePack(
          nicheId: parsed.nicheId,
          nicheLabel: parsed.nicheLabel,
          locale: parsed.locale,
          currencySymbol: parsed.currencySymbol,
          branding:
              parsed.branding.copyWith(palette: fallback.branding.palette),
          vocabulary: parsed.vocabulary,
          publicCopy: parsed.publicCopy,
          seedCatalog: parsed.seedCatalog,
          seedCustomers: parsed.seedCustomers,
        );
      }

      return parsed.withBrandingOverrides(
        businessName: (businessNameOverride != null &&
                businessNameOverride.trim().isNotEmpty)
            ? businessNameOverride.trim()
            : null,
        ownerName:
            (ownerNameOverride != null && ownerNameOverride.trim().isNotEmpty)
                ? ownerNameOverride.trim()
                : null,
        assistantName: (assistantNameOverride != null &&
                assistantNameOverride.trim().isNotEmpty)
            ? assistantNameOverride.trim()
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}
