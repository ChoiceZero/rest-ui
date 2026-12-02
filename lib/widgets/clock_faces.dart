import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../services/weather.dart';
import '../settings/settings.dart';
import '../ui/effects.dart';
import '../ui/theme.dart';
import 'clocks.dart';
import 'common.dart';

extension ClockFaceX on ClockFace {
  String get label => switch (this) {
    ClockFace.digital => 'Digital',
    ClockFace.analog => 'Analog',
    ClockFace.bold => 'Bold',
    ClockFace.layered => 'Layered',
    ClockFace.codeRain => 'Code rain',
    ClockFace.gauge => 'Gauge',
  };

  IconData get icon => switch (this) {
    ClockFace.digital => Icons.schedule_rounded,
    ClockFace.analog => Icons.watch_later_outlined,
    ClockFace.bold => Icons.format_bold_rounded,
    ClockFace.layered => Icons.layers_rounded,
    ClockFace.codeRain => Icons.grain_rounded,
    ClockFace.gauge => Icons.percent_rounded,
  };
}

bool get _isAndroidApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Hours and minutes of [now] as two strings, in the user's 12/24 h format.
(String, String) _hhmm(DateTime now, Settings settings) {
  final parts = formatTime(now, use24h: settings.use24h).split(':');
  return (parts[0], parts[1]);
}

/// Heavy rounded digits in the accent colour, squeezed narrow, with the day,
/// the weather and the running timer's end time in a column beside them.
class BoldClock extends StatelessWidget {
  const BoldClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    final accent = glass ? const Color(0xFFB7C5F8) : scheme.primary;
    final digits = GoogleFonts.nunito(fontWeight: FontWeight.w800, color: accent, height: 1);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: TickBuilder(
          clock: scope.clock,
          builder: (context, now) {
            final (h, m) = _hhmm(now, settings);
            Widget time(String text) =>
                _Squeeze(factor: 0.72, child: Text(text, style: digits.copyWith(fontSize: 400, letterSpacing: 6)));
            final side = _BoldSide(now: now, accent: accent);
            return OrientationBuilder(
              builder: (context, o) => o == Orientation.landscape
                  ? Scaled(
                      size: const Size(1000, 440),
                      child: Row(
                        children: [
                          Expanded(child: FittedBox(child: time('$h:$m'))),
                          const SizedBox(width: 40),
                          SizedBox(width: 250, height: 360, child: side),
                        ],
                      ),
                    )
                  : Scaled(
                      size: const Size(440, 760),
                      child: Column(
                        children: [
                          Expanded(
                            child: FittedBox(child: Column(children: [time(h), time(m)])),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(height: 190, width: double.infinity, child: side),
                        ],
                      ),
                    ),
            );
          },
        ),
      ),
    );
  }
}

class _BoldSide extends StatelessWidget {
  const _BoldSide({required this.now, required this.accent});

