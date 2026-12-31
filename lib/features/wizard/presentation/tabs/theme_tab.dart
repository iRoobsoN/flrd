import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/localization/language_provider.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/project_config.dart';
import '../controllers/wizard_controller.dart';

class ThemeTab extends ConsumerStatefulWidget {
  const ThemeTab({super.key});

  @override
  ConsumerState<ThemeTab> createState() => _ThemeTabState();
}

class _ThemeTabState extends ConsumerState<ThemeTab> {
  static const List<Color> _paletteSeeds = [
    Color(0xFF6366F1), // Electric Indigo
    Color(0xFF0EA5E9), // Ocean Blue
    Color(0xFF10B981), // Emerald
    Color(0xFFF43F5E), // Rose
    Color(0xFF8B5CF6), // Purple
    Color(0xFFF59E0B), // Amber
    Color(0xFF06B6D4), // Cyan
    Color(0xFF14B8A6), // Teal
    Color(0xFF9E6B5B), // Boutique Terracotta
    Color(0xFF1C1917), // Obsidian Charcoal
  ];

  late final TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    final seed = ref.read(wizardProvider).config.seedColor;
    _hexController = TextEditingController(text: NichePalette.colorToHex(seed));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _applyCustomSeed(Color color) {
    _hexController.text = NichePalette.colorToHex(color);
    ref.read(wizardProvider.notifier).updateConfig(
          (c) => c.copyWith(
            seedColor: color,
            useCustomSeedForBoutique: c.preset == PresetType.boutiqueService,
          ),
        );
  }

  void _applyHexInput(String raw) {
    final normalized = NichePalette.normalizeHex(raw, '');
    if (normalized.isEmpty) return;
    final parsed = NichePalette.parseHexColor(normalized, Colors.transparent);
    if (parsed == Colors.transparent) return;
    ref.read(wizardProvider.notifier).updateConfig(
          (c) => c.copyWith(
            seedColor: parsed,
            useCustomSeedForBoutique: c.preset == PresetType.boutiqueService,
          ),
        );
  }

