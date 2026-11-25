import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:rest_ui/app.dart';
import 'package:rest_ui/app_scope.dart';
import 'package:rest_ui/services/audio.dart';
import 'package:rest_ui/services/battery.dart';
import 'package:rest_ui/services/clock.dart';
import 'package:rest_ui/services/media.dart';
import 'package:rest_ui/services/timers.dart';
import 'package:rest_ui/services/weather.dart';
import 'package:rest_ui/settings/settings.dart';
import 'package:rest_ui/standby/tool_pages.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Boots the whole app with [initial] settings; returns the controller and
/// a teardown that disposes every service.
Future<(SettingsController, Future<void> Function())> _boot(
  WidgetTester tester,
  Settings initial,
  Size size,
) async {
  SharedPreferences.setMockInitialValues({});
  final settings = await SettingsController.load();
  settings.update((_) => initial);
  final clock = ClockTicker();
  final weather = WeatherService(settings);
  final battery = BatteryService();
  final media = MediaService();
  final chime = Chime(settings);
  final player = PlayerService(settings);
  final countdown = CountdownService(settings, chime);
  final stopwatch = StopwatchService();
  final pomodoro = PomodoroService(settings, chime);

  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(AppScope(
    settings: settings,
    clock: clock,
    weather: weather,
    battery: battery,
    media: media,
    player: player,
    countdown: countdown,
    stopwatch: stopwatch,
    pomodoro: pomodoro,
    child: const RestApp(),
  ));
  await _settle(tester);

  return (
    settings,
    () async {
      await tester.pumpWidget(const SizedBox());
      for (final d in [clock, weather, battery, media, player, countdown, stopwatch, pomodoro]) {
        d.dispose();
      }
      chime.dispose();
    },
  );
}

/// Background effects animate forever, so pump fixed time instead of settling.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    // No native audio in widget tests.
    for (final name in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => null);
    }
  });

  const sizes = {'landscape': Size(840, 390), 'portrait': Size(390, 840)};

  for (final style in UiStyle.values) {
    for (final entry in sizes.entries) {
      testWidgets('setup renders (${style.name}, ${entry.key})', (tester) async {
        final (_, teardown) = await _boot(tester, Settings(uiStyle: style), entry.value);
        expect(tester.takeException(), isNull);
        await teardown();
      });

      for (final page in StandbyPage.values) {
        testWidgets('${page.name} page renders (${style.name}, ${entry.key})', (tester) async {
          final (_, teardown) = await _boot(
            tester,
            Settings(
              setupDone: true,
              uiStyle: style,
              pages: [page],
              checkerEnabled: true,
              showSeconds: true,
            ),
            entry.value,
          );
          expect(tester.takeException(), isNull);
          await teardown();
        });
      }
    }
  }

  for (final fx in BackgroundFx.values) {
    testWidgets('${fx.name} background renders', (tester) async {
      final (_, teardown) = await _boot(
        tester,
        Settings(setupDone: true, backgroundFx: fx, pages: const [StandbyPage.clock]),
        sizes['landscape']!,
      );
      expect(tester.takeException(), isNull);
      await teardown();
    });
  }

  testWidgets('switching style keeps the current setup step', (tester) async {
    final (settings, teardown) = await _boot(tester, const Settings(), sizes['portrait']!);
    await tester.tap(find.text('Next'));
    await _settle(tester);
    expect(find.text('Choose a look'), findsOneWidget);

    settings.update((s) => s.copyWith(uiStyle: UiStyle.glass));
    await _settle(tester);
    expect(find.text('Choose a look'), findsOneWidget);
    expect(find.text('Rest UI'), findsNothing);

    settings.update((s) => s.copyWith(backgroundFx: BackgroundFx.aurora));
    await _settle(tester);
    expect(find.text('Choose a look'), findsOneWidget);
    await teardown();
  });

  testWidgets('switching style keeps the current standby page', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true),
      sizes['landscape']!,
    );
    await tester.tap(find.byTooltip('Timer'));
    await _settle(tester);
    expect(find.byType(TimerPage), findsOneWidget);

    settings.update((s) => s.copyWith(uiStyle: UiStyle.glass));
    await _settle(tester);
    expect(find.byType(TimerPage), findsOneWidget);
    await teardown();
  });

  testWidgets('countdown runs and pauses', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.timer], timerMinutes: 1),
      sizes['landscape']!,
    );
    expect(find.text('01:00'), findsOneWidget);
    await tester.tap(find.byTooltip('Start'));
    await _settle(tester);
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await _settle(tester);
    expect(find.byTooltip('Resume'), findsOneWidget);
    await teardown();
  });
}
