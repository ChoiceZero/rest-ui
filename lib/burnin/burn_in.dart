import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../settings/settings.dart';

/// OLED burn-in protection for long-running screens.
///
/// * **Checker mask**: switches off every other pixel in a fine checker
///   pattern, so each lit pixel only runs half the time. Every
///   [Settings.invertMinutes] the pattern swaps, resting the other half.
/// * **Pixel shift**: orbits all content a few pixels so static edges
///   (digits, panel borders) never sit on the same pixels for long.
class BurnInGuard extends StatefulWidget {
  const BurnInGuard({super.key, required this.settings, required this.child});

  final Settings settings;
  final Widget child;

  @override
  State<BurnInGuard> createState() => _BurnInGuardState();
}

class _BurnInGuardState extends State<BurnInGuard> {
  static const _shiftRadius = 4.0; // logical px
  static const _shiftSteps = 8;
  static const _shiftEvery = Duration(minutes: 1);

  Timer? _invertTimer;
  Timer? _shiftTimer;
  bool _inverted = false;
  int _shiftStep = 0;

  @override
  void initState() {
    super.initState();
    _restartTimers();
  }

  @override
  void didUpdateWidget(BurnInGuard old) {
    super.didUpdateWidget(old);
    final s = widget.settings, o = old.settings;
    if (s.checkerEnabled != o.checkerEnabled ||
        s.invertMinutes != o.invertMinutes ||
        s.pixelShift != o.pixelShift) {
      _restartTimers();
    }
  }

  void _restartTimers() {
    _invertTimer?.cancel();
    _shiftTimer?.cancel();
    final s = widget.settings;
    if (s.checkerEnabled) {
      _invertTimer = Timer.periodic(
        Duration(minutes: s.invertMinutes),
        (_) => setState(() => _inverted = !_inverted),
      );
    }
    if (s.pixelShift) {
      _shiftTimer = Timer.periodic(_shiftEvery, (_) => setState(() => _shiftStep++));
    }
  }

  @override
  void dispose() {
    _invertTimer?.cancel();
    _shiftTimer?.cancel();
    super.dispose();
  }

  Offset get _shift {
    if (!widget.settings.pixelShift) return Offset.zero;
    final a = (_shiftStep % _shiftSteps) / _shiftSteps * 2 * math.pi;
    return Offset(math.cos(a), math.sin(a)) * _shiftRadius;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return Stack(fit: StackFit.expand, children: [
      TweenAnimationBuilder<Offset>(
        tween: Tween(end: _shift),
        duration: const Duration(seconds: 4),
        curve: Curves.easeInOut,
        builder: (context, offset, child) => Transform.translate(offset: offset, child: child),
        child: widget.child,
      ),
      // Painted last and outside the shifted subtree so the mask stays
      // aligned to the physical pixel grid.
      if (s.checkerEnabled) CheckerMask(cell: s.checkerCell, inverted: _inverted),
    ]);
  }
}

/// Paints opaque black over alternating physical pixels.
class CheckerMask extends StatefulWidget {
  const CheckerMask({super.key, this.cell = 1, this.inverted = false});

  /// Size of one checker square, in physical pixels.
  final int cell;

  /// Swap which squares are blacked out.
  final bool inverted;

  @override
  State<CheckerMask> createState() => _CheckerMaskState();
}

class _CheckerMaskState extends State<CheckerMask> {
  static Future<ui.Image>? _tile;
  ui.Image? _image;

  /// A 2×2 tile: black in two diagonal corners, transparent in the others.
  static Future<ui.Image> _makeTile() {
    final pixels = Uint8List.fromList([
      0, 0, 0, 255, 0, 0, 0, 0, //
      0, 0, 0, 0, 0, 0, 0, 255,
    ]);
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(pixels, 2, 2, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  @override
  void initState() {
    super.initState();
    (_tile ??= _makeTile()).then((img) {
      if (mounted) setState(() => _image = img);
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _CheckerPainter(
            image: image,
            cell: widget.cell,
            inverted: widget.inverted,
            devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          ),
        ),
      ),
    );
  }
}

class _CheckerPainter extends CustomPainter {
  _CheckerPainter({
    required this.image,
    required this.cell,
    required this.inverted,
    required this.devicePixelRatio,
  });

  final ui.Image image;
  final int cell;
  final bool inverted;
  final double devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    // One tile texel = `cell` physical pixels. Nearest-neighbour sampling
    // keeps the edges hard; shifting by one cell inverts the pattern.
    final s = cell / devicePixelRatio;
    final matrix = Matrix4.diagonal3Values(s, s, 1)..setTranslationRaw(inverted ? s : 0, 0, 0);
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false
      ..shader = ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        matrix.storage,
        filterQuality: FilterQuality.none,
      );
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_CheckerPainter old) =>
      old.image != image ||
      old.cell != cell ||
      old.inverted != inverted ||
      old.devicePixelRatio != devicePixelRatio;
}