  ({String label, Color color, String detail}) _evaluateWcag(double ratio) {
    if (ratio >= 7.0) {
      return (
        label: tr('WCAG AAA (≥ 7:1)', 'WCAG AAA (≥ 7:1)', 'WCAG AAA (≥ 7:1)'),
        color: AppColors.success,
        detail: tr(
          'Excelente legibilidade para qualquer tamanho de texto.',
          'Excellent readability for any text size.',
          'Excelente legibilidad para cualquier tamaño de texto.',
        ),
      );
    }
    if (ratio >= 4.5) {
      return (
        label:
            tr('WCAG AA (≥ 4.5:1)', 'WCAG AA (≥ 4.5:1)', 'WCAG AA (≥ 4.5:1)'),
        color: AppColors.success,
        detail: tr(
          'Aprovado para textos normais, botões e cabeçalhos.',
          'Approved for normal text, buttons and headings.',
          'Aprobado para texto normal, botones y encabezados.',
        ),
      );
    }
    if (ratio >= 3.0) {
      return (
        label: tr(
          'AA TEXTO GRANDE (≥ 3:1)',
          'AA LARGE TEXT (≥ 3:1)',
          'AA TEXTO GRANDE (≥ 3:1)',
        ),
        color: AppColors.warning,
        detail: tr(
          'Indicado apenas para títulos grandes ou ícones. Use texto escuro sobre fundos claros.',
          'Suitable only for large headings or icons. Use dark text on light backgrounds.',
          'Recomendado solo para títulos grandes o íconos. Usa texto oscuro sobre fondos claros.',
        ),
      );
    }
    return (
      label: tr(
        'BAIXO CONTRASTE (< 3:1)',
        'LOW CONTRAST (< 3:1)',
        'BAJO CONTRASTE (< 3:1)',
      ),
      color: AppColors.danger,
      detail: tr(
        'Texto branco sobre esta cor falha na acessibilidade. O app usará texto escuro automaticamente.',
        'White text on this color fails accessibility. The app will use dark text automatically.',
        'El texto blanco sobre este color no cumple con la accesibilidad. La app usará texto oscuro automáticamente.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final state = ref.watch(wizardProvider);
    final notifier = ref.read(wizardProvider.notifier);
    final config = state.config;
    final isBoutique = config.preset == PresetType.boutiqueService;
    final nichePrimary =
        config.effectiveNichePack.branding.palette.primaryColor;
    final selectedColor = isBoutique && !config.useCustomSeedForBoutique
        ? nichePrimary
        : config.seedColor;

    final whiteRatio = NichePalette.contrastRatio(Colors.white, selectedColor);
    final darkRatio =
        NichePalette.contrastRatio(const Color(0xFF111827), selectedColor);
    final buttonFg =
        whiteRatio >= darkRatio ? Colors.white : const Color(0xFF111827);
    final wcag = _evaluateWcag(whiteRatio);

    final swatches = <Color>[
      if (isBoutique &&
          !_paletteSeeds.any((c) => c.toARGB32() == nichePrimary.toARGB32()))
        nichePrimary,
      ..._paletteSeeds,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(
              'Etapa 4 • Cores, Tema & Contraste Real',
              'Step 4 • Colors, Theme & Real Contrast',
              'Paso 4 • Colores, Tema y Contraste Real',
            ),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Toda escolha aqui é aplicada de verdade no app gerado (incluindo o Boutique Service OS, Web manifest e tema claro/escuro).',
              'Every choice here is actually applied to the generated app (including Boutique Service OS, Web manifest and light/dark theme).',
              'Cada elección aquí se aplica de verdad en la app generada (incluyendo Boutique Service OS, manifiesto Web y tema claro/oscuro).',
            ),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 22),

          if (isBoutique) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          config.useCustomSeedForBoutique
                              ? tr(
                                  'Paleta derivada da sua cor customizada',
                                  'Palette derived from your custom color',
                                  'Paleta derivada de tu color personalizado',
                                )
                              : tr(
                                  'Usando paleta editorial do nicho (${config.effectiveNichePack.localizedNicheLabel})',
                                  'Using the niche editorial palette (${config.effectiveNichePack.localizedNicheLabel})',
                                  'Usando la paleta editorial del nicho (${config.effectiveNichePack.localizedNicheLabel})',
                                ),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(
                            'Ative para substituir a paleta do nicho por tons harmônicos derivados da cor escolhida abaixo.',
                            'Enable to replace the niche palette with harmonious tones derived from the color chosen below.',
                            'Actívalo para reemplazar la paleta del nicho por tonos armónicos derivados del color elegido abajo.',
                          ),
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const ValueKey('boutique_custom_seed_switch'),
                    value: config.useCustomSeedForBoutique,
                    onChanged: (val) => notifier.updateConfig(
                      (c) => c.copyWith(
                        useCustomSeedForBoutique: val,
                        seedColor: val ? c.seedColor : nichePrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Primary Seed Selection + Custom Hex
          Text(
            tr(
              'COR PRINCIPAL DO APP',
              'APP PRIMARY COLOR',
              'COLOR PRINCIPAL DE LA APP',
            ),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...swatches.map((color) {
                final isChosen = selectedColor.toARGB32() == color.toARGB32();
                return GestureDetector(
                  onTap: () => _applyCustomSeed(color),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isChosen ? Colors.white : AppColors.border,
                        width: isChosen ? 3 : 1,
                      ),
                      boxShadow: isChosen
                          ? [
                              BoxShadow(
                                color: color.withValues(alpha: 0.5),
                                blurRadius: 12,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : [],
                    ),
                    child: isChosen
                        ? Icon(
                            Icons.check,
                            size: 18,
                            color: NichePalette.contrastRatio(
                                        Colors.white, color) >=
                                    NichePalette.contrastRatio(
                                        Colors.black, color)
                                ? Colors.white
                                : Colors.black,
                          )
                        : null,
                  ),
                );
              }),
              SizedBox(
                width: 132,
                child: TextField(
                  key: const ValueKey('theme_custom_hex_input'),
                  controller: _hexController,
                  onChanged: _applyHexInput,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '#0EA5E9',
                    labelText: 'Hex',
                    labelStyle: const TextStyle(
                        color: AppColors.textMuted, fontSize: 11),
                    filled: true,
                    fillColor: AppColors.surfaceCard,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Dark Theme real toggle
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.dark_mode_outlined,
                    color: AppColors.secondary, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          'Suporte a Modo Escuro (Dark Theme)',
                          'Dark Mode Support (Dark Theme)',
                          'Soporte para Modo Oscuro (Dark Theme)',
                        ),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        config.enableDarkTheme
                            ? tr(
                                'Gera tema claro + tema escuro (segue o sistema do celular com botão de alternância).',
                                'Generates light theme + dark theme (follows the phone system with a toggle button).',
                                'Genera tema claro + tema oscuro (sigue el sistema del celular con un botón de alternancia).',
                              )
                            : tr(
                                'Força somente o tema claro editorial em qualquer aparelho.',
                                'Forces only the editorial light theme on any device.',
                                'Fuerza solo el tema claro editorial en cualquier dispositivo.',
                              ),
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const ValueKey('theme_enable_dark_switch'),
                  value: config.enableDarkTheme,
                  onChanged: (val) => notifier
                      .updateConfig((c) => c.copyWith(enableDarkTheme: val)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Real Dynamic Contrast & Accessibility Gauge
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: wcag.color.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: wcag.color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    whiteRatio >= 4.5
                        ? Icons.verified_rounded
                        : Icons.warning_amber_rounded,
                    color: wcag.color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            tr(
                              'Contraste c/ branco: ',
                              'Contrast w/ white: ',
                              'Contraste con blanco: ',
                            ),
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${whiteRatio.toStringAsFixed(1)}:1',
                            style: TextStyle(
                              color: wcag.color,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Container(
                            key: const ValueKey('theme_wcag_badge'),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: wcag.color.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              wcag.label,
                              style: TextStyle(
                                color: wcag.color,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        tr(
                          '${wcag.detail} (c/ texto escuro: ${darkRatio.toStringAsFixed(1)}:1)',
                          '${wcag.detail} (w/ dark text: ${darkRatio.toStringAsFixed(1)}:1)',
                          '${wcag.detail} (con texto oscuro: ${darkRatio.toStringAsFixed(1)}:1)',
                        ),
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Live Component Preview Box
          Text(
            tr('PRÉVIA AO VIVO', 'LIVE PREVIEW', 'VISTA PREVIA EN VIVO'),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isBoutique && !config.enableDarkTheme
                  ? config.effectiveBoutiquePalette.backgroundColor
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        isBoutique
                            ? config
                                .effectiveNichePack.branding.defaultBusinessName
                            : config.projectName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isBoutique && !config.enableDarkTheme
                              ? config.effectiveBoutiquePalette.inkColor
                              : AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () {},
                      style: ElevatedButton.styleFrom(
                        backgroundColor: selectedColor,
                        foregroundColor: buttonFg,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        tr('Ação Primária', 'Primary Action',
                            'Acción Primaria'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: selectedColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: selectedColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.palette_rounded,
                          color: selectedColor, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr(
                            'Navegação: ${config.navigationStyle.localizedLabel} • Cor: ${NichePalette.colorToHex(selectedColor)} • ${config.enableDarkTheme ? "Claro + Escuro" : "Somente Claro"}',
                            'Navigation: ${config.navigationStyle.localizedLabel} • Color: ${NichePalette.colorToHex(selectedColor)} • ${config.enableDarkTheme ? "Light + Dark" : "Light Only"}',
                            'Navegación: ${config.navigationStyle.localizedLabel} • Color: ${NichePalette.colorToHex(selectedColor)} • ${config.enableDarkTheme ? "Claro + Oscuro" : "Solo Claro"}',
                          ),
                          style: TextStyle(
                            color: isBoutique && !config.enableDarkTheme
                                ? config.effectiveBoutiquePalette.inkColor
                                : AppColors.textPrimary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
