import 'package:flutter/material.dart';

import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';

/// Box breathing: breathe in, hold, out, hold, four seconds each, following
/// a shape that grows and shrinks. Runs only after Start, so the page costs
/// nothing while it just sits there.
class BreathePage extends StatefulWidget {
  const BreathePage({super.key});

  @override
  State<BreathePage> createState() => _BreathePageState();
}

/// The four phases of one breath and how the shape moves in each.
const _phases = [('Breathe in', 0.0, 1.0), ('Hold', 1.0, 1.0), ('Breathe out', 1.0, 0.0), ('Hold', 0.0, 0.0)];
const _phaseSeconds = 4;

/// Phase index, its label, seconds left in it, and the shape's size from 0
/// (empty lungs) to 1 (full), at [t] seconds into the exercise.
(int, String, int, double) breathAt(double t) {
  final cycle = t % (_phaseSeconds * _phases.length);
  final i = cycle ~/ _phaseSeconds;
  final within = (cycle - i * _phaseSeconds) / _phaseSeconds;
  final (label, from, to) = _phases[i];
  final size = from + (to - from) * Curves.easeInOutSine.transform(within);
  return (i, label, _phaseSeconds - (cycle - i * _phaseSeconds).floor(), size);
}

class _BreathePageState extends State<BreathePage> with SingleTickerProviderStateMixin {
  late final _ticker = AnimationController(vsync: this, duration: const Duration(days: 1));
  final _watch = Stopwatch();

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      if (_watch.isRunning) {
        _watch
          ..stop()
          ..reset();
        _ticker.stop();
      } else {
        _watch.start();
        _ticker.repeat();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final running = _watch.isRunning;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 72),
        child: AnimatedBuilder(
          animation: _ticker,
          builder: (context, _) {
            final t = _watch.elapsedMicroseconds / 1e6;
            final (phase, label, left, size) = running ? breathAt(t) : (0, 'Box breathing', 0, 0.35);
            final shape = WavyShape(lobes: 8, depth: 0.06 + 0.06 * size, rotation: t * 0.15);
            // Readable on the shape as its colour deepens.
            final ink = glass ? Colors.white : size < 0.5 ? scheme.onPrimaryContainer : scheme.onPrimary;
            return Column(children: [
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  final full = box.biggest.shortestSide;
                  return Center(
                    child: Stack(alignment: Alignment.center, children: [
                      // The size of full lungs, as a faint guide.
                      ShapeBadge(
                        shape: const WavyShape(lobes: 8, depth: 0.12),
                        size: full,
                        color: glass ? Colors.white.withValues(alpha: 0.06) : scheme.surfaceContainer,
                        child: const SizedBox.shrink(),
                      ),
                      ShapeBadge(
                        shape: shape,
                        size: full * (0.35 + 0.65 * size),
                        color: glass
                            ? Colors.white.withValues(alpha: 0.25)
                            : size < 0.5
                                ? scheme.primaryContainer
                                : scheme.primary,
                        child: const SizedBox.shrink(),
                      ),
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(label, style: displayFont(weight: 700, size: full * 0.08, color: ink)),
                        if (running)
                          Text('$left',
                              style: displayFont(weight: 800, size: full * 0.14, color: ink)
                                  .copyWith(height: 1.1)),
                      ]),
                    ]),
                  );
                }),
              ),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < _phases.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: running && i == phase ? 32 : 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: running && i == phase ? scheme.primary : scheme.outlineVariant,
                    ),
                  ),
                const SizedBox(width: 20),
                RestIconButton(
                  icon: running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  size: 64,
                  emphasized: true,
                  onPressed: _toggle,
                  tooltip: running ? 'Stop' : 'Start',
                ),
              ]),
            ]);
          },
        ),
      ),
    );
  }
}
