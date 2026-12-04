import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../settings/settings.dart';
import 'effects.dart';
import 'theme.dart';

/// A rounded content container: a tonal Material surface, or frosted
/// liquid glass, depending on the current style.
class RestPanel extends StatelessWidget {
  const RestPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 32,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Optional colour wash, e.g. derived from album art.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    if (RestTheme.of(context).glass) {
      return Glass(radius: radius, tint: tint, child: Padding(padding: padding, child: child));
    }
    final scheme = Theme.of(context).colorScheme;
    var color = tint == null
        ? scheme.surfaceContainer
        : Color.alphaBlend(tint!.withValues(alpha: 0.18), scheme.surfaceContainer);
    if (RestTheme.of(context).translucent) color = color.withValues(alpha: 0.78);
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Frosted, refractive "liquid glass" surface.
///
/// Blurs and saturates what is behind it, then paints a soft body gradient,
/// a specular highlight and a light-catching rim.
///
/// Each backdrop blur reads back and filters what is behind it, again on
/// every frame anything on screen moves. Glass inside other glass (the mini
/// player's buttons) only has the outer surface's frost behind it, so it
/// skips its own blur and just paints.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 32,
    this.tint,
    this.blur = 22,
    this.shape = BoxShape.rectangle,
  });

  final Widget child;
  final double radius;
  final Color? tint;
  final double blur;
  final BoxShape shape;

  static final _saturate = ColorFilter.matrix(_saturationMatrix(1.7));

  @override
  Widget build(BuildContext context) {
    final borderRadius = shape == BoxShape.circle ? null : BorderRadius.circular(radius);
    Widget clipped = CustomPaint(
      painter: _GlassPainter(radius: radius, tint: tint, circle: shape == BoxShape.circle),
      child: _InsideGlass(inside: true, child: child),
    );
    if (!_InsideGlass.of(context)) {
      clipped = BackdropFilter(
        filter: ui.ImageFilter.compose(
          outer: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.mirror),
          inner: _saturate,
        ),
        child: clipped,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 28, offset: const Offset(0, 10)),
        ],
      ),
      child: shape == BoxShape.circle
          ? ClipOval(child: clipped)
          : ClipRRect(borderRadius: borderRadius!, child: clipped),
    );
  }
}

/// Whether a subtree sits on [Glass], or on a fresh [RestBackground] again
/// (the style previews in settings).
class _InsideGlass extends InheritedWidget {
  const _InsideGlass({required this.inside, required super.child});

  final bool inside;

  static bool of(BuildContext context) => context.getInheritedWidgetOfExactType<_InsideGlass>()?.inside ?? false;

  @override
  bool updateShouldNotify(_InsideGlass oldWidget) => false;
}

List<double> _saturationMatrix(double s) {
  const r = 0.2126, g = 0.7152, b = 0.0722;
  final i = 1 - s;
  return [
    r * i + s, g * i, b * i, 0, 0, //
    r * i, g * i + s, b * i, 0, 0, //
    r * i, g * i, b * i + s, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}

class _GlassPainter extends CustomPainter {
  _GlassPainter({required this.radius, required this.tint, required this.circle});

  final double radius;
  final Color? tint;
  final bool circle;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = circle ? size.shortestSide / 2 : radius;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(r));

    // Body: light frost that fades toward the lower edge.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.06),
            Colors.white.withValues(alpha: 0.09),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    if (tint != null) {
      canvas.drawRRect(rrect, Paint()..color = tint!.withValues(alpha: 0.16));
    }

    // Specular bloom near the top-left, like light caught in a lens.
    final glowCenter = Offset(size.width * 0.18, size.height * 0.0);
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withValues(alpha: 0.18), Colors.white.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: glowCenter, radius: size.longestSide * 0.55)),
    );

    // Inner glow along the edge gives the glass thickness.
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRRect(
      rrect.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = Colors.white.withValues(alpha: 0.05)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.restore();

    // Rim: bright where light enters (top-left), dim on the sides, catching
    // again at the bottom-right — the refracted edge of liquid glass.
    canvas.drawRRect(
      rrect.deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = SweepGradient(
          center: Alignment.center,
          colors: [
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.38),
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.10),
          ],
          stops: const [0.0, 0.18, 0.5, 0.68, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.radius != radius || old.tint != tint || old.circle != circle;
}

/// Round icon button in the current style.
class RestIconButton extends StatelessWidget {
  const RestIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 48,
    this.emphasized = false,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final bool emphasized;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final iconSize = size * 0.5;
    if (RestTheme.of(context).glass) {
      final button = SizedBox.square(
        dimension: size,
        child: Glass(
          shape: BoxShape.circle,
          blur: 14,
          tint: emphasized ? Colors.white.withValues(alpha: 0.6) : null,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Icon(icon, size: iconSize, color: Colors.white),
            ),
          ),
        ),
      );
      return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
    }
    final style = IconButton.styleFrom(
      minimumSize: Size.square(size),
      fixedSize: Size.square(size),
      iconSize: iconSize,
    );
    return emphasized
        ? IconButton.filled(onPressed: onPressed, icon: Icon(icon), style: style, tooltip: tooltip)
        : IconButton.filledTonal(onPressed: onPressed, icon: Icon(icon), style: style, tooltip: tooltip);
  }
}

