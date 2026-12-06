import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/settings/settings.dart';
import 'package:rest_ui/ui/theme.dart';
import 'package:rest_ui/widgets/vertical_stack.dart';

void main() {
  testWidgets('a mouse wheel moves one whole item at a time', (tester) async {
    final changes = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [RestTheme(style: UiStyle.material, clockFont: TextStyle())],
        ),
        home: VerticalStack<String>(
          items: const ['a', 'b', 'c'],
          index: 0,
          motion: true,
          railVisible: false,
          onChanged: changes.add,
          builder: (item) => Center(child: Text(item)),
        ),
      ),
    );

    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    final at = tester.getCenter(find.byType(VerticalStack<String>));
    await tester.sendEventToBinding(pointer.hover(at));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 20), timeStamp: const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(find.text('b'), findsOneWidget);
    expect(find.text('a'), findsNothing);
    expect(changes, [1]);

    // Part of the same flick: ignored.
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 20), timeStamp: const Duration(milliseconds: 1100)));
    await tester.pumpAndSettle();
    expect(find.text('b'), findsOneWidget);

    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -20), timeStamp: const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(find.text('a'), findsOneWidget);
    expect(changes.last, 0);
  });
}
