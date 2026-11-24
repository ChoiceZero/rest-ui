import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../services/media.dart';
import '../services/weather.dart';
import '../settings/settings.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import 'clocks.dart';
import 'common.dart';

const _cardSize = Size(380, 320);

String _deg(double v) => '${v.round()}°';

// ---------------------------------------------------------------- Clocks

class DigitalClockCard extends StatelessWidget {
  const DigitalClockCard({super.key, required this.settings});
  final Settings settings;

  @override
  Widget build(BuildContext context) => RestPanel(
        padding: const EdgeInsets.all(28),
        child: Center(child: DigitalClock(settings: settings)),
      );
}

class AnalogClockCard extends StatelessWidget {
  const AnalogClockCard({super.key, required this.settings});
  final Settings settings;

  @override
  Widget build(BuildContext context) => RestPanel(
        padding: const EdgeInsets.all(18),
        child: Center(child: AnalogClock(settings: settings)),
      );
}

// ---------------------------------------------------------------- Weather

class WeatherCard extends StatelessWidget {
  const WeatherCard({super.key, this.onSetLocation});

  final VoidCallback? onSetLocation;

  @override
  Widget build(BuildContext context) {
    final weather = AppScope.of(context).weather;
    return RestPanel(
      child: ListenableBuilder(
        listenable: weather,
        builder: (context, _) => Scaled(size: _cardSize, child: _content(context, weather)),
      ),
    );
  }

  Widget _content(BuildContext context, WeatherService weather) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final report = weather.report;
    if (report == null) {
      return _WeatherPlaceholder(status: weather.status, onSetLocation: onSetLocation);
    }
    final iconColor = glass ? Colors.white : scheme.primary;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CardLabel(report.placeName, icon: Icons.near_me_rounded),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Text(
          _deg(report.temperature),
          style: RestTheme.of(context).clockFont.copyWith(fontSize: 96, height: 1, color: scheme.onSurface),
        ),
        const Spacer(),
        Icon(report.sky.icon(day: report.isDay), size: 72, color: iconColor),
      ]),
      const SizedBox(height: 6),
      Text(report.sky.label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
      Text(
        'H ${_deg(report.high)}  L ${_deg(report.low)}  ·  Feels ${_deg(report.apparent)}',
        style: TextStyle(fontSize: 17, color: scheme.onSurfaceVariant),
      ),
      const Spacer(),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final h in report.hours.take(5))
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(DateFormat('HH').format(h.time),
                style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Icon(h.sky.icon(day: h.isDay), size: 24, color: iconColor),
            const SizedBox(height: 4),
            Text(_deg(h.temperature), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ]),
      ]),
    ]);
  }
}

class _WeatherPlaceholder extends StatelessWidget {
  const _WeatherPlaceholder({required this.status, this.onSetLocation});

  final WeatherStatus status;
  final VoidCallback? onSetLocation;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (status) {
      WeatherStatus.needsLocation => (Icons.location_off_rounded, 'Choose a location to see the weather'),
      WeatherStatus.error => (Icons.cloud_off_rounded, 'Weather unavailable'),
      _ => (Icons.cloud_queue_rounded, 'Loading weather…'),
    };
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
      const SizedBox(height: 16),
      Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20)),
      if (status == WeatherStatus.needsLocation && onSetLocation != null) ...[
        const SizedBox(height: 20),
        RestButton(label: 'Set location', icon: Icons.place_rounded, onPressed: onSetLocation),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- Battery

class BatteryCard extends StatelessWidget {
  const BatteryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final battery = AppScope.of(context).battery;
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return RestPanel(
      child: ListenableBuilder(
        listenable: battery,
        builder: (context, _) {
          final level = battery.level;
          final low = (level ?? 100) <= 20 && !battery.charging;
          final color = low
              ? scheme.error
              : battery.charging
                  ? (glass ? const Color(0xFF30D158) : scheme.tertiary)
                  : (glass ? Colors.white : scheme.primary);
          return Scaled(
            size: _cardSize,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardLabel('Battery', icon: Icons.battery_std_rounded),
              Expanded(
                child: Center(
                  child: SizedBox.square(
                    dimension: 210,
                    child: CustomPaint(
                      painter: _RingPainter(
                        value: (level ?? 0) / 100,
                        color: color,
                        track: glass ? Colors.white.withValues(alpha: 0.14) : scheme.surfaceContainerHighest,
                      ),
                      child: Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          if (battery.charging) Icon(Icons.bolt_rounded, size: 36, color: color),
                          Text(
                            level == null ? '–' : '$level%',
                            style: RestTheme.of(context).clockFont.copyWith(
                                  fontSize: 64,
                                  height: 1,
                                  color: scheme.onSurface,
                                ),
                          ),
                          Text(
                            battery.charging ? 'Charging' : 'On battery',
                            style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.color, required this.track});

  final double value;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 18.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, base..color = track);
    if (value > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value.clamp(0, 1), false, base..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color || old.track != track;
}

// ---------------------------------------------------------------- Music

class MusicCard extends StatelessWidget {
  const MusicCard({super.key});

  @override
  Widget build(BuildContext context) {
    final media = AppScope.of(context).media;
    return RestPanel(
      child: ListenableBuilder(
        listenable: media,
        builder: (context, _) => Scaled(size: _cardSize, child: _content(context, media)),
      ),
    );
  }

  Widget _content(BuildContext context, MediaService media) {
    final scheme = Theme.of(context).colorScheme;
    if (!media.hasAccess) {
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.music_note_rounded, size: 64, color: scheme.onSurfaceVariant),
        const SizedBox(height: 16),
        const Text(
          'Allow notification access to show\nand control what’s playing',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 19),
        ),
        const SizedBox(height: 20),
        RestButton(label: 'Grant access', icon: Icons.key_rounded, onPressed: media.openAccessSettings),
      ]);
    }
    final np = media.nowPlaying;
    if (np == null) {
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.music_off_rounded, size: 64, color: scheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text('Nothing playing', style: TextStyle(fontSize: 22, color: scheme.onSurfaceVariant)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _AlbumArt(art: np.art, size: 120),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardLabel(np.appName, icon: Icons.graphic_eq_rounded),
            const SizedBox(height: 6),
            Text(np.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.15)),
            const SizedBox(height: 4),
            Text(np.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, color: scheme.onSurfaceVariant)),
          ]),
        ),
      ]),
      const Spacer(),
      _Progress(nowPlaying: np),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        RestIconButton(icon: Icons.skip_previous_rounded, onPressed: media.previous, size: 56, tooltip: 'Previous'),
        const SizedBox(width: 22),
        RestIconButton(
          icon: np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          onPressed: media.toggle,
          size: 72,
          emphasized: true,
          tooltip: np.playing ? 'Pause' : 'Play',
        ),
        const SizedBox(width: 22),
        RestIconButton(icon: Icons.skip_next_rounded, onPressed: media.next, size: 56, tooltip: 'Next'),
      ]),
    ]);
  }
}

