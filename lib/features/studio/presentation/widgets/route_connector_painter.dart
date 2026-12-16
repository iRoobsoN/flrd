import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../models/route_node.dart';

/// Live position override for the node currently being dragged so the canvas
/// can repaint connectors and move the dragged card at 60/120 FPS without
/// broadcasting Riverpod state updates on every pointer pixel.
typedef NodeDragOverride = ({String nodeId, Offset position});

/// Ultra-fast infinite viewport-space dot-grid synced directly to an
/// [InteractiveViewer]'s [TransformationController].
///
/// Instead of issuing ~76,000 individual `canvas.drawCircle` calls across a
/// `10,000 × 6,000` virtual sheet on every frame, this painter:
/// - Listens to [transformationController] via `super(repaint: ...)` (zero
///   widget rebuilds while panning/zooming, zero repaints while dragging nodes).
/// - Computes **only** the dots visible inside the current viewport.
/// - Doubles the grid stride automatically when zoomed far out so dot count
///   stays bounded and crisp even at `0.1x` scale.
/// - Submits all dots in **one single GPU call** via `canvas.drawRawPoints`.
class ViewportDotGridPainter extends CustomPainter {
  final TransformationController transformationController;
  final double baseSpacing;
  final double minScreenSpacing;
  final Color? dotColor;

  /// Reused coordinate buffer (`[x0, y0, x1, y1, ...]`) to avoid per-frame
  /// `Float32List` allocations while panning/zooming continuously.
  Float32List _buffer = Float32List(0);

  ViewportDotGridPainter({
    required this.transformationController,
    this.baseSpacing = 28.0,
    this.minScreenSpacing = 16.0,
    this.dotColor,
  }) : super(repaint: transformationController);

  /// Computes the screen-space stride between rendered dots for [scale],
  /// doubling [baseSpacing] by powers of two until >= [minScreenSpacing].
  static double effectiveScreenSpacing({
    required double scale,
    double baseSpacing = 28.0,
    double minScreenSpacing = 16.0,
  }) {
    final safeScale = scale.clamp(0.05, 10.0);
    var spacing = baseSpacing * safeScale;
    while (spacing < minScreenSpacing) {
      spacing *= 2.0;
    }
    return spacing;
  }

  /// Estimates the maximum number of dots painted for a given [viewportSize]
  /// and [scale] (exposed for deterministic performance tests).
  static int estimateDotCount({
    required Size viewportSize,
    required double scale,
    double baseSpacing = 28.0,
    double minScreenSpacing = 16.0,
  }) {
    if (viewportSize.isEmpty) return 0;
    final step = effectiveScreenSpacing(
      scale: scale,
      baseSpacing: baseSpacing,
      minScreenSpacing: minScreenSpacing,
    );
    final cols = (viewportSize.width / step).ceil() + 1;
    final rows = (viewportSize.height / step).ceil() + 1;
    return math.max(0, cols * rows);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final matrix = transformationController.value;
    final scale = matrix.getMaxScaleOnAxis().clamp(0.05, 10.0);
    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final step = effectiveScreenSpacing(
      scale: scale,
      baseSpacing: baseSpacing,
      minScreenSpacing: minScreenSpacing,
    );

    // Positive modulo keeps dots anchored seamlessly in negative world coords.
    final startX = ((tx % step) + step) % step;
    final startY = ((ty % step) + step) % step;

    final cols = ((size.width - startX) / step).floor() + 1;
    final rows = ((size.height - startY) / step).floor() + 1;
    if (cols <= 0 || rows <= 0) return;

    final neededFloats = cols * rows * 2;
    if (_buffer.length < neededFloats) {
      _buffer = Float32List(neededFloats);
    }

    var idx = 0;
    for (var x = startX; x <= size.width; x += step) {
      for (var y = startY; y <= size.height; y += step) {
        if (idx + 1 >= _buffer.length) break;
        _buffer[idx++] = x;
        _buffer[idx++] = y;
      }
    }
    if (idx == 0) return;

    final dotRadius = (1.15 * math.sqrt(scale)).clamp(0.9, 2.2);
    final dotPaint = Paint()
      ..color = dotColor ?? AppColors.border.withValues(alpha: 0.38)
      ..strokeWidth = dotRadius * 2.0
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final view = Float32List.sublistView(_buffer, 0, idx);
    canvas.drawRawPoints(ui.PointMode.points, view, dotPaint);
  }

  @override
  bool shouldRepaint(covariant ViewportDotGridPainter oldDelegate) {
    return oldDelegate.transformationController != transformationController ||
        oldDelegate.baseSpacing != baseSpacing ||
        oldDelegate.minScreenSpacing != minScreenSpacing ||
        oldDelegate.dotColor != dotColor;
  }
}

/// Paints curved Bezier connector arrows between [RouteNode] cards.
///
/// When hosted inside `AppStudioScreen`, the dot-grid is drawn separately by
/// [ViewportDotGridPainter] (`drawDotGrid: false`) so dragging or selecting a
/// node repaints only the lightweight connector paths. Passing [dragOverride]
/// lets connectors follow the dragged card at 60/120 FPS with zero widget
/// rebuilds.
class RouteConnectorPainter extends CustomPainter {
  final List<RouteNode> nodes;
  final String? selectedNodeId;
  final double cardWidth;
  final double cardHeight;
  final ValueListenable<NodeDragOverride?>? dragOverride;
  final bool drawDotGrid;

