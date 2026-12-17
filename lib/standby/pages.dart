import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../services/calendar.dart';
import '../services/weather.dart';
import '../settings/settings.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import '../widgets/clock_faces.dart';
import '../widgets/clocks.dart';
import '../widgets/common.dart';
import '../widgets/mini_player.dart';
import '../widgets/more_faces.dart';

bool get _isAndroidApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// One huge clock filling the screen, in the given [face].
class ClockPage extends StatelessWidget {
  const ClockPage({super.key, required this.settings, required this.face});

  final Settings settings;
  final ClockFace face;

  @override
  Widget build(BuildContext context) {
    Widget framed(Widget child) => SafeArea(child: Padding(padding: const EdgeInsets.all(28), child: child));
    return switch (face) {
      ClockFace.digital => framed(Center(child: DigitalClock(settings: settings))),
      ClockFace.bold => BoldClock(settings: settings),
      ClockFace.layered => LayeredClock(settings: settings),
      ClockFace.flip => FlipClock(settings: settings),
      ClockFace.blocks => BlocksClock(settings: settings),
      ClockFace.dots => DotsClock(settings: settings),
      ClockFace.words => WordsClock(settings: settings),
      ClockFace.colorBlock => ColorBlockClock(settings: settings),
      ClockFace.codeRain => CodeRainClock(settings: settings),
      ClockFace.gauge => GaugeClock(settings: settings),
    };
  }
}

/// ISO 8601 week number of [d].
int isoWeek(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  final thursday = day.add(Duration(days: DateTime.thursday - day.weekday));
  return (thursday.difference(DateTime.utc(thursday.year)).inDays ~/ 7) + 1;
}

