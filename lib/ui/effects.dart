import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app_scope.dart';
import '../settings/settings.dart';
import 'photos.dart';

extension BackgroundFxX on BackgroundFx {
  String get label => switch (this) {
        BackgroundFx.off => 'Off',
        BackgroundFx.dotWaves => 'Dot waves',
        BackgroundFx.dotRipples => 'Dot ripples',
        BackgroundFx.dotTerrain => 'Dot terrain',
        BackgroundFx.matrix => 'Matrix rain',
        BackgroundFx.photo => 'Photo',
        BackgroundFx.albumArt => 'Album art',
      };

  IconData get icon => switch (this) {
        BackgroundFx.off => Icons.block_rounded,
        BackgroundFx.dotWaves => Icons.blur_linear_rounded,
        BackgroundFx.dotRipples => Icons.blur_circular_rounded,
        BackgroundFx.dotTerrain => Icons.grid_4x4_rounded,
        BackgroundFx.matrix => Icons.terminal_rounded,
        BackgroundFx.photo => Icons.landscape_rounded,
        BackgroundFx.albumArt => Icons.album_rounded,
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
    if (fx == BackgroundFx.albumArt) return const AlbumArtBackdrop();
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
            BackgroundFx.matrix => _MatrixRainPainter(t, dpr),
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

/// Half-width katakana and digits: the glyphs the code rain is made of.
final _rainGlyphs = [
  for (var c = 0xFF66; c <= 0xFF9D; c++) String.fromCharCode(c),
  for (var d = 0; d <= 9; d++) '$d',
];

/// Every rain glyph pre-drawn once, white with a soft glow, in a grid of
/// square cells, so a frame of rain is a single `drawRawAtlas` call like
/// the dot effects, instead of laying out hundreds of glyphs every frame.
class _GlyphSheet {
  _GlyphSheet(double fontSize, this.dpr)
      : cell = (fontSize * dpr * 1.5).ceilToDouble(),
        image = _draw(fontSize, dpr, (fontSize * dpr * 1.5).ceilToDouble());

  static const perRow = 16;

  final double dpr;

  /// Side of one glyph's square cell, in physical pixels.
  final double cell;
  final ui.Image image;

  int get count => _rainGlyphs.length;

  /// Left, top of glyph [g]'s cell in [image].
  (double, double) origin(int g) => ((g % perRow) * cell, (g ~/ perRow) * cell);

  static ui.Image _draw(double fontSize, double dpr, double cell) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final style = TextStyle(
      color: Colors.white,
      fontSize: fontSize * dpr,
      height: 1,
      shadows: [Shadow(color: Colors.white.withValues(alpha: 0.6), blurRadius: 3 * dpr)],
    );
    for (var g = 0; g < _rainGlyphs.length; g++) {
      final text = TextPainter(
        text: TextSpan(text: _rainGlyphs[g], style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (g % perRow + 0.5) * cell, y = (g ~/ perRow + 0.5) * cell;
      text.paint(canvas, Offset(x - text.width / 2, y - text.height / 2));
      text.dispose();
    }
    final rows = (_rainGlyphs.length / perRow).ceil();
    return recorder.endRecording().toImageSync((cell * perRow).toInt(), (cell * rows).toInt());
  }

  static final _cache = <String, _GlyphSheet>{};
  static var _watchingFonts = false;

  static _GlyphSheet of(double fontSize, double dpr) {
    if (!_watchingFonts) {
      _watchingFonts = true;
      // Katakana usually come from a fallback font, which on the web is
      // downloaded after the first glyphs are laid out: redraw the sheet
      // once it arrives instead of keeping empty boxes.
      PaintingBinding.instance.systemFonts.addListener(_cache.clear);
    }
    return _cache.putIfAbsent('$fontSize $dpr', () => _GlyphSheet(fontSize, dpr));
  }
}

/// A repeatable pseudo-random number in 0..1 for the given integers. It is
/// float-based so it gives the same values on the web as on native.
double _rand(int a, [int b = 0, int c = 0]) {
  final v = math.sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453;
  return v - v.floorToDouble();
}

/// Green glyphs falling in columns, each stream led by a bright head and
/// fading behind it, over a grid of glyphs that slowly mutate in place.
///
/// Everything is a pure function of time, like the dot effects: each column
/// has its own speed, trail length and gap, chosen from its index.
class _MatrixRainPainter extends CustomPainter {
  _MatrixRainPainter(this.time, this.dpr) : super(repaint: time);

  final ValueNotifier<double> time;
  final double dpr;

  static const _fontSize = 15.0, _pitchX = 18.0, _pitchY = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = _GlyphSheet.of(_fontSize, dpr);
    final t = time.value;
    final cols = (size.width / _pitchX).ceil();
    final rows = (size.height / _pitchY).ceil();
    final scale = 1 / dpr, half = sheet.cell / dpr / 2;
    var n = 0;

    void glyph(int col, int row, int g, int color) {
      _ensureCapacity(n + 1);
      final i = n * 4;
      _xforms[i] = scale;
      _xforms[i + 1] = 0;
      _xforms[i + 2] = (col + 0.5) * _pitchX - half;
      _xforms[i + 3] = (row + 0.5) * _pitchY - half;
      final (gx, gy) = sheet.origin(g);
      _rects[i] = gx;
      _rects[i + 1] = gy;
      _rects[i + 2] = gx + sheet.cell;
      _rects[i + 3] = gy + sheet.cell;
      _colors[n] = color;
      n++;
    }

    for (var c = 0; c < cols; c++) {
      final speed = 6 + 12 * _rand(c, 1); // rows per second
      final length = 8 + (18 * _rand(c, 2)).floor();
      final period = rows + length + (rows * (0.15 + 1.1 * _rand(c, 3))).floor();
      final head = ((t * speed + period * _rand(c, 4)) % period).floor();
      for (var k = 0; k < length; k++) {
        final row = head - k;
        if (row < 0) break;
        if (row >= rows) continue;
        // Glyphs mutate in place every so often; the head flickers fast.
        final rate = k == 0 ? 10.0 : 0.3 + 1.5 * _rand(c, row, 5);
        final g = (_rand(c, row, (t * rate).floor()) * sheet.count).floor();
        if (k == 0) {
          glyph(c, row, g, 0xF2D8FFE0);
        } else {
          final f = k / length;
          final a = (math.pow(1 - f, 1.4) * 0.9 * 255).round();
          // From light green just behind the head to deep green at the tail.
          final r = (0x60 * (1 - f)).round();
          final gr = (0xFF - 0x70 * f).round();
          final b = (0x80 - 0x50 * f).round();
          glyph(c, row, g, a << 24 | r << 16 | gr << 8 | b);
        }
      }
    }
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
  bool shouldRepaint(_MatrixRainPainter old) => old.dpr != dpr;
}

/// The cover of what is playing, blurred and dimmed to fill the screen.
/// Black when nothing with artwork is playing.
class AlbumArtBackdrop extends StatelessWidget {
  const AlbumArtBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final media = AppScope.maybeOf(context)?.media;
    if (media == null) return const SizedBox.expand();
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        final art = media.nowPlaying?.art;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 800),
          child: art == null
              ? const SizedBox.expand()
              : RepaintBoundary(
                  key: ValueKey(art),
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40, tileMode: TileMode.clamp),
                    child: ColorFiltered(
                      // Dim so content on top stays readable.
                      colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.45), BlendMode.srcATop),
                      // The blur hides detail, so a small decode is enough.
                      child: Image(
                        image: ResizeImage(MemoryImage(art), width: 256, height: 256, policy: ResizeImagePolicy.fit),
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