/// Pill-shaped text button in the current style.
class RestButton extends StatelessWidget {
  const RestButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (RestTheme.of(context).glass) {
      return Glass(
        radius: 100,
        blur: 14,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(100),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 20, color: Colors.white), const SizedBox(width: 10)],
                Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );
    }
    return icon == null
        ? FilledButton.tonal(onPressed: onPressed, child: Text(label))
        : FilledButton.tonalIcon(onPressed: onPressed, icon: Icon(icon), label: Text(label));
  }
}

/// Full-screen backdrop: pure black for Material (OLED pixels off), drifting
/// colour fields for glass to refract, plus the optional animated effect.
///
/// The [child] always sits at the same place in the tree, so switching style
/// or effect never rebuilds (and resets) the screen on top of it.
class RestBackground extends StatelessWidget {
  const RestBackground({super.key, required this.child, this.effects = true});

  final Widget child;

  /// Draw the animated background effect (off for small previews).
  final bool effects;

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final settings = AppScope.of(context).settings;
    return Stack(fit: StackFit.expand, children: [
      ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final s = settings.value;
          final fx = effects ? s.backgroundFx : BackgroundFx.off;
          return Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Colors.black),
            if (glass) const RepaintBoundary(child: _DriftingBlobs()),
            if (fx != BackgroundFx.off) FxLayer(fx: fx, photoId: s.scenePhoto, motion: s.motion),
          ]);
        },
      ),
      _InsideGlass(inside: false, child: child),
    ]);
  }
}

class _DriftingBlobs extends StatefulWidget {
  const _DriftingBlobs();

  @override
  State<_DriftingBlobs> createState() => _DriftingBlobsState();
}

class _DriftingBlobsState extends State<_DriftingBlobs> with SingleTickerProviderStateMixin {
  // Moves rarely and slowly: keeps the GPU idle between moves and never lets
  // the same colour sit on the same pixels for long.
  static const _moveEvery = Duration(minutes: 2);
  static const _moveFor = Duration(seconds: 24);

  final _random = math.Random();
  late final _move = AnimationController(vsync: this, duration: _moveFor);
  late List<Alignment> _from = _pick();
  late List<Alignment> _to = _from;
  final _cache = _BlobCache();
  Timer? _timer;

  List<Alignment> _pick() => List.generate(
        4,
        (_) => Alignment(_random.nextDouble() * 2.4 - 1.2, _random.nextDouble() * 2.4 - 1.2),
      );

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_moveEvery, (_) {
      setState(() {
        _from = _spots(_move.value);
        _to = _pick();
      });
      _move.forward(from: 0);
    });
  }

  List<Alignment> _spots(double t) {
    final eased = Curves.easeInOutSine.transform(t);
    return [for (var i = 0; i < _to.length; i++) Alignment.lerp(_from[i], _to[i], eased)!];
  }

  @override
  void dispose() {
    _timer?.cancel();
    _move.dispose();
    _cache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _BlobsPainter(
        spots: () => _spots(_move.value),
        colors: [scheme.primary, scheme.tertiary, scheme.secondary, scheme.primaryContainer],
        // Half the screen's pixels: the gradients are soft enough that the
        // 2× stretch does not show, and it is a quarter of the memory.
        resolution: MediaQuery.devicePixelRatioOf(context) / 2,
        cache: _cache,
        repaint: _move,
      ),
      child: const SizedBox.expand(),
    );
  }
}

/// The blobs as a bitmap, kept until they move or the screen changes.
class _BlobCache {
  ui.Image? image;
  Object? key;

  void dispose() {
    image?.dispose();
    image = null;
  }
}

/// Soft colour fields for the glass to refract.
///
/// Four overlapping screen-sized radial gradients cost a lot of fill on a
/// weak GPU, and they were shaded again on every frame anything else
/// animated. Now they are drawn into a bitmap once per move, and a frame
/// just copies that bitmap.
class _BlobsPainter extends CustomPainter {
  _BlobsPainter({
    required this.spots,
    required this.colors,
    required this.resolution,
    required this.cache,
    required super.repaint,
  });

  final List<Alignment> Function() spots;
  final List<Color> colors;

  /// Bitmap pixels per logical pixel.
  final double resolution;
  final _BlobCache cache;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final at = spots();
    final key = Object.hashAll([size, resolution, ...at, ...colors]);
    if (cache.image == null || cache.key != key) {
      final w = (size.width * resolution).ceil(), h = (size.height * resolution).ceil();
      final recorder = ui.PictureRecorder();
      final small = Canvas(recorder)..scale(w / size.width, h / size.height);
      // Same layout as before: a 0.9 × 0.9 box aligned in the screen, with
      // a circle as big as its shorter side.
      final box = Size(size.width * 0.9, size.height * 0.9);
      final radius = box.shortestSide / 2;
      for (var i = 0; i < at.length; i++) {
        final center = at[i].alongOffset(Offset(size.width - box.width, size.height - box.height)) + box.center(Offset.zero);
        final rect = Rect.fromCircle(center: center, radius: radius);
        small.drawOval(
          rect,
          Paint()
            ..shader = RadialGradient(colors: [
              colors[i].withValues(alpha: 0.45),
              colors[i].withValues(alpha: 0),
            ]).createShader(rect),
        );
      }
      final picture = recorder.endRecording();
      cache.image?.dispose();
      cache.image = picture.toImageSync(w, h);
      cache.key = key;
      picture.dispose();
    }
    final image = cache.image!;
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_BlobsPainter old) => old.resolution != resolution || !listEquals(old.colors, colors);
}
