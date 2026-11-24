import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'services/battery.dart';
import 'services/clock.dart';
import 'services/media.dart';
import 'services/weather.dart';
import 'settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsController.load();
  runApp(AppScope(
    settings: settings,
    clock: ClockTicker(),
    weather: WeatherService(settings),
    battery: BatteryService(),
    media: MediaService(),
    child: const RestApp(),
  ));
}
