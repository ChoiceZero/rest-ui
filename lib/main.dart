import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'app_scope.dart';
import 'services/audio.dart';
import 'services/battery.dart';
import 'services/calendar.dart';
import 'services/clock.dart';
import 'services/media.dart';
import 'services/timers.dart';
import 'services/user_photos.dart';
import 'services/weather.dart';
import 'settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Google Sans Flex'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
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
    calendar: CalendarService(settings),
    child: const RestApp(),
  ));
}
