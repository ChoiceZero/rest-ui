import 'dart:async';
import 'dart:convert';
import 'dart:io' show sleep;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:rest_ui/app.dart';
import 'package:rest_ui/app_scope.dart';
import 'package:rest_ui/services/audio.dart';
import 'package:rest_ui/services/battery.dart';
import 'package:rest_ui/services/calendar.dart';
import 'package:rest_ui/services/clock.dart';
import 'package:rest_ui/services/local_player.dart';
import 'package:rest_ui/services/media.dart';
import 'package:rest_ui/services/timers.dart';
import 'package:rest_ui/services/user_photos.dart';
import 'package:rest_ui/services/weather.dart';
import 'package:rest_ui/settings/settings.dart';
import 'package:rest_ui/standby/links_page.dart';
import 'package:rest_ui/standby/pages.dart';
import 'package:rest_ui/standby/standby_screen.dart';
import 'package:rest_ui/standby/tool_pages.dart';
import 'package:rest_ui/ui/effects.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'media_test.dart' show FakeEngine, twoTracks;
import 'photos_test.dart' show MemoryPhotoFiles, onePixelPng;

/// Boots the whole app with [initial] settings; returns the controller and
/// a teardown that disposes every service.
Future<(SettingsController, Future<void> Function())> _boot(
  WidgetTester tester,
  Settings initial,
  Size size, {
  MediaBackend? media,
  UserPhotos? photos,
  void Function(WeatherService weather)? setUpWeather,
  http.Client? calendarClient,
}) async {
  SharedPreferences.setMockInitialValues({});
  final settings = await SettingsController.load();
  settings.update((_) => initial);
  final clock = ClockTicker();
  final weather = WeatherService(settings);
  // Tests have no network: set the weather by hand instead.
  setUpWeather?.call(weather);
  final battery = BatteryService();
  final mediaService = MediaService(backend: media ?? _FakeMedia());
  final chime = Chime(settings);
  final countdown = CountdownService(settings, chime);
  final stopwatch = StopwatchService();
  final pomodoro = PomodoroService(settings, chime);
  photos ??= await UserPhotos.load(MemoryPhotoFiles());
  final calendar = CalendarService(settings, client: calendarClient);

  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(AppScope(
    settings: settings,
    clock: clock,
    weather: weather,
    battery: battery,
    media: mediaService,
    countdown: countdown,
    stopwatch: stopwatch,
    pomodoro: pomodoro,
    photos: photos,
    calendar: calendar,
    child: const RestApp(),
  ));
  await _settle(tester);

  return (
    settings,
    () async {
      await tester.pumpWidget(const SizedBox());
      for (final d in [clock, weather, battery, mediaService, countdown, stopwatch, pomodoro, calendar]) {
        d.dispose();
      }
      chime.dispose();
    },
  );
}

/// Plays a fixed track so the Now playing page has content.
class _FakeMedia implements MediaBackend {
  _FakeMedia({this.art});

  /// Cover art sent with the session.
  final Uint8List? art;
  final _events = StreamController<Map<Object?, Object?>>.broadcast();
  final commands = <String>[];

  @override
  Stream<Map<Object?, Object?>> get updates => _events.stream;

  @override
  Future<bool> hasAccess() async => true;

  @override
  Future<void> refresh() async => _events.add({
        'access': true,
        'session': {
          'title': 'Night Drive',
          'artist': 'Test Artist',
          'appName': 'Music',
          'playing': true,
          'position': 30000,
          'duration': 200000,
          'canSeek': true,
          'art': ?art,
        },
      });

  @override
  Future<void> command(String method, [Object? argument]) async => commands.add(method);

  @override
  void dispose() => _events.close();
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

    settings.update((s) => s.copyWith(backgroundFx: BackgroundFx.dotTerrain));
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
    await tester.tap(find.byTooltip('Timers'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Down'));
    await _settle(tester);
    expect(find.byType(TimerPage), findsOneWidget);

    settings.update((s) => s.copyWith(uiStyle: UiStyle.glass));
    await _settle(tester);
    expect(find.byType(TimerPage), findsOneWidget);
    await teardown();
  });