class _AlbumArt extends StatelessWidget {
  const _AlbumArt({required this.art, required this.size});

  final Uint8List? art;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox.square(
        dimension: size,
        child: art == null
            ? ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: Icon(Icons.album_rounded, size: size * 0.5, color: scheme.onSurfaceVariant),
              )
            : Image.memory(art!, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.nowPlaying});

  final NowPlaying nowPlaying;

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final total = Duration(milliseconds: nowPlaying.durationMs);
    if (total == Duration.zero) return const SizedBox(height: 26);
    return TickBuilder(
      clock: scope.clock,
      precision: TickPrecision.second,
      builder: (context, now) {
        final pos = nowPlaying.positionAt(now);
        final fraction = pos.inMilliseconds / total.inMilliseconds;
        final labelStyle = TextStyle(fontSize: 13, color: scheme.onSurfaceVariant);
        return Column(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: fraction.clamp(0, 1),
              minHeight: 6,
              color: glass ? Colors.white : scheme.primary,
              backgroundColor: glass ? Colors.white24 : scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(_fmt(pos), style: labelStyle),
            Text('-${_fmt(total - pos)}', style: labelStyle),
          ]),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------- Calendar

class CalendarCard extends StatelessWidget {
  const CalendarCard({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final accent = glass ? const Color(0xFFFF453A) : scheme.primary;
    return RestPanel(
      child: TickBuilder(
        clock: scope.clock,
        builder: (context, now) {
          final first = DateTime(now.year, now.month, 1);
          final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
          final lead = (first.weekday - DateTime.monday) % 7;
          final cells = <int?>[
            ...List.filled(lead, null),
            for (var d = 1; d <= daysInMonth; d++) d,
          ];
          return Scaled(
            size: _cardSize,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 120,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardLabel(DateFormat('EEEE').format(now), color: accent),
                  Text(
                    '${now.day}',
                    style: RestTheme.of(context).clockFont.copyWith(
                          fontSize: 100,
                          height: 1.05,
                          color: scheme.onSurface,
                        ),
                  ),
                  Text(DateFormat('MMMM').format(now),
                      style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(children: [
                  Row(children: [
                    for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                      Expanded(
                        child: Center(
                          child: Text(d,
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  for (var row = 0; row * 7 < cells.length; row++)
                    Row(children: [
                      for (var col = 0; col < 7; col++)
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: Builder(builder: (context) {
                              final i = row * 7 + col;
                              final day = i < cells.length ? cells[i] : null;
                              if (day == null) return const SizedBox();
                              final today = day == now.day;
                              return Center(
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  alignment: Alignment.center,
                                  decoration: today
                                      ? BoxDecoration(color: accent, shape: BoxShape.circle)
                                      : null,
                                  child: Text(
                                    '$day',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: today ? FontWeight.w800 : FontWeight.w500,
                                      color: today
                                          ? (glass ? Colors.white : scheme.onPrimary)
                                          : scheme.onSurface,
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                    ]),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- Get the app (web)

class GetAppCard extends StatelessWidget {
  const GetAppCard({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RestPanel(
      child: Scaled(
        size: _cardSize,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardLabel('Rest UI app', icon: Icons.android_rounded),
          const Spacer(),
          const Text('Get the full app',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, height: 1.1)),
          const SizedBox(height: 10),
          Text(
            'Now playing controls, battery and the full StandBy experience on Android.',
            style: TextStyle(fontSize: 18, color: scheme.onSurfaceVariant, height: 1.3),
          ),
          const Spacer(),
          RestButton(label: 'Open repository', icon: Icons.open_in_new_rounded, onPressed: openRepo),
        ]),
      ),
    );
  }
}

Future<void> openRepo() => launchUrl(Uri.parse(repoUrl), mode: LaunchMode.externalApplication);
