import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../settings/settings.dart';
import '../ui/theme.dart';
import 'common.dart';

String formatTime(DateTime t, {required bool use24h}) =>
    DateFormat(use24h ? 'HH:mm' : 'h:mm').format(t);

String formatDate(DateTime t) => DateFormat('EEEE, d MMMM').format(t);

/// Large digital time with the date underneath.
class DigitalClock extends StatelessWidget {
  const DigitalClock({super.key, required this.settings, this.showDate = true});

  final Settings settings;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final rest = RestTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return TickBuilder(
      clock: scope.clock,
      precision: settings.showSeconds ? TickPrecision.second : TickPrecision.minute,
      builder: (context, now) {
        final secondary = rest.glass ? Colors.white60 : scheme.onSurfaceVariant;
        return FittedBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                RollingText(
                  formatTime(now, use24h: settings.use24h),
                  animate: settings.motion,
                  style: rest.clockFont.copyWith(
                    fontSize: 200,
                    height: 1,
                    letterSpacing: rest.glass ? -6 : -4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (settings.showSeconds)
                  RollingText(
                    DateFormat(':ss').format(now),
                    animate: settings.motion,
                    style: rest.clockFont.copyWith(
                      fontSize: 72,
                      color: secondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (!settings.use24h)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      DateFormat('a').format(now),
                      style: rest.clockFont.copyWith(fontSize: 48, color: secondary),
                    ),
                  ),
              ],
            ),
            if (showDate)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  formatDate(now),
                  style: TextStyle(fontSize: 34, color: secondary, fontWeight: FontWeight.w500),
                ),
              ),
          ]),
        );
      },
    );
  }
}

/// Classic analog face with optional sweeping seconds hand.
class AnalogClock extends StatelessWidget {
  const AnalogClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final rest = RestTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      aspectRatio: 1,
      child: TickBuilder(
        clock: scope.clock,
        precision: settings.showSeconds ? TickPrecision.second : TickPrecision.minute,
        builder: (context, now) => RepaintBoundary(
          child: CustomPaint(
            painter: _AnalogPainter(
              time: now,
              showSeconds: settings.showSeconds,
              hands: rest.glass ? Colors.white : scheme.onSurface,
              accent: rest.glass ? const Color(0xFFFF9F0A) : scheme.primary,
              ticks: rest.glass ? Colors.white : scheme.onSurfaceVariant,
              face: rest.glass ? null : scheme.surfaceContainerHighest,
              numeralStyle: rest.clockFont.copyWith(
                color: rest.glass ? Colors.white : scheme.onSurface,
                fontWeight: rest.glass ? FontWeight.w300 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnalogPainter extends CustomPainter {
  _AnalogPainter({
    required this.time,
    required this.showSeconds,
    required this.hands,
    required this.accent,
    required this.ticks,
    required this.face,
    required this.numeralStyle,
  });

  final DateTime time;
  final bool showSeconds;
  final Color hands, accent, ticks;
  final Color? face;
  final TextStyle numeralStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;

    if (face != null) canvas.drawCircle(c, r, Paint()..color = face!);

    // Minute ticks.
    for (var i = 0; i < 60; i++) {
      if (i % 5 == 0) continue;
      final a = i / 60 * 2 * math.pi;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(
        c + dir * r * 0.90,
        c + dir * r * 0.94,
        Paint()
          ..color = ticks.withValues(alpha: 0.45)
          ..strokeWidth = r * 0.012
          ..strokeCap = StrokeCap.round,
      );
    }

    // Hour numerals.
    for (var h = 1; h <= 12; h++) {
      final a = h / 12 * 2 * math.pi;
      final tp = TextPainter(
        text: TextSpan(text: '$h', style: numeralStyle.copyWith(fontSize: r * 0.19)),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = c + Offset(math.sin(a), -math.cos(a)) * r * 0.76;
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    void hand(double turns, double length, double width, Color color, {double tail = 0}) {
      final a = turns * 2 * math.pi;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(
        c - dir * r * tail,
        c + dir * r * length,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    final s = time.second;
    final m = time.minute + s / 60;
    final h = (time.hour % 12) + m / 60;
    hand(h / 12, 0.48, r * 0.07, hands);
    hand(m / 60, 0.70, r * 0.05, hands);
    canvas.drawCircle(c, r * 0.055, Paint()..color = hands);
    if (showSeconds) {
      hand(s / 60, 0.84, r * 0.018, accent, tail: 0.14);
      canvas.drawCircle(c, r * 0.03, Paint()..color = accent);
    }
  }

  @override
  bool shouldRepaint(_AnalogPainter old) =>
      old.time != time ||
      old.showSeconds != showSeconds ||
      old.hands != hands ||
      old.accent != accent ||
      old.face != face;
}
