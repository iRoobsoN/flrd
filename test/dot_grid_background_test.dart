import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flrd/features/studio/presentation/widgets/dot_grid_background.dart';

void main() {
  group('DotGridPainter.visibleDotOffsets', () {
    test('count is proportional to the viewport, not the full canvas', () {
      final offsets = DotGridPainter.visibleDotOffsets(
        const Size(1600, 900),
        Matrix4.identity(),
      );

      // 1600/28 x 900/28 ≈ 58 x 33. The old painter drew ~76k dots
      // across the whole 10000x6000 canvas.
      expect(offsets.length, lessThan(2500));
      expect(offsets.length, greaterThan(1000));
    });

    test('all offsets fall inside the viewport', () {
      const size = Size(1280, 720);
      final offsets = DotGridPainter.visibleDotOffsets(
        size,
        Matrix4.identity()..translateByDouble(-500.0, -300.0, 0, 1),
      );

      for (final offset in offsets) {
        expect(offset.dx, inInclusiveRange(0, size.width));
        expect(offset.dy, inInclusiveRange(0, size.height));
      }
    });

    test('zooming far out coarsens the grid instead of exploding', () {
      final offsets = DotGridPainter.visibleDotOffsets(
        const Size(1600, 900),
        Matrix4.identity()..scaleByDouble(0.1, 0.1, 0.1, 1),
      );

      // Without coarsening this would be ~180k sub-pixel dots.
      expect(offsets.length, lessThan(20000));
    });

    test('panning shifts the pattern but keeps it on the grid', () {
      final base = DotGridPainter.visibleDotOffsets(
        const Size(280, 280),
        Matrix4.identity(),
      );
      final panned = DotGridPainter.visibleDotOffsets(
        const Size(280, 280),
        Matrix4.identity()..translateByDouble(10.0, 0.0, 0, 1),
      );

      expect(panned.first.dx, base.first.dx + 10);
    });
  });

  testWidgets('DotGridBackground paints and follows the controller',
      (tester) async {
    final controller = TransformationController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DotGridBackground(controller: controller),
        ),
      ),
    );
    expect(find.byType(DotGridBackground), findsOneWidget);

    controller.value = Matrix4.identity()
      ..translateByDouble(-120.0, -60.0, 0, 1)
      ..scaleByDouble(1.5, 1.5, 1.5, 1);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