  const RouteConnectorPainter({
    required this.nodes,
    this.selectedNodeId,
    this.cardWidth = 260.0,
    this.cardHeight = 110.0,
    this.dragOverride,
    this.drawDotGrid = false,
  }) : super(repaint: dragOverride);

  @override
  void paint(Canvas canvas, Size size) {
    final clipBounds = canvas.getLocalClipBounds();

    if (drawDotGrid && !clipBounds.isEmpty) {
      _paintClippedDotGrid(canvas, clipBounds, size);
    }

    if (nodes.length < 2) return;

    final activeDrag = dragOverride?.value;
    final nodeMap = <String, RouteNode>{
      for (final n in nodes) n.id: n,
    };

    // Reuse Paint objects across all edges instead of allocating per edge.
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final arrowPaint = Paint()..style = PaintingStyle.fill;

    // Generous cull margin to avoid clipping wide cubic Bezier control points.
    final cullBounds = clipBounds.isEmpty ? null : clipBounds.inflate(400.0);

    for (final node in nodes) {
      final parentId = node.parentRouteId;
      if (parentId == null) continue;
      final parent = nodeMap[parentId];
      if (parent == null) continue;

      final parentPos =
          activeDrag != null && activeDrag.nodeId == parent.id
              ? activeDrag.position
              : parent.position;
      final nodePos =
          activeDrag != null && activeDrag.nodeId == node.id
              ? activeDrag.position
              : node.position;

      final parentHeight = parent.isCollapsed ? 38.0 : cardHeight;
      final nodeHeight = node.isCollapsed ? 38.0 : cardHeight;

      final start = Offset(
        parentPos.dx + cardWidth,
        parentPos.dy + (parentHeight / 2),
      );
      final end = Offset(
        nodePos.dx,
        nodePos.dy + (nodeHeight / 2),
      );

      if (cullBounds != null) {
        final minX = math.min(start.dx, end.dx);
        final maxX = math.max(start.dx, end.dx);
        final minY = math.min(start.dy, end.dy);
        final maxY = math.max(start.dy, end.dy);
        if (maxX < cullBounds.left ||
            minX > cullBounds.right ||
            maxY < cullBounds.top ||
            minY > cullBounds.bottom) {
          continue;
        }
      }

      final isHighlighted = node.id == selectedNodeId ||
          parent.id == selectedNodeId ||
          (activeDrag != null &&
              (activeDrag.nodeId == node.id || activeDrag.nodeId == parent.id));

      final strokeColor = isHighlighted
          ? AppColors.secondary
          : (node.isAIGenerated
              ? AppColors.secondary.withValues(alpha: 0.7)
              : (node.isProtected
                  ? AppColors.primary.withValues(alpha: 0.6)
                  : AppColors.textMuted.withValues(alpha: 0.4)));

      linePaint
        ..color = strokeColor
        ..strokeWidth = isHighlighted ? 2.5 : 1.8;

      final controlDistance = math.max(40.0, (end.dx - start.dx).abs() * 0.5);
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          start.dx + controlDistance,
          start.dy,
          end.dx - controlDistance,
          end.dy,
          end.dx,
          end.dy,
        );

      canvas.drawPath(path, linePaint);

      arrowPaint.color = strokeColor;
      _drawArrowHead(canvas, end, arrowPaint);
    }
  }

  void _paintClippedDotGrid(Canvas canvas, Rect clipBounds, Size size) {
    const spacing = 28.0;
    final left = math.max(0.0, (clipBounds.left / spacing).floor() * spacing);
    final top = math.max(0.0, (clipBounds.top / spacing).floor() * spacing);
    final right = math.min(size.width, clipBounds.right);
    final bottom = math.min(size.height, clipBounds.bottom);
    if (right <= left || bottom <= top) return;

    final cols = ((right - left) / spacing).floor() + 1;
    final rows = ((bottom - top) / spacing).floor() + 1;
    final coords = Float32List(cols * rows * 2);
    var idx = 0;
    for (var x = left; x <= right; x += spacing) {
      for (var y = top; y <= bottom; y += spacing) {
        if (idx + 1 >= coords.length) break;
        coords[idx++] = x;
        coords[idx++] = y;
      }
    }
    if (idx == 0) return;

    final dotPaint = Paint()
      ..color = AppColors.border.withValues(alpha: 0.35)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawRawPoints(
      ui.PointMode.points,
      Float32List.sublistView(coords, 0, idx),
      dotPaint,
    );
  }

  void _drawArrowHead(Canvas canvas, Offset endPoint, Paint arrowPaint) {
    const arrowLength = 7.0;
    const arrowWidth = 5.0;

    final arrowPath = Path()
      ..moveTo(endPoint.dx, endPoint.dy)
      ..lineTo(endPoint.dx - arrowLength, endPoint.dy - arrowWidth)
      ..lineTo(endPoint.dx - arrowLength + 2, endPoint.dy)
      ..lineTo(endPoint.dx - arrowLength, endPoint.dy + arrowWidth)
      ..close();

    canvas.drawPath(arrowPath, arrowPaint);
  }

  @override
  bool shouldRepaint(covariant RouteConnectorPainter oldDelegate) {
    return oldDelegate.nodes != nodes ||
        oldDelegate.selectedNodeId != selectedNodeId ||
        oldDelegate.cardWidth != cardWidth ||
        oldDelegate.cardHeight != cardHeight ||
        oldDelegate.dragOverride != dragOverride ||
        oldDelegate.drawDotGrid != drawDotGrid;
  }
}
