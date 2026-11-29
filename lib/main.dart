import 'package:flutter/material.dart';

import 'app.dart';
import 'app_scope.dart';
import 'services/audio.dart';
import 'services/battery.dart';
import 'services/clock.dart';
import 'services/media.dart';
import 'services/timers.dart';
import 'services/user_photos.dart';
import 'services/weather.dart';
import 'settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsController.load();
  final chime = Chime(settings);
  final photos = await UserPhotos.load();
  runApp(AppScope(
    settings: settings,
    clock: ClockTicker(),
    weather: WeatherService(settings),
    battery: BatteryService(),
    media: MediaService(),
    countdown: CountdownService(settings, chime),
    stopwatch: StopwatchService(),
    pomodoro: PomodoroService(settings, chime),
    photos: photos,
    child: const RestApp(),
  ));
}
