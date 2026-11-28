import 'dart:async';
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
///
/// The ticker is stopped between frames: a running ticker asks for a frame
/// on every vsync, and each of those frames is composited and rasterised
/// again (on the web, the whole scene) even when nothing changed.
class FxTime extends StatefulWidget {
  const FxTime({super.key, required this.builder, this.fps = 30});

  final int fps;
  final Widget Function(BuildContext context, ValueNotifier<double> seconds) builder;

  @override
  State<FxTime> createState() => _FxTimeState();
}

class _FxTimeState extends State<FxTime> with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier<double>(0);
  final _clock = Stopwatch()..start();
  late final Ticker _ticker;
  Timer? _wake;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      _seconds.value = _clock.elapsedMicroseconds / 1e6;
      _ticker.stop();
      // Wake half a vsync early so the next tick lands on time.
      final wait = 1000000 ~/ widget.fps - 8000;
      _wake = Timer(Duration(microseconds: math.max(0, wait)), _ticker.start);
    })
      ..start();
  }

  @override
  void dispose() {
    _wake?.cancel();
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
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return RepaintBoundary(
      child: FxTime(
        builder: (context, t) => CustomPaint(
          size: Size.infinite,
          painter: switch (fx) {
            BackgroundFx.dotRipples => _DotRipplesPainter(t, colors, dpr),
            BackgroundFx.dotTerrain => _DotTerrainPainter(t, colors, dpr),
            _ => _DotWavesPainter(t, colors, dpr),
          },
        ),
      ),
    );
  }
}

/// Dots are bucketed into a few intensity steps of size and opacity.
const _buckets = 7;

/// Every dot is a copy of a pre-drawn circle, so a whole frame is a single
/// `drawRawAtlas` call: textured quads the GPU draws cheaply, instead of
/// thousands of round points to tessellate. This is what keeps the effects
/// smooth on low-power devices, the web build especially.
///
/// The sheet holds one anti-aliased circle per bucket, drawn at its real
/// size in physical pixels, so dots are copied 1:1 and keep soft edges.
class _DotSheet {
  _DotSheet(List<double> diameters, this.dpr)
      : cell = (diameters.reduce(math.max) * dpr).ceil() + 2.0,
        image = _draw(diameters, dpr, (diameters.reduce(math.max) * dpr).ceil() + 2.0);

  final double dpr;

  /// Side of one bucket's square cell, in physical pixels.
  final double cell;
  final ui.Image image;

  static ui.Image _draw(List<double> diameters, double dpr, double cell) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = Colors.white;
    for (var b = 0; b < diameters.length; b++) {
      canvas.drawCircle(Offset(cell * (b + 0.5), cell / 2), diameters[b] * dpr / 2, paint);
    }
    return recorder.endRecording().toImageSync((cell * diameters.length).toInt(), cell.toInt());
  }

  static final _cache = <String, _DotSheet>{};

  static _DotSheet of(List<double> diameters, double dpr) =>
      _cache.putIfAbsent('$dpr $diameters', () => _DotSheet(diameters, dpr));
}

/// Per-frame buffers, reused across frames and painters.
var _xforms = Float32List(0), _rects = Float32List(0), _colors = Int32List(0);

void _ensureCapacity(int dots) {
  if (_colors.length >= dots) return;
  final n = math.max(dots, _colors.length * 2);
  _xforms = Float32List(n * 4)..setAll(0, _xforms);
  _rects = Float32List(n * 4)..setAll(0, _rects);
  _colors = Int32List(n)..setAll(0, _colors);
}

abstract class _DotPainter extends CustomPainter {
  _DotPainter(this.time, this.colors, this.dpr) : super(repaint: time);

  final ValueNotifier<double> time;
  final (Color, Color) colors;
  final double dpr;

  /// Fills [out] with (x, y, intensity 0..1) for every dot.
  void dots(Size size, double t, void Function(double x, double y, double v) out);

  /// Dot diameter for intensity bucket [b] of [_buckets].
  double diameter(int b) => 1.2 + b * 0.75;

  @override
  void paint(Canvas canvas, Size size) {
    // Colour runs from the first colour at the left edge to the second at
    // the right; opacity steps up with the bucket.
    final (from, to) = colors;
    final r0 = from.r * 255, g0 = from.g * 255, b0 = from.b * 255;
    final dr = to.r * 255 - r0, dg = to.g * 255 - g0, db = to.b * 255 - b0;
    final alphas = [for (var b = 0; b < _buckets; b++) ((0.12 + 0.88 * (b + 1) / _buckets) * 255).round() << 24];
    final sheet = _DotSheet.of([for (var b = 0; b < _buckets; b++) diameter(b)], dpr);
    final cell = sheet.cell, scale = 1 / dpr, half = cell / dpr / 2;
    final width = size.width;
    var n = 0;
    dots(size, time.value, (x, y, v) {
      if (v <= 0.04) return;
      _ensureCapacity(n + 1);
      final b = (v.clamp(0.0, 0.999) * _buckets).floor();
      final i = n * 4;
      _xforms[i] = scale;
      _xforms[i + 1] = 0;
      _xforms[i + 2] = x - half;
      _xforms[i + 3] = y - half;
      _rects[i] = b * cell;
      _rects[i + 1] = 0;
      _rects[i + 2] = (b + 1) * cell;
      _rects[i + 3] = cell;
      final f = (x / width).clamp(0.0, 1.0);
      _colors[n] = alphas[b] |
          (r0 + dr * f).round() << 16 |
          (g0 + dg * f).round() << 8 |
          (b0 + db * f).round();
      n++;
    });
    if (n == 0) return;
    canvas.drawRawAtlas(
      sheet.image,
      Float32List.sublistView(_xforms, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.colors != colors || old.dpr != dpr;
}

/// A dot grid with bands of light rolling across it like swell.
class _DotWavesPainter extends _DotPainter {
  _DotWavesPainter(super.time, super.colors, super.dpr);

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
  _DotRipplesPainter(super.time, super.colors, super.dpr);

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
  _DotTerrainPainter(super.time, super.colors, super.dpr);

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
