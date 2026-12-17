import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../services/weather.dart';
import '../settings/controls.dart';
import '../settings/settings.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import '../widgets/common.dart';

extension on TempUnit {
  String deg(double celsius) => '${of(celsius).round()}°';
}

/// The weather on its own page: now in big type next to the coming hours.
class WeatherPage extends StatelessWidget {
  const WeatherPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final weather = AppScope.of(context).weather;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 64),
        child: ListenableBuilder(
          listenable: weather,
          builder: (context, _) {
            final report = weather.report;
            if (report == null) return Center(child: _Placeholder(status: weather.status));
            return OrientationBuilder(
              builder: (context, o) {
                final unit = settings.tempUnit;
                final now = _Now(report: report, unit: unit);
                final hours = _Hours(hours: report.hours, unit: unit, use24h: settings.use24h);
                return o == Orientation.landscape
                    ? Scaled(
                        size: const Size(960, 440),
                        child: Row(
                          children: [
                            SizedBox(width: 440, child: now),
                            const SizedBox(width: 20),
                            Expanded(child: hours),
                          ],
                        ),
                      )
                    : Scaled(
                        size: const Size(440, 780),
                        child: Column(
                          children: [
                            SizedBox(width: double.infinity, height: 420, child: now),
                            const SizedBox(height: 20),
                            Expanded(child: hours),
                          ],
                        ),
                      );
              },
            );
          },
        ),
      ),
    );
  }
}

Color _accent(BuildContext context) =>
    RestTheme.of(context).glass ? Colors.white : Theme.of(context).colorScheme.primary;

class _Now extends StatelessWidget {
  const _Now({required this.report, required this.unit});

  final WeatherReport report;
  final TempUnit unit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return RestPanel(
      radius: 40,
      padding: const EdgeInsets.all(32),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ShapeBadge(
                  shape: const WavyShape.clover(),
                  size: 96,
                  color: glass ? Colors.white.withValues(alpha: 0.16) : scheme.tertiaryContainer,
                  child: Icon(
                    report.sky.icon(day: report.isDay),
                    size: 48,
                    color: glass ? Colors.white : scheme.onTertiaryContainer,
                  ),
                ),
                const SizedBox(width: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: CardLabel(report.placeName, icon: Icons.near_me_rounded, color: _accent(context)),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  unit.deg(report.temperature),
                  style: RestTheme.of(context).clockFont.copyWith(fontSize: 170, height: 1.1, color: scheme.onSurface),
                ),
                // °C or °F, so a reading is never mistaken for the other unit.
                Text(
                  unit.letter,
                  style: RestTheme.of(context).clockFont.copyWith(fontSize: 64, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            Text(report.sky.label, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              'H ${unit.deg(report.high)}  L ${unit.deg(report.low)}  ·  Feels ${unit.deg(report.apparent)}',
              style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row per coming hour: time, sky and temperature.
class _Hours extends StatelessWidget {
  const _Hours({required this.hours, required this.unit, required this.use24h});

  final List<HourForecast> hours;
  final TempUnit unit;
  final bool use24h;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final time = DateFormat(use24h ? 'HH:mm' : 'h a');
    // Tall pills, one per hour; the next hour is highlighted.
    return Row(
      children: [
        for (final (i, h) in hours.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: const StadiumBorder(),
                color: glass
                    ? Colors.white.withValues(alpha: i == 0 ? 0.22 : 0.08)
                    : i == 0
                    ? scheme.primaryContainer
                    : scheme.surfaceContainer,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      time.format(h.time),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: i == 0 && !glass ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Icon(
                      h.sky.icon(day: h.isDay),
                      size: 40,
                      color: i == 0 && !glass ? scheme.onPrimaryContainer : _accent(context),
                    ),
                    Text(
                      unit.deg(h.temperature),
                      style: displayFont(
                        weight: 700,
                        size: 34,
                        color: i == 0 && !glass ? scheme.onPrimaryContainer : scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.status});

  final WeatherStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (status) {
      WeatherStatus.needsLocation => (Icons.location_off_rounded, 'Choose a location to see the weather'),
      WeatherStatus.error => (Icons.cloud_off_rounded, 'Weather unavailable'),
      _ => (Icons.cloud_queue_rounded, 'Loading weather…'),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22)),
        if (status == WeatherStatus.needsLocation) ...[
          const SizedBox(height: 20),
          RestButton(
            label: 'Set location',
            icon: Icons.place_rounded,
            onPressed: () => showLocationPicker(context, AppScope.of(context).settings),
          ),
        ],
        if (status == WeatherStatus.error) ...[
          const SizedBox(height: 20),
          RestButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: AppScope.of(context).weather.refresh),
        ],
      ],
    );
  }
}
