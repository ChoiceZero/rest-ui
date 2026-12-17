import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/ui/expressive.dart';

void main() {
  test('wavy shapes stay inside their box and dip by their depth', () {
    const rect = Rect.fromLTWH(0, 0, 200, 100);
    for (final shape in const [WavyShape.cookie(), WavyShape.clover(), WavyShape.sunny()]) {
      final bounds = shape.getOuterPath(rect).getBounds();
      expect(bounds.width, lessThanOrEqualTo(100.01), reason: '$shape');
      // Peaks reach the circle, valleys sit depth × radius inside it.
      expect(shape.getOuterPath(rect).contains(const Offset(100, 50)), isTrue);
    }
    const clover = WavyShape.clover();
    final path = clover.getOuterPath(const Rect.fromLTWH(0, 0, 100, 100));
    // A valley sits on the axes, a petal on the diagonal.
    expect(path.contains(const Offset(50, 50 - 50 * (1 - 0.36) - 2)), isFalse);
    expect(path.contains(const Offset(50 + 30, 50 + 30)), isTrue);
  });

  testWidgets('wavy progress draws empty, part and full, linear and circular', (tester) async {
    for (final circular in [false, true]) {
      for (final value in [0.0, 0.4, 1.0]) {
        await tester.pumpWidget(MaterialApp(
          home: Center(child: SizedBox(width: 200, child: WavyProgress(value: value, circular: circular))),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