  final DateTime now;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final label = GoogleFonts.nunito(fontSize: 46, fontWeight: FontWeight.w800, height: 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: DateFormat('EEE').format(now).toUpperCase(),
                style: label.copyWith(color: accent),
              ),
              TextSpan(
                text: ' ${now.day}',
                style: label.copyWith(color: scheme.onSurface),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        ListenableBuilder(
          listenable: scope.weather,
          builder: (context, _) {
            final r = scope.weather.report;
            if (r == null) return const SizedBox.shrink();
            final unit = scope.settings.value.tempUnit;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: scheme.onSurface.withValues(alpha: 0.18), width: 2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(r.sky.icon(day: r.isDay), size: 28, color: accent),
                  const SizedBox(width: 10),
                  Text(
                    '${unit.of(r.temperature).round()}°${unit.letter}',
                    style: TextStyle(fontSize: 26, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            );
          },
        ),
        const Spacer(),
        // Like an alarm clock's next alarm: when the running timer rings.
        ListenableBuilder(
          listenable: scope.countdown,
          builder: (context, _) {
            final timer = scope.countdown;
            if (!timer.running) return const SizedBox.shrink();
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.alarm_rounded, size: 36, color: accent),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      DateFormat(
                        AppScope.of(context).settings.value.use24h ? 'HH:mm' : 'h:mm a',
                      ).format(now.add(timer.remaining(now))),
                      style: TextStyle(fontSize: 40, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Lays its child out at full width, then squeezes it horizontally by
/// [factor], so a rounded font reads as a condensed one.
class _Squeeze extends SingleChildRenderObjectWidget {
  const _Squeeze({required this.factor, super.child});

  final double factor;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSqueeze(factor);

  @override
  void updateRenderObject(BuildContext context, _RenderSqueeze renderObject) => renderObject.factor = factor;
}

class _RenderSqueeze extends RenderProxyBox {
  _RenderSqueeze(this._factor);

  double _factor;
  set factor(double v) {
    if (v == _factor) return;
    _factor = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = constraints;
    child!.layout(
      BoxConstraints(
        minWidth: c.minWidth / _factor,
        maxWidth: c.maxWidth / _factor,
        minHeight: c.minHeight,
        maxHeight: c.maxHeight,
      ),
      parentUsesSize: true,
    );
    size = c.constrain(Size(child!.size.width * _factor, child!.size.height));
  }

  @override
  double computeMinIntrinsicWidth(double height) => super.computeMinIntrinsicWidth(height) * _factor;

  @override
  double computeMaxIntrinsicWidth(double height) => super.computeMaxIntrinsicWidth(height) * _factor;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final s = child!.getDryLayout(
      BoxConstraints(
        minWidth: constraints.minWidth / _factor,
        maxWidth: constraints.maxWidth / _factor,
        minHeight: constraints.minHeight,
        maxHeight: constraints.maxHeight,
      ),
    );
    return constraints.constrain(Size(s.width * _factor, s.height));
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_factor, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      super.paint,
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => false;
}

/// Huge heavy digits that overlap each other, each shaded top to bottom and
/// cut out from the one behind it by a dark edge.
class LayeredClock extends StatelessWidget {
  const LayeredClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    final (top, bottom) = glass
        ? (const Color(0xFFD0D0D0), const Color(0xFF7C7C7C))
        : (Color.lerp(scheme.primary, Colors.white, 0.25)!, Color.lerp(scheme.primary, Colors.black, 0.4)!);
    final style = GoogleFonts.nunito(fontSize: 400, fontWeight: FontWeight.w900, height: 1);

    Widget glyph(String c, {double overlap = 0.84, Color? shade}) => Align(
      widthFactor: overlap,
      child: Stack(
        children: [
          // A dark edge so each digit stands out from the one it covers.
          Text(
            c,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 18
                ..strokeJoin = StrokeJoin.round
                ..color = Colors.black.withValues(alpha: 0.55),
            ),
          ),
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (r) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [shade ?? top, bottom],
            ).createShader(r),
            child: Text(c, style: style.copyWith(color: Colors.white)),
          ),
        ],
      ),
    );

    Widget row(String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in text.split(''))
          c == ':' ? glyph(c, overlap: 0.45, shade: Color.lerp(top, bottom, 0.6)) : glyph(c),
      ],
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: TickBuilder(
          clock: scope.clock,
          builder: (context, now) {
            final (h, m) = _hhmm(now, settings);
            return OrientationBuilder(
              builder: (context, o) => Center(
                child: FittedBox(
                  child: o == Orientation.landscape
                      ? row('$h:$m')
                      : Column(mainAxisSize: MainAxisSize.min, children: [row(h), row(m)]),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Glyphs raining down, with the time outlined in a corner.
class CodeRainClock extends StatelessWidget {
  const CodeRainClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFFD9FFE3);
    final style = GoogleFonts.googleSansFlex(fontSize: 300, fontWeight: FontWeight.w500, height: 1);
    return Stack(
      fit: StackFit.expand,
      children: [
        // The Matrix rain background, unless it is already behind every page.
        if (settings.backgroundFx != BackgroundFx.matrix) const FxLayer(fx: BackgroundFx.matrix),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Align(
              alignment: Alignment.bottomRight,
              child: FractionallySizedBox(
                // Wide screens keep it in the corner; tall ones need the width.
                widthFactor: MediaQuery.orientationOf(context) == Orientation.landscape ? 0.62 : 0.95,
                heightFactor: 0.5,
                alignment: Alignment.bottomRight,
                child: FittedBox(
                  alignment: Alignment.bottomRight,
                  child: TickBuilder(
                    clock: AppScope.of(context).clock,
                    builder: (context, now) {
                      final text = formatTime(now, use24h: settings.use24h);
                      return Stack(
                        children: [
                          // Shade the rain under the digits so they stay legible.
                          Text(text, style: style.copyWith(color: Colors.black.withValues(alpha: 0.6))),
                          Text(
                            text,
                            style: style.copyWith(
                              foreground: Paint()
                                ..style = PaintingStyle.stroke
                                ..strokeWidth = 7
                                ..strokeJoin = StrokeJoin.round
                                ..color = green,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A big thin percentage over a bar, with the time small underneath: the
/// battery on Android, otherwise how much of the day has gone.
class GaugeClock extends StatelessWidget {
  const GaugeClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    final thin = glass
        ? GoogleFonts.interTight(fontWeight: FontWeight.w200, color: Colors.white, height: 1)
        : GoogleFonts.googleSansFlex(fontWeight: FontWeight.w300, color: scheme.onSurface, height: 1);
    final fill = glass ? Colors.white : scheme.primary;
    final rest = glass ? Colors.white.withValues(alpha: 0.25) : scheme.surfaceContainerHighest;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 28, 40, 40),
        child: ListenableBuilder(
          listenable: scope.battery,
          builder: (context, _) => TickBuilder(
            clock: scope.clock,
            builder: (context, now) {
              final battery = _isAndroidApp ? scope.battery.level : null;
              final midnight = DateTime(now.year, now.month, now.day);
              final percent = battery ?? (now.difference(midnight).inMinutes / Duration.minutesPerDay * 100).floor();
              final caption = battery == null
                  ? 'of the day gone'
                  : scope.battery.charging
                  ? 'Charging'
                  : 'On battery';
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.bottomLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('$percent', style: thin.copyWith(fontSize: 300, letterSpacing: 8)),
                          const SizedBox(width: 24),
                          Text('%', style: thin.copyWith(fontSize: 80, color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  _GaugeBar(value: percent / 100, fill: fill, rest: rest),
                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      formatTime(now, use24h: settings.use24h),
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  Center(
                    child: Text(caption, style: TextStyle(fontSize: 20, color: scheme.onSurfaceVariant)),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A thin bar split in two with a gap: done, then what's left.
class _GaugeBar extends StatelessWidget {
  const _GaugeBar({required this.value, required this.fill, required this.rest});

  final double value;
  final Color fill, rest;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    Widget part(int flex, Color color) => Expanded(
      flex: flex,
      child: Container(
        height: 8,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
      ),
    );
    final done = (v * 1000).round();
    return Row(
      children: [
        if (done > 0) part(done, fill),
        if (done > 0 && done < 1000) const SizedBox(width: 12),
        if (done < 1000) part(1000 - done, rest),
      ],
    );
  }
}
