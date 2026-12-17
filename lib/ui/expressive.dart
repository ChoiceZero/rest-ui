import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'effects.dart';

/// Google Sans Flex with its rounded, width and weight axes, for big
/// display type: clocks, the day of the month, temperatures, headlines.
///
/// The bundled file is cut down to Latin and pinned to the display optical
/// size; body text keeps the full Google Sans Flex from google_fonts.
TextStyle displayFont({double weight = 700, double width = 100, double round = 100, Color? color, double? size}) =>
    TextStyle(
      fontFamily: 'GoogleSansFlexDisplay',
      fontSize: size,
      color: color,
      fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
      fontVariations: [
        FontVariation('wght', weight),
        FontVariation('wdth', width),
        FontVariation('ROND', round),
      ],
    );

/// A circle whose edge rises and falls in [lobes] soft waves: Material 3
/// Expressive's cookie, clover, sunny and scallop shapes.
class WavyShape extends ShapeBorder {
  const WavyShape({this.lobes = 9, this.depth = 0.1, this.rotation = 0});

  /// Scalloped badge (today in the calendar).
  const WavyShape.cookie() : this(lobes: 9, depth: 0.09);

  /// Four big petals (weather icon).
  const WavyShape.clover() : this(lobes: 4, depth: 0.36, rotation: math.pi / 4);

  /// Many shallow waves (buttons, avatars).
  const WavyShape.sunny() : this(lobes: 12, depth: 0.05);

  final int lobes;

  /// How far the valleys dip in, as a fraction of the radius.
  final double depth;

  /// Turns the shape, in radians.
  final double rotation;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final c = rect.center;
    final big = rect.shortestSide / 2;
    final path = Path();
    const steps = 240;
    for (var i = 0; i <= steps; i++) {
      final a = i / steps * math.pi * 2;
      final r = big * (1 - depth * (0.5 - 0.5 * math.cos(lobes * (a - rotation))));
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is WavyShape && a.lobes == lobes
      ? WavyShape(lobes: lobes, depth: _lerp(a.depth, depth, t), rotation: _lerp(a.rotation, rotation, t))
      : super.lerpFrom(a, t);

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is WavyShape && other.lobes == lobes && other.depth == depth && other.rotation == rotation;

  @override
  int get hashCode => Object.hash(lobes, depth, rotation);
}

/// [child] filled with [color] inside a [WavyShape].
class ShapeBadge extends StatelessWidget {
  const ShapeBadge({super.key, required this.shape, required this.color, required this.child, this.size});

  final ShapeBorder shape;
  final Color color;
  final Widget child;
  final double? size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: ShapeDecoration(shape: shape, color: color),
          child: Center(child: child),
        ),
      );
}

/// Material 3 Expressive's wavy progress: the done part ripples, the rest
/// is a flat track after a small gap. [moving] lets the wave travel; it
/// stands still otherwise (and costs nothing per frame).
class WavyProgress extends StatelessWidget {
  const WavyProgress({
    super.key,
    required this.value,
    this.circular = false,
    this.moving = false,
    this.color,
    this.trackColor,
    this.thickness = 8,
  });

  final double value;
  final bool circular;
  final bool moving;
  final Color? color;
  final Color? trackColor;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    CustomPainter painter(ValueNotifier<double>? time) => _WavyPainter(
          value: value.clamp(0, 1),
          circular: circular,
          color: color ?? scheme.primary,
          track: trackColor ?? scheme.secondaryContainer,
          thickness: thickness,
          time: time,
        );
    final paint = moving
        ? FxTime(fps: 30, builder: (context, t) => CustomPaint(painter: painter(t), size: Size.infinite))
        : CustomPaint(painter: painter(null), size: Size.infinite);
    return circular ? AspectRatio(aspectRatio: 1, child: paint) : SizedBox(height: thickness * 4, child: paint);
  }
}

class _WavyPainter extends CustomPainter {
  _WavyPainter({
    required this.value,
    required this.circular,
    required this.color,
    required this.track,
    required this.thickness,
    required this.time,
  }) : super(repaint: time);

  final double value;
  final bool circular;
  final Color color, track;
  final double thickness;
  final ValueNotifier<double>? time;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = (time?.value ?? 0) * math.pi * 2 * 0.6;
    final amp = thickness * 0.55;
    final gap = thickness * 1.6;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    if (circular) {
      final c = size.center(Offset.zero);
      final r = size.shortestSide / 2 - thickness - amp;
      final circumference = 2 * math.pi * r;
      final waves = (circumference / (thickness * 6)).roundToDouble();
      final done = value * 2 * math.pi;
      final gapAngle = gap / r;
      if (value < 1) {
        // Flat track from just after the wave back round to just before it.
        final start = -math.pi / 2 + done + (value > 0 ? gapAngle : 0);
        final sweep = 2 * math.pi - done - (value > 0 ? gapAngle * 2 : 0);
        if (sweep > 0) {
          canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, sweep, false, stroke..color = track);
        }
      }
      if (value <= 0) return;
      final path = Path();
      final steps = math.max(2, (done * r / 2).ceil());
      for (var i = 0; i <= steps; i++) {
        final a = done * i / steps;
        final rr = r + amp * math.sin(waves * a - phase);
        final p = c + Offset(math.cos(a - math.pi / 2), math.sin(a - math.pi / 2)) * rr;
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, stroke..color = color);
      return;
    }
    final y = size.height / 2;
    final left = thickness / 2, right = size.width - thickness / 2;
    final x = left + (right - left) * value;
    if (x + gap < right) {
      canvas.drawLine(Offset(x + gap, y), Offset(right, y), stroke..color = track);
    }
    if (value > 0) {
      final path = Path()..moveTo(left, y + amp * math.sin(-phase));
      final wavelength = thickness * 5;
      for (var px = left; px <= x; px += 2) {
        path.lineTo(px, y + amp * math.sin((px - left) / wavelength * 2 * math.pi - phase));
      }
      canvas.drawPath(path, stroke..color = color);
    }
  }

  @override
  bool shouldRepaint(_WavyPainter old) =>
      old.value != value || old.color != color || old.track != track || old.circular != circular || old.thickness != thickness;
}