  testWidgets('glass background drifts without errors', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, uiStyle: UiStyle.glass, pages: [StandbyPage.clock]),
      sizes['landscape']!,
    );
    // The colour fields move every two minutes, over 24 seconds.
    await tester.pump(const Duration(minutes: 2));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('the glass preview in Settings still blurs inside a glass section', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, uiStyle: UiStyle.glass, pages: [StandbyPage.clock]),
      sizes['portrait']!,
    );
    await tester.tap(find.byTooltip('Settings'));
    await _settle(tester);
    final previews = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_MiniStandby');
    expect(previews, findsNWidgets(2));
    // The Material preview has none; the glass one has a blur per panel.
    expect(find.descendant(of: previews, matching: find.byType(BackdropFilter)), findsNWidgets(2));
    await teardown();
  });

  test('tool pages share one slot of the pager, and Info tops the clock slot', () {
    expect(pageSlots(StandbyPage.values), [
      [StandbyPage.info, StandbyPage.clock],
      [StandbyPage.calendar],
      [StandbyPage.tasks],
      [StandbyPage.weather],
      [StandbyPage.nowPlaying],
      [StandbyPage.links],
      [StandbyPage.pomodoro, StandbyPage.timer, StandbyPage.stopwatch, StandbyPage.breathe],
      [StandbyPage.scenery],
    ]);
    expect(pageSlots(const [StandbyPage.stopwatch, StandbyPage.scenery]), [
      [StandbyPage.stopwatch],
      [StandbyPage.scenery],
    ]);
  });

  for (final style in UiStyle.values) {
    for (final entry in sizes.entries) {
      testWidgets('tool stack cycles with its buttons and swipes (${style.name}, ${entry.key})', (tester) async {
        final (_, teardown) = await _boot(
          tester,
          Settings(
            setupDone: true,
            uiStyle: style,
            pages: const [StandbyPage.clock, StandbyPage.timer, StandbyPage.stopwatch, StandbyPage.pomodoro],
          ),
          entry.value,
        );
        // One navbar entry for the three tool pages.
        expect(find.byTooltip('Timers'), findsOneWidget);
        expect(find.byTooltip('Pomodoro'), findsNothing);
        await tester.tap(find.byTooltip('Timers'));
        await _settle(tester);
        expect(find.byType(PomodoroPage), findsOneWidget);

        await tester.tap(find.byTooltip('Down'));
        await _settle(tester);
        expect(find.byType(TimerPage), findsOneWidget);
        await tester.tap(find.byTooltip('Down'));
        await _settle(tester);
        expect(find.byType(StopwatchPage), findsOneWidget);
        await tester.tap(find.byTooltip('Down')); // wraps to the top
        await _settle(tester);
        expect(find.byType(PomodoroPage), findsOneWidget);
        await tester.tap(find.byTooltip('Up')); // and back to the bottom
        await _settle(tester);
        expect(find.byType(StopwatchPage), findsOneWidget);

        await tester.fling(find.byType(StopwatchPage), const Offset(0, 300), 1000);
        await _settle(tester);
        expect(find.byType(TimerPage), findsOneWidget);
        expect(tester.takeException(), isNull);
        await teardown();
      });
    }
  }

  testWidgets('the tool stack keeps its page across horizontal swipes', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.clock, StandbyPage.timer, StandbyPage.stopwatch, StandbyPage.scenery]),
      sizes['landscape']!,
    );
    Future<void> swipe(double dx) async {
      await tester.fling(find.byType(PageView).first, Offset(dx, 0), 1000);
      await _settle(tester);
    }

    await swipe(-400); // to the stack
    await swipe(-400); // to scenery
    await swipe(400); // back to the stack
    expect(find.byType(TimerPage), findsOneWidget);
    await tester.tap(find.byTooltip('Down'));
    await _settle(tester);
    expect(find.byType(StopwatchPage), findsOneWidget);
    await swipe(400); // to the clock
    await swipe(-400); // back to the stack
    expect(find.byType(StopwatchPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  for (final style in UiStyle.values) {
    for (final entry in sizes.entries) {
      for (final face in ClockFace.values) {
        testWidgets('${face.name} clock face renders (${style.name}, ${entry.key})', (tester) async {
          final (_, teardown) = await _boot(
            tester,
            Settings(
              setupDone: true,
              uiStyle: style,
              clockFace: face,
              use24h: style == UiStyle.material, // both formats fit
              pages: const [StandbyPage.clock, StandbyPage.timer],
            ),
            entry.value,
            setUpWeather: (w) => w.report = WeatherReport(
              placeName: 'Bilbao',
              temperature: 13.4,
              apparent: 11.2,
              sky: Sky.partlyCloudy, // the longest label
              isDay: true,
              high: 15,
              low: 8,
              hours: const [],
              fetchedAt: DateTime.now(),
            ),
          );
          // The bold face shows when a running timer will ring.
          AppScope.of(tester.element(find.byType(StandbyScreen))).countdown.start();
          await _settle(tester);
          expect(find.byWidgetPredicate((w) => w is ClockPage && w.face == face), findsOneWidget);
          expect(tester.takeException(), isNull);
          await teardown();
        });
      }
    }
  }

  testWidgets('clock faces cycle with the buttons and swipes, and the choice is kept', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.clock, StandbyPage.timer]),
      sizes['landscape']!,
    );
    ClockFace shown() => tester.widget<ClockPage>(find.byType(ClockPage)).face;
    expect(shown(), ClockFace.digital);

    await tester.tap(find.byTooltip('Down'));
    await _settle(tester);
    expect(shown(), ClockFace.bold);
    expect(settings.value.clockFace, ClockFace.bold);

    await tester.tap(find.byTooltip('Up'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Up')); // wraps to the bottom
    await _settle(tester);
    expect(shown(), ClockFace.values.last);

    await tester.fling(find.byType(ClockPage), const Offset(0, 300), 1000);
    await _settle(tester);
    expect(shown(), ClockFace.values[ClockFace.values.length - 2]);
    expect(settings.value.clockFace, ClockFace.values[ClockFace.values.length - 2]);

    // Chosen in Settings, the clock page follows.
    settings.update((s) => s.copyWith(clockFace: ClockFace.bold));
    await _settle(tester);
    expect(shown(), ClockFace.bold);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('Info is the first vertical slide of the clock tab', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.clock, StandbyPage.info, StandbyPage.calendar]),
      sizes['landscape']!,
    );
    expect(find.byType(ClockPage), findsOneWidget);
    expect(find.byType(InfoPage), findsNothing);
    await tester.tap(find.byTooltip('Up'));
    await _settle(tester);
    expect(find.byType(InfoPage), findsOneWidget);
    expect(settings.value.clockFace, ClockFace.digital);
    await tester.tap(find.byTooltip('Down'));
    await _settle(tester);
    expect(tester.widget<ClockPage>(find.byType(ClockPage)).face, ClockFace.digital);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('a clock face picked in Settings shows on the clock page', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.clock]),
      sizes['portrait']!,
    );
    await tester.tap(find.byTooltip('Settings'));
    await _settle(tester);
    final chip = find.widgetWithText(ChoiceChip, 'Code rain');
    await tester.ensureVisible(chip);
    await _settle(tester);
    await tester.tap(chip);
    await _settle(tester);
    expect(settings.value.clockFace, ClockFace.codeRain);
    await tester.pageBack();
    await _settle(tester);
    expect(tester.widget<ClockPage>(find.byType(ClockPage)).face, ClockFace.codeRain);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('the live pill of a running timer jumps to it inside the stack', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.clock, StandbyPage.timer, StandbyPage.pomodoro]),
      sizes['landscape']!,
    );
    AppScope.of(tester.element(find.byType(StandbyScreen))).countdown.start();
    await tester.tap(find.byTooltip('Timers'));
    await _settle(tester);
    expect(find.byType(PomodoroPage), findsOneWidget);
    await tester.tap(find.byIcon(Icons.hourglass_bottom_rounded).first); // the pill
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

  for (final t in PageTransition.values) {
    testWidgets('${t.name} transition renders mid-swipe', (tester) async {
      final (_, teardown) = await _boot(
        tester,
        Settings(setupDone: true, pageTransition: t, pages: const [StandbyPage.clock, StandbyPage.nowPlaying]),
        sizes['landscape']!,
      );
      final gesture = await tester.startGesture(tester.getCenter(find.byType(PageView).first));
      await gesture.moveBy(const Offset(-40, 0)); // claims the drag
      await gesture.moveBy(const Offset(-250, 0));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull); // mid-transition frame
      await gesture.moveBy(const Offset(-300, 0));
      await gesture.up();
      await _settle(tester);
      expect(find.text('Night Drive'), findsOneWidget);
      await teardown();
    });
  }

  testWidgets('a far page stays in place when the screen rotates', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pageTransition: PageTransition.depth),
      sizes['portrait']!,
    );
    await tester.ensureVisible(find.byTooltip('Links'));
    await tester.tap(find.byTooltip('Links'));
    await _settle(tester);
    // Fills the pager exactly; the pager itself may be nudged against burn-in.
    Rect pager() => tester.getRect(find.byType(PageView).first);
    expect(tester.getRect(find.byType(LinksPage)), pager());

    tester.view.physicalSize = sizes['landscape']! * 3;
    await tester.pump();
    expect(pager().size, sizes['landscape']!);
    expect(tester.getRect(find.byType(LinksPage)), pager());
    await teardown();
  });

  testWidgets('stopwatch display runs after Start', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.stopwatch]),
      sizes['landscape']!,
    );
    expect(find.text('00:00.00'), findsOneWidget);
    await tester.tap(find.byTooltip('Start'));
    await tester.pump();
    // Only frames, no unrelated rebuilds: the ticker alone must move the time.
    sleep(const Duration(milliseconds: 300)); // real time, which Stopwatch measures
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('00:00.00'), findsNothing);
    await teardown();
  });

  testWidgets('now playing shows the device session', (tester) async {
    final fake = _FakeMedia();
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.nowPlaying]),
      sizes['landscape']!,
      media: fake,
    );
    expect(find.text('Night Drive'), findsOneWidget);
    // The source app sits in a pill between the elapsed and total time.
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('3:20'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous'));
    await tester.tap(find.byTooltip('Pause'));
    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    expect(fake.commands, ['previous', 'toggle', 'next']);
    await teardown();
  });

  testWidgets('album art fills the background and tints the theme', (tester) async {
    // An 8×8 solid red PNG.
    final red = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGO4oKCAFTEMLQkAvk5EAfjoixEAAAAASUVORK5CYII=');
    final (settings, teardown) = await _boot(
      tester,
      const Settings(
        setupDone: true,
        backgroundFx: BackgroundFx.albumArt,
        accentSeed: 0xFF0B57D0, // blue, so a red accent can only come from the art
        pages: [StandbyPage.clock],
      ),
      sizes['landscape']!,
      media: _FakeMedia(art: red),
    );
    expect(find.descendant(of: find.byType(AlbumArtBackdrop), matching: find.byType(Image)), findsOneWidget);

    Color primary() => Theme.of(tester.element(find.byType(StandbyScreen))).colorScheme.primary;
    final blue = primary();
    expect(HSVColor.fromColor(blue).hue, inInclusiveRange(190, 260));

    // Extracting colours decodes the image, which needs real async.
    await tester.runAsync(() async => settings.update((s) => s.copyWith(colorSource: ColorSource.albumArt)));
    for (var i = 0; i < 20 && primary() == blue; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 300)); // theme cross-fade
    }
    await tester.pump(const Duration(milliseconds: 500));
    // Real async also lets the battery plugin's (absent) channel fail.
    expect(tester.takeException(), anyOf(isNull, isA<MissingPluginException>()));
    final hue = HSVColor.fromColor(primary()).hue;
    expect(hue < 40 || hue > 320, isTrue, reason: 'primary $hue should be red');

    settings.update((s) => s.copyWith(colorSource: ColorSource.accent));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(primary(), blue);
    await teardown();
  });

  testWidgets('the landscape photo can set the theme colours', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, accentSeed: 0xFF0B57D0, pages: [StandbyPage.clock]),
      sizes['landscape']!,
    );
    Color primary() => Theme.of(tester.element(find.byType(StandbyScreen))).colorScheme.primary;
    final blue = primary();
    await tester.runAsync(
      () async => settings.update((s) => s.copyWith(colorSource: ColorSource.photo, scenePhoto: () => 'desert-dunes')),
    );
    for (var i = 0; i < 20 && primary() == blue; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), anyOf(isNull, isA<MissingPluginException>()));
    expect(primary(), isNot(blue));
    await teardown();
  });

  testWidgets('info page has a mini player for the device session', (tester) async {
    final fake = _FakeMedia();
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.info]),
      sizes['landscape']!,
      media: fake,
    );
    expect(find.text('Night Drive'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    expect(fake.commands, ['toggle', 'next']);
    await teardown();
  });

  testWidgets('calendar page shows today', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.calendar]),
      sizes['landscape']!,
    );
    final now = DateTime.now();
    expect(find.text('Week ${isoWeek(now)}'), findsOneWidget);
    expect(find.text('${now.day}'), findsWidgets);
    await teardown();
  });

  for (final entry in sizes.entries) {
    testWidgets('weather page shows now and the coming hours (${entry.key})', (tester) async {
      final now = DateTime(2026, 11, 29, 14);
      final (_, teardown) = await _boot(
        tester,
        const Settings(setupDone: true, pages: [StandbyPage.weather]),
        entry.value,
        setUpWeather: (w) => w.report = WeatherReport(
          placeName: 'Bilbao',
          temperature: 13.4,
          apparent: 11.2,
          sky: Sky.rain,
          isDay: true,
          high: 15,
          low: 8,
          hours: [for (var i = 1; i <= 6; i++) HourForecast(now.add(Duration(hours: i)), 13.0 - i, Sky.cloudy, true)],
          fetchedAt: now,
        ),
      );
      expect(find.text('BILBAO'), findsOneWidget);
      expect(find.text('13°'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);
      expect(find.text('Rain'), findsOneWidget);
      expect(find.text('H 15°  L 8°  ·  Feels 11°'), findsOneWidget);
      expect(find.text('15:00'), findsOneWidget);
      expect(find.text('20:00'), findsOneWidget);
      expect(find.text('7°'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await teardown();
    });
  }

  testWidgets('weather follows the chosen unit at once, labelled C or F', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.weather]),
      sizes['landscape']!,
      setUpWeather: (w) => w.report = WeatherReport(
        placeName: 'Vitoria-Gasteiz',
        temperature: 8.5,
        apparent: 5.3,
        sky: Sky.clear,
        isDay: true,
        high: 12,
        low: 2.2,
        hours: [HourForecast(DateTime(2026, 12, 2, 13), 10.2, Sky.clear, true)],
        fetchedAt: DateTime.now(),
      ),
    );
    expect(find.text('9°'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('H 12°  L 2°  ·  Feels 5°'), findsOneWidget);

    settings.update((s) => s.copyWith(tempUnit: TempUnit.fahrenheit));
    await _settle(tester);
    expect(find.text('47°'), findsOneWidget);
    expect(find.text('F'), findsOneWidget);
    expect(find.text('H 54°  L 36°  ·  Feels 42°'), findsOneWidget);
    expect(find.text('50°'), findsOneWidget); // the coming hour

    settings.update((s) => s.copyWith(tempUnit: TempUnit.celsius));
    await _settle(tester);
    expect(find.text('9°'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    await teardown();
  });

  testWidgets('weather page offers to retry when the weather is unavailable', (tester) async {
    final (_, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.weather]),
      sizes['landscape']!,
      setUpWeather: (w) => w.status = WeatherStatus.error,
    );
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await teardown();
  });

  for (final page in [StandbyPage.info, StandbyPage.nowPlaying]) {
    testWidgets('${page.name} page opens files when the app plays them itself', (tester) async {
      final (_, teardown) = await _boot(
        tester,
        Settings(setupDone: true, pages: [page]),
        sizes['landscape']!,
        media: LocalPlayerBackend(engine: FakeEngine(), pick: () async => twoTracks()),
      );
      expect(find.text('Play music from this device'), findsOneWidget);
      await tester.tap(find.text('Open files'));
      await _settle(tester);
      expect(find.text('First'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsOneWidget);
      await teardown();
    });
  }

  testWidgets('links page adds, edits and removes a favorite link', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.links]),
      sizes['landscape']!,
    );
    expect(find.text('Add the sites you open most.'), findsOneWidget);

    await tester.tap(find.text('Add link'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Web address'), 'not a url');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(find.text('Enter a web address, like example.com'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Web address'), 'www.example.com/news');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(settings.value.links, const [FavoriteLink(name: 'example.com', url: 'https://www.example.com/news')]);
    expect(find.text('example.com'), findsNWidgets(2)); // name and host

    await tester.longPress(find.text('example.com').first);
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Name (optional)'), 'News');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(settings.value.links.single.name, 'News');
    expect(find.text('News'), findsOneWidget);

    await tester.longPress(find.text('News'));
    await _settle(tester);
    await tester.tap(find.text('Remove'));
    await _settle(tester);
    expect(settings.value.links, isEmpty);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets("scenery page shows, picks and removes the user's own photo", (tester) async {
    final photos = await UserPhotos.load(MemoryPhotoFiles());
    final id = await photos.add(onePixelPng);
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.scenery]),
      sizes['landscape']!,
      photos: photos,
    );

    await tester.tap(find.byTooltip('Choose photo'));
    await _settle(tester);
    expect(find.text('Add from device'), findsOneWidget);
    await tester.tap(find.text('Your photo'));
    await _settle(tester);
    expect(settings.value.scenePhoto, id);
    // The user's photo has no CC0 credit line.
    expect(find.textContaining('(CC0)'), findsNothing);

    await tester.tap(find.byTooltip('Choose photo'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Remove photo'));
    await _settle(tester);
    expect(find.text('Your photo'), findsNothing);
    expect(photos.photos, isEmpty);
    expect(settings.value.scenePhoto, isNull);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('settings has an About section with the version and the repo link', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Rest UI',
      packageName: 'rest_ui',
      version: '9.8.7',
      buildNumber: '1',
      buildSignature: '',
    );
    final (_, teardown) = await _boot(tester, const Settings(setupDone: true), sizes['portrait']!);
    await tester.tap(find.byTooltip('Settings'));
    await _settle(tester);
    await tester.scrollUntilVisible(find.text('Run setup again'), 400, scrollable: find.byType(Scrollable).first);
    await _settle(tester);
    expect(find.text('Rest UI 9.8.7'), findsOneWidget);
    await tester.tap(find.text('Rest UI 9.8.7'));
    await _settle(tester);
    expect(find.text('Version 9.8.7'), findsOneWidget);
    for (final label in ['ChoiceZero', 'Source code', 'Website', 'Latest release', 'Buy me a coffee', 'Open-source licenses']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('github.com/ChoiceZero/rest-ui'), findsWidgets);
    await tester.ensureVisible(find.text('Privacy'));
    await _settle(tester);
    await tester.tap(find.text('Privacy'));
    await _settle(tester);
    expect(find.textContaining('Open-Meteo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('tasks can be added, ticked off and cleared', (tester) async {
    final (settings, teardown) = await _boot(
      tester,
      const Settings(setupDone: true, pages: [StandbyPage.tasks]),
      sizes['landscape']!,
    );
    expect(find.text('Nothing to do'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Water the plants');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(settings.value.tasks, const [TaskItem(title: 'Water the plants')]);
    expect(find.text('1 to do · 0 done'), findsOneWidget);
    await tester.tap(find.text('Water the plants'));
    await _settle(tester);
    expect(settings.value.tasks.single.done, isTrue);
    await tester.tap(find.text('Clear done'));
    await _settle(tester);
    expect(settings.value.tasks, isEmpty);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  testWidgets('a calendar link fills the agenda and its to-dos join the tasks', (tester) async {
    final soon = DateTime.now().add(const Duration(hours: 2)).toUtc();
    String stamp(DateTime d) =>
        '${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}T'
        '${'${d.hour}'.padLeft(2, '0')}${'${d.minute}'.padLeft(2, '0')}00Z';
    final ics = [
      'BEGIN:VCALENDAR',
      'BEGIN:VEVENT',
      'UID:1',
      'SUMMARY:Dentist',
      'DTSTART:${stamp(soon)}',
      'DTEND:${stamp(soon.add(const Duration(hours: 1)))}',
      'END:VEVENT',
      'BEGIN:VTODO',
      'SUMMARY:Send the invoice',
      'END:VTODO',
      'END:VCALENDAR',
    ].join('\r\n');
    final client = MockClient((req) async => http.Response(ics, 200));
    final (_, teardown) = await _boot(
      tester,
      const Settings(
        setupDone: true,
        pages: [StandbyPage.calendar, StandbyPage.tasks],
        calendarFeeds: ['https://calendar.example.com/basic.ics'],
      ),
      sizes['landscape']!,
      calendarClient: client,
    );
    expect(find.text('UP NEXT'), findsOneWidget);
    expect(find.text('Dentist'), findsOneWidget);
    await tester.tap(find.byTooltip('Tasks'));
    await _settle(tester);
    expect(find.text('Send the invoice'), findsOneWidget);
    expect(find.text('From your calendars'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await teardown();
  });

  test('ISO week numbers', () {
    expect(isoWeek(DateTime(2026, 1, 1)), 1);
    expect(isoWeek(DateTime(2027, 1, 1)), 53);
    expect(isoWeek(DateTime(2026, 11, 26)), 48);
  });

  test('an unknown saved clock face falls back to digital', () {
    expect(Settings.fromJson(const {'clockFace': 'sundial'}).clockFace, ClockFace.digital);
    expect(Settings.fromJson(const Settings(clockFace: ClockFace.codeRain).toJson()).clockFace, ClockFace.codeRain);
  });

  test('background effect labels cover every option', () {
    for (final fx in BackgroundFx.values) {
      expect(fx.label, isNotEmpty);
    }
  });
}