/// Today in big type next to the month, weeks starting on Monday.
class CalendarPage extends StatelessWidget {
  const CalendarPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    // With calendar links set, an agenda of the week joins the month.
    final agenda = scope.settings.value.calendarFeeds.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 64),
        child: ListenableBuilder(
          listenable: scope.calendar,
          builder: (context, _) => TickBuilder(
            clock: scope.clock,
            builder: (context, now) => OrientationBuilder(
              builder: (context, o) {
                final first = DateTime(now.year, now.month);
                final busy = {
                  for (final e in scope.calendar.data.between(first, DateTime(now.year, now.month + 1)))
                    for (var d = DateTime(e.start.year, e.start.month, e.start.day);
                        d.isBefore(e.end) || d == e.start;
                        d = DateTime(d.year, d.month, d.day + 1))
                      if (d.month == now.month) d.day,
                };
                final today = _Today(now: now);
                final month = _MonthGrid(now: now, busy: busy);
                final list = agenda ? _Agenda(now: now) : null;
                return o == Orientation.landscape
                    ? Scaled(
                        size: Size(list == null ? 960 : 1240, 440),
                        child: Row(
                          children: [
                            SizedBox(width: 340, child: today),
                            const SizedBox(width: 20),
                            Expanded(child: RestPanel(radius: 40, padding: const EdgeInsets.all(20), child: month)),
                            if (list != null) ...[const SizedBox(width: 20), SizedBox(width: 340, child: list)],
                          ],
                        ),
                      )
                    : Scaled(
                        size: Size(440, list == null ? 780 : 1080),
                        child: Column(
                          children: [
                            SizedBox(width: double.infinity, child: today),
                            const SizedBox(height: 20),
                            Expanded(
                              flex: 3,
                              child: RestPanel(radius: 40, padding: const EdgeInsets.all(16), child: month),
                            ),
                            if (list != null) ...[const SizedBox(height: 20), Expanded(flex: 2, child: list)],
                          ],
                        ),
                      );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The week ahead from the calendar links: what's next, soonest first.
class _Agenda extends StatelessWidget {
  const _Agenda({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final calendar = AppScope.of(context).calendar;
    final scheme = Theme.of(context).colorScheme;
    final accent = _calendarAccent(context);
    final events = calendar.upcoming(now).take(5).toList();
    final failed = calendar.errors.isNotEmpty && calendar.data.eventCount == 0;
    String when(CalendarEvent e) {
      final day = DateTime(e.start.year, e.start.month, e.start.day);
      final diff = day.difference(DateTime(now.year, now.month, now.day)).inDays;
      final label = diff <= 0 ? 'Today' : diff == 1 ? 'Tomorrow' : DateFormat('EEEE').format(e.start);
      if (e.allDay) return '$label · All day';
      final f = DateFormat(AppScope.of(context).settings.value.use24h ? 'HH:mm' : 'h:mm a');
      return e.end == e.start ? '$label · ${f.format(e.start)}' : '$label · ${f.format(e.start)} – ${f.format(e.end)}';
    }

    return RestPanel(
      radius: 40,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardLabel('Up next', icon: Icons.event_rounded, color: accent),
        const SizedBox(height: 12),
        if (events.isEmpty)
          Expanded(
            child: Center(
              child: Text(
                failed
                    ? 'Can’t reach your calendar'
                    : calendar.syncing && calendar.syncedAt == null
                    ? 'Syncing…'
                    : 'Nothing planned this week',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          Expanded(
            // Shows as many as fit; the rest are cut off at the bottom.
            child: ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                for (final e in events)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 6,
                        height: 46,
                        margin: const EdgeInsets.only(right: 14, top: 2),
                        decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(3)),
                      ),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                          Text(when(e),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
                        ]),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
      ]),
    );
  }
}

Color _calendarAccent(BuildContext context) =>
    RestTheme.of(context).glass ? const Color(0xFFFF453A) : Theme.of(context).colorScheme.primary;

class _Today extends StatelessWidget {
  const _Today({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    // Unbounded width inside, so long month names shrink instead of wrapping.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardLabel(DateFormat('EEEE').format(now), color: _calendarAccent(context)),
          const SizedBox(height: 12),
          ShapeBadge(
            shape: const WavyShape.cookie(),
            size: 240,
            color: glass ? Colors.white.withValues(alpha: 0.9) : scheme.primaryContainer,
            child: Text(
              '${now.day}',
              style: displayFont(
                weight: 800,
                size: 130,
                color: glass ? Colors.black : scheme.onPrimaryContainer,
              ).copyWith(height: 1),
            ),
          ),
          const SizedBox(height: 16),
          Text(DateFormat('MMMM y').format(now), style: displayFont(weight: 700, size: 36, color: scheme.onSurface)),
          const SizedBox(height: 4),
          Text('Week ${isoWeek(now)}', style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.now, this.busy = const {}});

  final DateTime now;

  /// Days of this month with an event, marked with a dot.
  final Set<int> busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final accent = _calendarAccent(context);
    final first = DateTime(now.year, now.month);
    final lead = first.weekday - DateTime.monday;
    // Six weeks always fit a month; days outside it are drawn faintly.
    final days = [for (var i = 0; i < 42; i++) DateTime(now.year, now.month, 1 - lead + i)];
    final weeks = [
      for (var w = 0; w < 6; w++)
        if (w == 0 || days[w * 7].month == now.month) days.sublist(w * 7, w * 7 + 7),
    ];
    final headers = [for (var i = 0; i < 7; i++) DateFormat('EEEEE').format(DateTime(2024, 1, 1 + i))];

    Widget cell(DateTime d) {
      final inMonth = d.month == now.month;
      final isToday = inMonth && d.day == now.day;
      final weekend = d.weekday >= DateTime.saturday;
      final color = isToday
          ? (glass ? Colors.white : scheme.onPrimary)
          : !inMonth
          ? scheme.onSurfaceVariant.withValues(alpha: 0.35)
          : weekend
          ? scheme.onSurfaceVariant
          : scheme.onSurface;
      return Expanded(
        child: Center(
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: isToday ? ShapeDecoration(color: accent, shape: const WavyShape.sunny()) : null,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                '${d.day}',
                style: TextStyle(
                  fontSize: 24,
                  height: 1.1,
                  fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (inMonth && busy.contains(d.day))
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: isToday ? color : accent),
                ),
            ]),
          ),
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            for (final (i, h) in headers.indexed)
              Expanded(
                child: Center(
                  child: Text(
                    h,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: i >= 5 ? scheme.onSurfaceVariant.withValues(alpha: 0.6) : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (final week in weeks)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [for (final d in week) cell(d)]),
          ),
      ],
    );
  }
}

/// StandBy-style duo: a big clock card next to weather and music (or
/// today's date) cards. Stacked in portrait.
class InfoPage extends StatelessWidget {
  const InfoPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    const gap = 16.0;
    final clock = _ClockCard(settings: settings);
    final side = ListenableBuilder(
      listenable: scope.media,
      builder: (context, _) {
        final media = scope.media;
        if (media.nowPlaying != null) return const _MusicCard();
        // The mini player's prompts: grant access, or open files to play.
        if (media.playsFiles || (media.needsAccessGrant && !media.hasAccess)) {
          return const _DuoCard(alignment: Alignment.center, child: MiniPlayer());
        }
        return const _DateCard();
      },
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 76),
        child: OrientationBuilder(
          builder: (context, o) => o == Orientation.landscape
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 11, child: clock),
                  const SizedBox(width: gap),
                  Expanded(
                    flex: 8,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Expanded(child: _WeatherCard()),
                      const SizedBox(height: gap),
                      Expanded(child: side),
                    ]),
                  ),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 5, child: clock),
                  const SizedBox(height: gap),
                  const Expanded(flex: 3, child: _WeatherCard()),
                  const SizedBox(height: gap),
                  Expanded(flex: 3, child: side),
                ]),
        ),
      ),
    );
  }
}

/// A card of the duo layout; its content scales down to fit.
class _DuoCard extends StatelessWidget {
  const _DuoCard({required this.child, this.alignment = Alignment.centerLeft});

  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => RestPanel(
        radius: 40,
        padding: const EdgeInsets.all(28),
        child: SizedBox.expand(
          child: FittedBox(alignment: alignment, child: child),
        ),
      );
}

