import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/standby/breathe_page.dart';
import 'package:rest_ui/ui/expressive.dart';
import 'package:rest_ui/widgets/more_faces.dart';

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

  test('the word clock rounds to five minutes and rolls into the next hour', () {
    String words(int h, int m) {
      final (a, b, c) = timeInWords(DateTime(2026, 1, 1, h, m));
      return '$a $b $c';
    }

    expect(words(9, 0), 'It’s nine o’clock');
    expect(words(9, 2), 'It’s nine o’clock');
    expect(words(9, 3), 'It’s five past nine');
    expect(words(9, 15), 'It’s quarter past nine');
    expect(words(9, 30), 'It’s half past nine');
    expect(words(9, 35), 'It’s twenty-five to ten');
    expect(words(9, 45), 'It’s quarter to ten');
    expect(words(9, 58), 'It’s ten o’clock');
    expect(words(23, 50), 'It’s ten to twelve');
    expect(words(0, 10), 'It’s ten past twelve');
  });

  test('box breathing goes in, hold, out, hold, four seconds each', () {
    expect(breathAt(0).$2, 'Breathe in');
    expect(breathAt(0).$4, closeTo(0, 0.001));
    expect(breathAt(4).$2, 'Hold');
    expect(breathAt(4).$4, closeTo(1, 0.001));
    expect(breathAt(10).$2, 'Breathe out');
    expect(breathAt(10).$4, closeTo(0.5, 0.01));
    expect(breathAt(13).$2, 'Hold');
    expect(breathAt(16).$1, 0);
    expect(breathAt(1.5).$3, 3);
  });
}
