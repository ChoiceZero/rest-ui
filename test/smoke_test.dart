import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:rest_ui/app.dart';
import 'package:rest_ui/app_scope.dart';
import 'package:rest_ui/services/battery.dart';
import 'package:rest_ui/services/clock.dart';
import 'package:rest_ui/services/media.dart';
import 'package:rest_ui/services/weather.dart';
import 'package:rest_ui/settings/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _render(WidgetTester tester, Settings initial, Size size) async {
  SharedPreferences.setMockInitialValues({});
  final settings = await SettingsController.load();
  settings.update((_) => initial);
  final clock = ClockTicker();
  final weather = WeatherService(settings);
  final battery = BatteryService();
  final media = MediaService();

  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(AppScope(
    settings: settings,
    clock: clock,
    weather: weather,
    battery: battery,
    media: media,
    child: const RestApp(),
  ));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  expect(tester.takeException(), isNull);

  await tester.pumpWidget(const SizedBox());
  clock.dispose();
  weather.dispose();
  battery.dispose();
  media.dispose();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const sizes = {'landscape': Size(840, 390), 'portrait': Size(390, 840)};
  for (final style in UiStyle.values) {
    for (final entry in sizes.entries) {
      testWidgets('setup renders (${style.name}, ${entry.key})', (tester) async {
        await _render(tester, Settings(uiStyle: style), entry.value);
      });
      testWidgets('standby renders (${style.name}, ${entry.key})', (tester) async {
        await _render(
          tester,
          Settings(setupDone: true, uiStyle: style, checkerEnabled: true, showSeconds: true),
          entry.value,
        );
      });
    }
  }
}