class _ClockCard extends StatelessWidget {
  const _ClockCard({required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return _DuoCard(
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        DigitalClock(settings: settings),
        if (_isAndroidApp)
          ListenableBuilder(
            listenable: scope.battery,
            builder: (context, _) {
              final b = scope.battery;
              if (b.level == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(b.charging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
                      size: 30, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Text('${b.level}%${b.charging ? ' · Charging' : ''}',
                      style: TextStyle(fontSize: 26, color: scheme.onSurfaceVariant)),
                ]),
              );
            },
          ),
        if (kIsWeb)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: TextButton.icon(
              onPressed: openRepo,
              icon: const Icon(Icons.android_rounded),
              label: const Text('Get the Android app'),
              style: TextButton.styleFrom(textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
            ),
          ),
      ]),
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return ListenableBuilder(
      listenable: scope.weather,
      builder: (context, _) {
        final r = scope.weather.report;
        if (r == null) {
          return _DuoCard(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_off_rounded, size: 40, color: scheme.onSurfaceVariant),
              const SizedBox(width: 14),
              Text('No weather yet', style: TextStyle(fontSize: 26, color: scheme.onSurfaceVariant)),
            ]),
          );
        }
        final unit = scope.settings.value.tempUnit;
        String deg(double c) => '${unit.of(c).round()}°';
        return _DuoCard(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ShapeBadge(
              shape: const WavyShape.clover(),
              size: 132,
              color: glass ? Colors.white.withValues(alpha: 0.16) : scheme.tertiaryContainer,
              child: Icon(r.sky.icon(day: r.isDay), size: 64, color: glass ? Colors.white : scheme.onTertiaryContainer),
            ),
            const SizedBox(width: 28),
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              CardLabel(r.placeName, icon: Icons.near_me_rounded, color: glass ? Colors.white70 : scheme.primary),
              Text(deg(r.temperature),
                  style: RestTheme.of(context).clockFont.copyWith(fontSize: 96, height: 1.05, color: scheme.onSurface)),
              Text('${r.sky.label} · H ${deg(r.high)} L ${deg(r.low)}',
                  style: TextStyle(fontSize: 22, color: scheme.onSurfaceVariant)),
            ]),
          ]),
        );
      },
    );
  }
}

/// Today's date, when there's no music to show.
/// Today's next timed event from the calendar links, as "10:00 Standup".
String? _nextEvent(BuildContext context, DateTime now) {
  final next = AppScope.of(context)
      .calendar
      .upcoming(now, days: 1)
      .where((e) => !e.allDay && e.start.day == now.day && !e.start.isBefore(now))
      .firstOrNull;
  if (next == null) return null;
  final f = DateFormat(AppScope.of(context).settings.value.use24h ? 'HH:mm' : 'h:mm a');
  return '${f.format(next.start)} ${next.title}';
}

class _DateCard extends StatelessWidget {
  const _DateCard();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return TickBuilder(
      clock: scope.clock,
      builder: (context, now) => _DuoCard(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ShapeBadge(
            shape: const WavyShape.cookie(),
            size: 132,
            color: glass ? Colors.white.withValues(alpha: 0.9) : scheme.primary,
            child: Text('${now.day}',
                style: displayFont(weight: 800, size: 60, color: glass ? Colors.black : scheme.onPrimary)),
          ),
          const SizedBox(width: 28),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardLabel(DateFormat('EEEE').format(now), color: _calendarAccent(context)),
            Text(DateFormat('MMMM').format(now), style: displayFont(weight: 700, size: 56, color: scheme.onSurface)),
            Text(_nextEvent(context, now) ?? 'Week ${isoWeek(now)}',
                style: TextStyle(fontSize: 22, color: scheme.onSurfaceVariant)),
          ]),
        ]),
      ),
    );
  }
}

/// What's playing, with art, progress and controls.
class _MusicCard extends StatelessWidget {
  const _MusicCard();

  @override
  Widget build(BuildContext context) {
    final media = AppScope.of(context).media;
    final np = media.nowPlaying!;
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [np.artist, np.album].where((s) => s.isNotEmpty).join(' — ');
    return _DuoCard(
      child: SizedBox(
        width: 560,
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: SizedBox.square(
              dimension: 132,
              child: np.art == null
                  ? ColoredBox(
                      color: scheme.secondaryContainer,
                      child: Icon(Icons.music_note_rounded, size: 56, color: scheme.onSecondaryContainer),
                    )
                  : Image.memory(np.art!, fit: BoxFit.cover, gaplessPlayback: true),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(np.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: displayFont(weight: 700, size: 30, color: scheme.onSurface)),
              Text(subtitle.isEmpty ? np.appName : subtitle,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 19, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 10),
              Row(children: [
                RestIconButton(icon: Icons.skip_previous_rounded, size: 52, onPressed: media.previous, tooltip: 'Previous'),
                const SizedBox(width: 10),
                RestIconButton(
                  icon: np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 64,
                  emphasized: true,
                  onPressed: media.toggle,
                  tooltip: np.playing ? 'Pause' : 'Play',
                ),
                const SizedBox(width: 10),
                RestIconButton(icon: Icons.skip_next_rounded, size: 52, onPressed: media.next, tooltip: 'Next'),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
