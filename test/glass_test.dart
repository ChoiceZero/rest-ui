import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/settings/settings.dart';
import 'package:rest_ui/ui/surfaces.dart';
import 'package:rest_ui/ui/theme.dart';

void main() {
  testWidgets('glass on glass blurs the backdrop only once', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [RestTheme(style: UiStyle.glass, clockFont: TextStyle())]),
      home: Scaffold(
        body: Column(children: [
          // Like the mini player: a panel with glass buttons inside it.
          RestPanel(
            child: Row(children: [
              RestIconButton(icon: Icons.skip_previous, onPressed: () {}),
              RestIconButton(icon: Icons.pause, emphasized: true, onPressed: () {}),
              RestButton(label: 'Next', onPressed: () {}),
            ]),
          ),
          RestIconButton(icon: Icons.settings, onPressed: () {}),
        ]),
      ),
    ));

    // The panel and the lone button; the three nested buttons paint without one.
    expect(find.byType(BackdropFilter), findsNWidgets(2));
    expect(find.byType(Glass), findsNWidgets(5));
  });
}
