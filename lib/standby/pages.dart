import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../services/weather.dart';
import '../settings/settings.dart';
import '../ui/theme.dart';
import '../widgets/clock_faces.dart';
import '../widgets/clocks.dart';
import '../widgets/common.dart';
import '../widgets/mini_player.dart';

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
      ClockFace.analog => framed(OrientationBuilder(builder: (context, o) {
          final date = TickBuilder(
            clock: AppScope.of(context).clock,
            builder: (context, now) => Text(
              formatDate(now),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          );
          final clock = Expanded(child: Center(child: AnalogClock(settings: settings)));
          return o == Orientation.landscape
              ? Row(children: [clock, const SizedBox(width: 32), Expanded(child: Center(child: date))])
              : Column(children: [clock, const SizedBox(height: 24), date]);
        })),
      ClockFace.bold => BoldClock(settings: settings),
      ClockFace.layered => LayeredClock(settings: settings),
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
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 64),
        child: TickBuilder(
          clock: scope.clock,
          builder: (context, now) => OrientationBuilder(
            builder: (context, o) {
              final today = _Today(now: now);
              final month = _MonthGrid(now: now);
              return o == Orientation.landscape
                  ? Scaled(
                      size: const Size(960, 440),
                      child: Row(
                        children: [
                          SizedBox(width: 340, child: today),
                          const SizedBox(width: 56),
                          Expanded(child: month),
                        ],
                      ),
                    )
                  : Scaled(
                      size: const Size(440, 780),
                      child: Column(
                        children: [
                          SizedBox(width: double.infinity, child: today),
                          const SizedBox(height: 32),
                          Expanded(child: month),
                        ],
                      ),
                    );
            },
          ),
        ),
      ),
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
    // Unbounded width inside, so long month names shrink instead of wrapping.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardLabel(DateFormat('EEEE').format(now), color: _calendarAccent(context)),
          Text(
            '${now.day}',
            style: RestTheme.of(context).clockFont.copyWith(fontSize: 190, height: 1.05, color: scheme.onSurface),
          ),
          Text(DateFormat('MMMM y').format(now), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Week ${isoWeek(now)}', style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.now});

  final DateTime now;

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
            decoration: isToday ? BoxDecoration(color: accent, shape: BoxShape.circle) : null,
            child: Text(
              '${d.day}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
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

/// The simple info view: plain text, few lit pixels.
class InfoPage extends StatelessWidget {
  const InfoPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final rest = RestTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dimText = TextStyle(fontSize: 26, color: scheme.onSurfaceVariant, height: 1.4);

    final lines = <Widget>[
      ListenableBuilder(
        listenable: scope.weather,
        builder: (context, _) {
          final r = scope.weather.report;
          if (r == null) return const SizedBox.shrink();
          final unit = scope.settings.value.tempUnit;
          String deg(double c) => '${unit.of(c).round()}°';
          return _InfoLine(
            icon: r.sky.icon(day: r.isDay),
            text: '${deg(r.temperature)}${unit.letter} ${r.sky.label} · H ${deg(r.high)} L ${deg(r.low)} · ${r.placeName}',
            style: dimText,
          );
        },
      ),
      if (_isAndroidApp)
        ListenableBuilder(
          listenable: scope.battery,
          builder: (context, _) {
            final b = scope.battery;
            if (b.level == null) return const SizedBox.shrink();
            return _InfoLine(
              icon: b.charging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
              text: '${b.level}%${b.charging ? ' · Charging' : ''}',
              style: dimText,
            );
          },
        ),
      if (scope.media.supported) const Padding(padding: EdgeInsets.only(top: 14), child: MiniPlayer()),
      if (kIsWeb)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextButton.icon(
            onPressed: openRepo,
            icon: const Icon(Icons.android_rounded),
            label: const Text('Get the Android app'),
            style: TextButton.styleFrom(
              foregroundColor: rest.glass ? Colors.white : scheme.primary,
              textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: TickBuilder(
              clock: scope.clock,
              builder: (context, now) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatTime(now, use24h: settings.use24h),
                    style: rest.clockFont.copyWith(fontSize: 150, height: 1, letterSpacing: -3),
                  ),
                  Text(formatDate(now),
                      style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                  const SizedBox(height: 16),
                  ...lines,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, required this.style});

  final IconData icon;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: (style.fontSize ?? 20) * 1.1, color: style.color),
      const SizedBox(width: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ]);
  }
}
