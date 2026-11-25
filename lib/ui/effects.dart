import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../settings/settings.dart';
import 'photos.dart';

extension BackgroundFxX on BackgroundFx {
  String get label => switch (this) {
        BackgroundFx.off => 'Off',
        BackgroundFx.dotWaves => 'Dot waves',
        BackgroundFx.dotRipples => 'Dot ripples',
        BackgroundFx.dotTerrain => 'Dot terrain',
        BackgroundFx.photo => 'Photo',
      };

  IconData get icon => switch (this) {
        BackgroundFx.off => Icons.block_rounded,
        BackgroundFx.dotWaves => Icons.blur_linear_rounded,
        BackgroundFx.dotRipples => Icons.blur_circular_rounded,
        BackgroundFx.dotTerrain => Icons.grid_4x4_rounded,
        BackgroundFx.photo => Icons.landscape_rounded,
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
  const FxLayer({super.key, required this.fx, this.photoId, this.motion = true});

  final BackgroundFx fx;
  final String? photoId;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    if (fx == BackgroundFx.off) return const SizedBox.expand();
    if (fx == BackgroundFx.photo) {
      return PhotoScene(photoId: photoId, motion: motion, dim: 0.5);
    }
    final scheme = Theme.of(context).colorScheme;
    final colors = (scheme.primary, scheme.tertiary);
    return RepaintBoundary(
      child: FxTime(
        builder: (context, t) => CustomPaint(
          size: Size.infinite,
          painter: switch (fx) {
            BackgroundFx.dotRipples => _DotRipplesPainter(t, colors),
            BackgroundFx.dotTerrain => _DotTerrainPainter(t, colors),
            _ => _DotWavesPainter(t, colors),
          },
        ),
      ),
    );
  }
}

/// Dots are bucketed by intensity so a whole frame is a handful of
/// `drawRawPoints` calls instead of thousands of circles.
const _buckets = 7;

abstract class _DotPainter extends CustomPainter {
  _DotPainter(this.time, this.colors) : super(repaint: time);

  final ValueNotifier<double> time;
  final (Color, Color) colors;

  /// Fills [out] with (x, y, intensity 0..1) for every dot.
  void dots(Size size, double t, void Function(double x, double y, double v) out);

  /// Dot diameter for intensity bucket [b] of [_buckets].
  double diameter(int b) => 1.2 + b * 0.75;

  @override
  void paint(Canvas canvas, Size size) {
    final lists = List.generate(_buckets, (_) => <double>[]);
    dots(size, time.value, (x, y, v) {
      if (v <= 0.04) return;
      final b = (v.clamp(0.0, 0.999) * _buckets).floor();
      lists[b]
        ..add(x)
        ..add(y);
    });
    final shaderRect = Offset.zero & size;
    for (var b = 0; b < _buckets; b++) {
      if (lists[b].isEmpty) continue;
      final a = 0.12 + 0.88 * (b + 1) / _buckets;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(lists[b]),
        Paint()
          ..strokeWidth = diameter(b)
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [colors.$1.withValues(alpha: a), colors.$2.withValues(alpha: a)],
          ).createShader(shaderRect),
      );
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.colors != colors;
}

/// A dot grid with bands of light rolling across it like swell.
class _DotWavesPainter extends _DotPainter {
  _DotWavesPainter(super.time, super.colors);

  @override
  void dots(Size size, double t, void Function(double, double, double) out) {
    const gap = 18.0;
    for (double y = gap / 2; y < size.height; y += gap) {
      for (double x = gap / 2; x < size.width; x += gap) {
        final bend = math.sin(y * 0.008 + t * 0.35) * 1.6;
        final w = math.sin(x * 0.011 + y * 0.004 - t * 1.1 + bend);
        final w2 = math.sin(x * 0.004 - y * 0.009 + t * 0.6);
        final v = math.pow((w * 0.7 + w2 * 0.3 + 1) / 2, 3).toDouble();
        // Gentle bob so the grid itself undulates.
        out(x, y + math.sin(x * 0.02 - t * 1.4) * 3 * v, v);
      }
    }
  }
}

/// Rings spreading from slowly wandering points, like rain on a pond.
class _DotRipplesPainter extends _DotPainter {
  _DotRipplesPainter(super.time, super.colors);

  @override
  void dots(Size size, double t, void Function(double, double, double) out) {
    const gap = 16.0;
    final sources = [
      for (var i = 0; i < 3; i++)
        Offset(
          size.width * (0.5 + 0.38 * math.sin(t * 0.07 + i * 2.1)),
          size.height * (0.5 + 0.36 * math.cos(t * 0.05 + i * 1.7)),
        ),
    ];
    for (double y = gap / 2; y < size.height; y += gap) {
      for (double x = gap / 2; x < size.width; x += gap) {
        var v = 0.0;
        for (final s in sources) {
          final d = (Offset(x, y) - s).distance;
          v += math.max(0, math.sin(d * 0.045 - t * 2.2)) * math.exp(-d * 0.0035);
        }
        out(x, y, (v * 0.85).clamp(0.0, 1.0));
      }
    }
  }
}

/// A rolling sea of dots seen in perspective.
class _DotTerrainPainter extends _DotPainter {
  _DotTerrainPainter(super.time, super.colors);

  @override
  double diameter(int b) => 0.8 + b * 0.55;

  @override
  void dots(Size size, double t, void Function(double, double, double) out) {
    final cx = size.width / 2;
    final horizon = size.height * 0.42;
    final focal = size.height * 0.9;
    const rows = 44, cols = 70;
    // Rows scroll toward the viewer.
    final scroll = (t * 0.35) % 1;
    for (var r = 0; r < rows; r++) {
      final z = 1.0 + (r + 1 - scroll) * 0.45; // depth
      final fade = (1 - (z - 1) / (rows * 0.45)).clamp(0.0, 1.0);
      for (var c = 0; c < cols; c++) {
        final wx = (c - cols / 2) * 0.32;
        final h = math.sin(wx * 0.7 + t * 0.8) * math.cos((z + t * 0.35) * 0.9) * 0.55 +
            math.sin(wx * 0.23 - z * 0.4 + t * 0.5) * 0.35;
        final sx = cx + wx / z * focal * 0.5;
        if (sx < -10 || sx > size.width + 10) continue;
        final sy = horizon + (1.4 - h) / z * focal * 0.32;
        final v = fade * (0.35 + 0.65 * ((h + 0.9) / 1.8).clamp(0.0, 1.0));
        out(sx, sy, v * fade);
      }
    }
  }
}
