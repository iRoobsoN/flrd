import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Dot-grid background for the flowchart canvas.
///
/// The grid is painted in *viewport* coordinates, behind the
/// [InteractiveViewer], instead of inside the transformed canvas layer.
/// That way only the dots that fit on screen are generated — roughly
/// 1.8k for a 1600x900 viewport at scale 1 — instead of painting the
/// whole 10000x6000 canvas (~76k dots) and rasterizing a huge layer
/// that then has to be transformed on every pan/zoom frame.
///
/// The painter follows the viewer's [TransformationController], so the
/// grid still pans and zooms together with the nodes: the spacing is
/// scaled and the pattern is offset by the current translation.
class DotGridBackground extends StatelessWidget {
  final TransformationController controller;

  const DotGridBackground({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return CustomPaint(
          painter: DotGridPainter(transform: controller.value),
          size: Size.infinite,
        );
      },
    );
  }
}

class DotGridPainter extends CustomPainter {
  /// Current InteractiveViewer transform (scale + translation).
  final Matrix4 transform;

  /// Grid spacing in canvas coordinates, before scaling.
  static const double baseSpacing = 28.0;

  /// Smallest on-screen spacing we are willing to paint. When zoomed
  /// far out the grid coarsens (spacing doubles) instead of generating
  /// hundreds of thousands of sub-pixel dots.
  static const double minScreenSpacing = 14.0;

  const DotGridPainter({required this.transform});

  /// Offsets of the dots that fall inside [size] for [transform].
  ///
  /// Exposed for tests: the count must stay proportional to the
  /// viewport, never to the full canvas size.
  static List<Offset> visibleDotOffsets(Size size, Matrix4 transform) {
    final scale = transform.getMaxScaleOnAxis();
    var spacing = baseSpacing * scale;
    if (spacing <= 0) return const [];
    while (spacing < minScreenSpacing) {
      spacing *= 2;
    }

    final translation = transform.getTranslation();
    // Dart's % is Euclidean, so this stays in [0, spacing) even for
    // negative translations when panning past the origin.
    final startX = translation.x % spacing;
    final startY = translation.y % spacing;

    final offsets = <Offset>[];
    for (var x = startX; x <= size.width; x += spacing) {
      for (var y = startY; y <= size.height; y += spacing) {
        offsets.add(Offset(x, y));
      }
    }
    return offsets;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final offsets = visibleDotOffsets(size, transform);
    if (offsets.isEmpty) return;

    final scale = transform.getMaxScaleOnAxis();
    final paint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.35)
      ..strokeWidth = (2.0 * scale).clamp(1.0, 3.0)
      ..strokeCap = StrokeCap.round;

    // One batched call instead of one drawCircle per dot.
    canvas.drawPoints(ui.PointMode.points, offsets, paint);
  }

  @override
  bool shouldRepaint(covariant DotGridPainter oldDelegate) {
    return oldDelegate.transform != transform;
  }
}
