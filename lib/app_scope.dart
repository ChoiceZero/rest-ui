import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'services/battery.dart';
import 'services/calendar.dart';
import 'services/clock.dart';
import 'services/media.dart';
import 'services/timers.dart';
import 'services/user_photos.dart';
import 'services/weather.dart';
import 'settings/settings.dart';

/// Hands the app-wide services down the tree.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.clock,
    required this.weather,
    required this.battery,
    required this.media,
    required this.countdown,
    required this.stopwatch,
    required this.pomodoro,
    required this.photos,
    required this.calendar,
    required super.child,
  });

  final SettingsController settings;
  final ClockTicker clock;
  final WeatherService weather;
  final BatteryService battery;
  final MediaService media;
  final CountdownService countdown;
  final StopwatchService stopwatch;
  final PomodoroService pomodoro;
  final UserPhotos photos;
  final CalendarService calendar;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  static AppScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>();

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}

const repoUrl = 'https://github.com/ChoiceZero/rest-ui';
const websiteUrl = 'https://choicezero.github.io/rest-ui/';
const releasesUrl = '$repoUrl/releases/latest';
const coffeeUrl = 'https://buymeacoffee.com/choicezero';

Future<void> openUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

Future<void> openRepo() => openUrl(repoUrl);
