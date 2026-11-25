import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/settings.dart';

extension SceneKindX on SceneKind {
  String get label => switch (this) {
        SceneKind.mountains => 'Mountains',
        SceneKind.dunes => 'Dunes',
        SceneKind.sea => 'Sea',
        SceneKind.forest => 'Forest',
      };

  IconData get icon => switch (this) {
        SceneKind.mountains => Icons.landscape_rounded,
        SceneKind.dunes => Icons.wb_twilight_rounded,
        SceneKind.sea => Icons.waves_rounded,
        SceneKind.forest => Icons.forest_rounded,
      };
}

/// Sky colours through the day: (hour, zenith, horizon).
const _skyKeys = <(double, Color, Color)>[
  (0, Color(0xFF02030A), Color(0xFF0B1024)),
  (4.5, Color(0xFF060A1E), Color(0xFF1A1A3C)),
  (6.2, Color(0xFF2B3A74), Color(0xFFF29A76)),
  (8, Color(0xFF3F7CC8), Color(0xFFA9D2F0)),
  (12, Color(0xFF2F6FC0), Color(0xFF9CC9EF)),
  (17, Color(0xFF3A6DB3), Color(0xFFF0C08A)),
  (19.2, Color(0xFF38306B), Color(0xFFF07A4F)),
  (20.6, Color(0xFF11163A), Color(0xFF3B2A55)),
  (22, Color(0xFF04060F), Color(0xFF0D1226)),
  (24, Color(0xFF02030A), Color(0xFF0B1024)),
];

(Color, Color) skyAt(double hour) {
  for (var i = 0; i < _skyKeys.length - 1; i++) {
    final (h0, z0, o0) = _skyKeys[i];
    final (h1, z1, o1) = _skyKeys[i + 1];
    if (hour >= h0 && hour <= h1) {
      final t = Curves.easeInOut.transform((hour - h0) / (h1 - h0));
      return (Color.lerp(z0, z1, t)!, Color.lerp(o0, o1, t)!);
    }
  }
  return (_skyKeys.first.$2, _skyKeys.first.$3);
}

/// 0 at full day, 1 at full night, smooth through dawn and dusk.
double nightAmount(double hour) {
  double ramp(double a, double b, double x) => ((x - a) / (b - a)).clamp(0.0, 1.0);
  if (hour < 12) return 1 - ramp(5.0, 7.5, hour);
  return ramp(18.5, 21.0, hour);
}

/// Procedural landscape whose sky, sun, moon and stars follow the real time.
class ScenePainter extends CustomPainter {
  ScenePainter({required this.kind, required this.time, this.hourOverride}) : super(repaint: time);

  final SceneKind kind;

  /// Seconds since the animation started.
  final ValueNotifier<double> time;

  /// Fixed time of day, for previews.
  final double? hourOverride;

