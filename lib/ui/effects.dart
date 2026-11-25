import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../settings/settings.dart';
import 'scenery.dart';

extension BackgroundFxX on BackgroundFx {
  String get label => switch (this) {
        BackgroundFx.off => 'Off',
        BackgroundFx.waves => 'Waves',
        BackgroundFx.aurora => 'Aurora',
        BackgroundFx.particles => 'Particles',
        BackgroundFx.scenery => 'Scenery',
      };

  IconData get icon => switch (this) {
        BackgroundFx.off => Icons.block_rounded,
        BackgroundFx.waves => Icons.waves_rounded,
        BackgroundFx.aurora => Icons.auto_awesome_rounded,
        BackgroundFx.particles => Icons.bubble_chart_rounded,
        BackgroundFx.scenery => Icons.landscape_rounded,
      };
}

/// Drives an animation clock in seconds, capped at [fps] to spare the GPU
/// and battery on an always-on screen.
class FxTime extends StatefulWidget {
  const FxTime({super.key, required this.builder, this.fps = 30});

  final int fps;
  final Widget Function(BuildContext context, ValueNotifier<double> seconds) builder;

  @override
  State<FxTime> createState() => _FxTimeState();
}

class _FxTimeState extends State<FxTime> with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier<double>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      if (elapsed - _last < Duration(microseconds: 1000000 ~/ widget.fps)) return;
      _last = elapsed;
      _seconds.value = elapsed.inMicroseconds / 1e6;
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _seconds);
}

/// Full-screen animated effect layer.
class FxLayer extends StatelessWidget {
  const FxLayer({super.key, required this.fx, this.scene = SceneKind.mountains});

  final BackgroundFx fx;
  final SceneKind scene;

  @override
  Widget build(BuildContext context) {
    if (fx == BackgroundFx.off) return const SizedBox.expand();
    final scheme = Theme.of(context).colorScheme;
    final palette = [scheme.primary, scheme.tertiary, scheme.secondary, scheme.inversePrimary];
    return RepaintBoundary(
      child: FxTime(
        builder: (context, t) => CustomPaint(
          size: Size.infinite,
          painter: switch (fx) {
            BackgroundFx.waves => _WavesPainter(t, palette),
            BackgroundFx.aurora => _AuroraPainter(t, palette),
            BackgroundFx.particles => _ParticlesPainter(t, palette),
            BackgroundFx.scenery => _DimmedScene(scene, t),
            BackgroundFx.off => null,
          },
        ),
      ),
    );
  }
}

/// Layered, drifting sine waves with glowing crests.
class _WavesPainter extends CustomPainter {
  _WavesPainter(this.time, this.palette) : super(repaint: time);

  final ValueNotifier<double> time;
  final List<Color> palette;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width, h = size.height;
    const layers = 4;
    for (var i = 0; i < layers; i++) {
      final color = palette[i % palette.length];
      final base = h * (0.58 + i * 0.09);
      final amp = h * (0.05 - i * 0.006);
      final k = 2 * math.pi / (w * (0.9 - i * 0.12));
      final speed = 0.25 + i * 0.12;
      final dir = i.isEven ? 1 : -1;
      double y(double x) =>
          base +
          math.sin(x * k + t * speed * dir + i * 1.3) * amp +
          math.sin(x * k * 2.3 - t * speed * 1.4 * dir + i) * amp * 0.45;

      final crest = Path()..moveTo(0, y(0));
      for (double x = 0; x <= w + 8; x += 8) {
        crest.lineTo(x, y(x));
      }
      final body = Path.from(crest)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        body,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0.04)],
          ).createShader(Rect.fromLTRB(0, base - amp * 1.5, w, h)),
      );
      canvas.drawPath(
        crest,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
  }

  @override
  bool shouldRepaint(_WavesPainter old) => old.palette != palette;
}

/// Northern-lights curtains: bright lower edges fading upward.
class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.time, this.palette) : super(repaint: time);

  final ValueNotifier<double> time;
  final List<Color> palette;

  static final _stars = () {
    final r = math.Random(3);
    return List.generate(70, (_) => (r.nextDouble(), r.nextDouble(), r.nextDouble()));
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width, h = size.height;

    final star = Paint();
    for (final (x, y, p) in _stars) {
      star.color = Colors.white.withValues(alpha: 0.25 + 0.25 * math.sin(t * (0.5 + p) + p * 30));
      canvas.drawCircle(Offset(x * w, y * h), 0.6 + p, star);
    }

    final colors = [const Color(0xFF3CF2A6), palette[0], const Color(0xFF7A5CFF)];
    for (var i = 0; i < 3; i++) {
      final color = colors[i];
      final baseY = h * (0.38 + i * 0.1);
      final height = h * (0.32 - i * 0.05);
      double edge(double x) =>
          baseY +
          math.sin(x * 0.004 + t * (0.18 + i * 0.07) + i * 2) * h * 0.06 +
          math.sin(x * 0.011 - t * (0.27 + i * 0.05)) * h * 0.025;
      final path = Path()..moveTo(0, edge(0));
      for (double x = 0; x <= w + 10; x += 10) {
        path.lineTo(x, edge(x));
      }
      for (double x = w + 10; x >= -10; x -= 10) {
        path.lineTo(x, edge(x) - height * (0.75 + 0.25 * math.sin(x * 0.007 + t * 0.4 + i)));
      }
      path.close();
      final pulse = 0.75 + 0.25 * math.sin(t * 0.5 + i * 2);
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              color.withValues(alpha: 0),
              color.withValues(alpha: 0.42 * pulse),
              color.withValues(alpha: 0.10 * pulse),
              color.withValues(alpha: 0),
            ],
            stops: const [0, 0.18, 0.6, 1],
          ).createShader(Rect.fromLTRB(0, baseY - height - h * 0.09, w, baseY + h * 0.09))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.palette != palette;
}

/// Softly glowing motes rising and swaying.
class _ParticlesPainter extends CustomPainter {
  _ParticlesPainter(this.time, this.palette) : super(repaint: time);

  final ValueNotifier<double> time;
  final List<Color> palette;

  static final _seeds = () {
    final r = math.Random(5);
    return List.generate(
      64,
      (_) => (r.nextDouble(), r.nextDouble(), 8 + r.nextDouble() * 22, 1 + r.nextDouble() * 2.6, r.nextDouble() * 10, r.nextInt(4)),
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width, h = size.height;
    final glow = Paint();
    final core = Paint();
    for (final (sx, sy, speed, r, phase, ci) in _seeds) {
      final y = (sy * (h + 40) - t * speed) % (h + 40) - 20;
      final x = sx * w + math.sin(t * 0.35 + phase) * 24;
      final a = 0.45 + 0.4 * math.sin(t * 0.9 + phase * 3);
      final c = palette[ci];
      glow.color = c.withValues(alpha: a * 0.18);
      core.color = Color.lerp(c, Colors.white, 0.4)!.withValues(alpha: a);
      canvas.drawCircle(Offset(x, y), r * 4, glow);
      canvas.drawCircle(Offset(x, y), r, core);
    }
  }

  @override
  bool shouldRepaint(_ParticlesPainter old) => old.palette != palette;
}

/// The scenery, darkened so foreground text stays readable.
class _DimmedScene extends ScenePainter {
  _DimmedScene(SceneKind kind, ValueNotifier<double> time) : super(kind: kind, time: time);

  @override
  void paint(Canvas canvas, Size size) {
    super.paint(canvas, size);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.black.withValues(alpha: 0.35));
  }
}