  static final _stars = () {
    final r = math.Random(7);
    return List.generate(140, (_) => (r.nextDouble(), r.nextDouble() * 0.7, r.nextDouble(), 0.4 + r.nextDouble() * 1.4));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final now = DateTime.now();
    final hour = hourOverride ?? now.hour + now.minute / 60 + now.second / 3600;
    final t = time.value;
    final w = size.width, h = size.height;
    final night = nightAmount(hour);
    final (zenith, horizon) = skyAt(hour);
    final horizonY = h * (kind == SceneKind.sea ? 0.6 : 0.68);

    // Sky.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [zenith, horizon],
          stops: [0, horizonY / h],
        ).createShader(Offset.zero & size),
    );

    // Stars.
    if (night > 0.02) {
      final p = Paint();
      for (final (sx, sy, phase, r) in _stars) {
        final twinkle = 0.55 + 0.45 * math.sin(t * (0.6 + phase * 1.8) + phase * 40);
        p.color = Colors.white.withValues(alpha: night * twinkle * 0.85);
        canvas.drawCircle(Offset(sx * w, sy * horizonY), r, p);
      }
    }

    // Sun by day, moon by night, travelling along an arc.
    final isDay = hour >= 6 && hour <= 20;
    final arc = isDay ? (hour - 6) / 14 : ((hour - 20 + 24) % 24) / 10;
    final body = Offset(w * (0.08 + 0.84 * arc), horizonY - math.sin(math.pi * arc) * horizonY * 0.78);
    final bodyR = math.min(w, h) * 0.045;
    final low = 1 - math.sin(math.pi * arc).clamp(0.0, 1.0);
    final bodyColor = isDay ? Color.lerp(const Color(0xFFFFF4D6), const Color(0xFFFF8A4C), low)! : const Color(0xFFE8ECF7);
    canvas.drawCircle(
      body,
      bodyR * 5,
      Paint()
        ..shader = RadialGradient(colors: [
          bodyColor.withValues(alpha: isDay ? 0.45 : 0.18),
          bodyColor.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: body, radius: bodyR * 5)),
    );
    canvas.drawCircle(body, bodyR, Paint()..color = bodyColor);
    if (!isDay) {
      // Crescent shadow.
      canvas.drawCircle(body + Offset(bodyR * 0.45, -bodyR * 0.2), bodyR * 0.92, Paint()..color = zenith.withValues(alpha: 0.9));
    }

    // Clouds drift by day and glow at dusk.
    final cloudAlpha = (1 - night) * 0.55 + 0.08;
    final cloudColor = Color.lerp(Colors.white, horizon, 0.35 + night * 0.4)!.withValues(alpha: cloudAlpha);
    final cloudPaint = Paint()..color = cloudColor;
    for (var i = 0; i < 5; i++) {
      final speed = 6.0 + i * 3.2;
      final span = w + 400;
      final x = ((i * 0.23 * span + t * speed) % span) - 200;
      final y = horizonY * (0.15 + 0.11 * i);
      final s = 0.7 + (i % 3) * 0.25;
      for (final (dx, dy, rx, ry) in const [(0.0, 0.0, 70.0, 22.0), (45.0, -12.0, 50.0, 24.0), (-40.0, -6.0, 45.0, 18.0), (85.0, 2.0, 40.0, 15.0)]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x + dx * s, y + dy * s), width: rx * 2 * s, height: ry * 2 * s), cloudPaint);
      }
    }

    final ground = Color.lerp(_dayGround, const Color(0xFF04060B), night * 0.92)!;
    switch (kind) {
      case SceneKind.mountains:
        _ridges(canvas, size, horizonY, horizon, ground, jagged: true, layers: 4);
      case SceneKind.dunes:
        _ridges(canvas, size, horizonY, horizon, Color.lerp(const Color(0xFFB8733F), const Color(0xFF0A0605), night * 0.9)!, jagged: false, layers: 4);
      case SceneKind.sea:
        _sea(canvas, size, horizonY, horizon, zenith, body, bodyColor, night, t);
      case SceneKind.forest:
        _ridges(canvas, size, horizonY, horizon, ground, jagged: false, layers: 2);
        _trees(canvas, size, horizonY, horizon, ground);
    }
  }

  Color get _dayGround => switch (kind) {
        SceneKind.mountains => const Color(0xFF26384A),
        SceneKind.forest => const Color(0xFF173326),
        _ => const Color(0xFF26384A),
      };

  double _ridge(double x, int layer, {required bool jagged}) {
    final s = layer * 1.7 + 0.3;
    if (jagged) {
      return (1 - (math.sin(x * 0.0042 + s)).abs()) * 0.55 +
          (1 - (math.sin(x * 0.011 + s * 2.1)).abs()) * 0.3 +
          math.sin(x * 0.031 + s * 3.3) * 0.06;
    }
    return math.sin(x * 0.0035 + s) * 0.5 + math.sin(x * 0.0081 + s * 1.9) * 0.3 + 0.4;
  }

  void _ridges(Canvas canvas, Size size, double horizonY, Color horizon, Color ground, {required bool jagged, required int layers}) {
    for (var i = 0; i < layers; i++) {
      final depth = (i + 1) / layers; // 0 far → 1 near
      final base = horizonY + (size.height - horizonY) * (i / layers) * 0.85;
      final amp = size.height * (jagged ? 0.24 : 0.07) * (1.15 - depth * 0.45);
      final path = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width + 8; x += 6) {
        path.lineTo(x, base - _ridge(x + i * 517, i, jagged: jagged) * amp);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = Color.lerp(horizon, ground, 0.35 + 0.65 * depth)!);
    }
  }

  void _trees(Canvas canvas, Size size, double horizonY, Color horizon, Color ground) {
    for (var layer = 0; layer < 2; layer++) {
      final depth = 0.7 + layer * 0.3;
      final color = Color.lerp(horizon, Color.lerp(ground, Colors.black, 0.35)!, depth)!;
      final paint = Paint()..color = color;
      final baseY = horizonY + (size.height - horizonY) * (0.35 + layer * 0.35);
      final spacing = 26.0 + layer * 14;
      final r = math.Random(11 + layer);
      final floor = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width + spacing; x += spacing * (0.7 + r.nextDouble() * 0.6)) {
        final th = (40 + r.nextDouble() * 50) * (0.8 + layer * 0.7);
        final y = baseY + math.sin(x * 0.006 + layer) * 10;
        canvas.drawPath(
          Path()
            ..moveTo(x, y - th)
            ..lineTo(x + th * 0.22, y)
            ..lineTo(x - th * 0.22, y)
            ..close(),
          paint,
        );
        floor.lineTo(x, y);
      }
      floor
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(floor, paint);
    }
  }

  void _sea(Canvas canvas, Size size, double horizonY, Color horizon, Color zenith, Offset body, Color bodyColor, double night, double t) {
    final w = size.width, h = size.height;
    // Distant island.
    final island = Path()..moveTo(w * 0.62, horizonY);
    for (double x = w * 0.62; x <= w * 0.9; x += 4) {
      final u = (x - w * 0.62) / (w * 0.28);
      island.lineTo(x, horizonY - math.sin(u * math.pi) * h * 0.05 * (1 + 0.3 * math.sin(u * 9)));
    }
    island.close();
    canvas.drawPath(island, Paint()..color = Color.lerp(horizon, const Color(0xFF0A0F1C), 0.55 + night * 0.4)!);

    // Water.
    final water = Rect.fromLTRB(0, horizonY, w, h);
    final deep = Color.lerp(const Color(0xFF0E3554), const Color(0xFF020409), night)!;
    canvas.drawRect(
      water,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(horizon, deep, 0.35)!, deep],
        ).createShader(water),
    );

    // Glinting reflection of the sun or moon.
    final glint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 26; i++) {
      final y = horizonY + 4 + i * (h - horizonY) / 26;
      final spread = 8 + i * 4.0;
      final wobble = math.sin(t * 1.3 + i * 1.7) * spread * 0.5;
      final a = (0.55 - i / 60) * (0.6 + 0.4 * math.sin(t * 2.1 + i));
      glint
        ..color = bodyColor.withValues(alpha: a.clamp(0.0, 1.0))
        ..strokeWidth = 1.5 + i * 0.08;
      canvas.drawLine(Offset(body.dx - spread + wobble, y), Offset(body.dx + spread + wobble, y), glint);
    }

    // Rolling wave lines.
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < 9; i++) {
      final y0 = horizonY + (h - horizonY) * (i + 1) / 10;
      line.color = Colors.white.withValues(alpha: 0.05 + 0.03 * i * (1 - night * 0.6));
      final path = Path()..moveTo(0, y0);
      for (double x = 0; x <= w; x += 10) {
        path.lineTo(x, y0 + math.sin(x * 0.02 + t * (0.6 + i * 0.1) + i) * (1.5 + i * 0.6));
      }
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(ScenePainter old) => old.kind != kind || old.hourOverride != hourOverride;
}
