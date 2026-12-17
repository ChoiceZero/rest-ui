import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../settings/settings.dart';
import '../ui/expressive.dart';
import '../ui/theme.dart';
import 'clocks.dart';
import 'common.dart';

/// Hours and minutes of [now] as two strings, in the user's 12/24 h format.
(String, String) _hhmm(DateTime now, Settings settings) {
  final parts = formatTime(now, use24h: settings.use24h).split(':');
  return (parts[0].padLeft(2, '0'), parts[1]);
}

/// Rebuilds each minute and lays [builder]'s output out in a safe, padded
/// area, as a landscape or a portrait arrangement.
class _Face extends StatelessWidget {
  const _Face({required this.builder, this.padding = 28});

  final Widget Function(BuildContext context, DateTime now, bool landscape) builder;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: TickBuilder(
          clock: AppScope.of(context).clock,
          builder: (context, now) => OrientationBuilder(
            builder: (context, o) => builder(context, now, o == Orientation.landscape),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Flip

/// Two split-flap cards, hours and minutes, that flip when they change.
class FlipClock extends StatelessWidget {
  const FlipClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return _Face(builder: (context, now, landscape) {
      final (h, m) = _hhmm(now, settings);
      final cards = [_FlipCard(text: h, animate: settings.motion), _FlipCard(text: m, animate: settings.motion)];
      return Center(
        child: landscape
            ? Scaled(
                size: const Size(1000, 480),
                child: Row(children: [Expanded(child: cards[0]), const SizedBox(width: 28), Expanded(child: cards[1])]),
              )
            : Scaled(
                size: const Size(440, 900),
                child: Column(children: [Expanded(child: cards[0]), const SizedBox(height: 24), Expanded(child: cards[1])]),
              ),
      );
    });
  }
}

class _FlipCard extends StatelessWidget {
  const _FlipCard({required this.text, required this.animate});

  final String text;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final digits = Text(
      text,
      key: ValueKey(text),
      style: displayFont(weight: 800, size: 300, color: glass ? Colors.white : scheme.onSurface).copyWith(height: 1),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(48),
        color: glass ? Colors.white.withValues(alpha: 0.1) : scheme.surfaceContainerHigh,
      ),
      child: Stack(alignment: Alignment.center, children: [
        FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: animate ? 450 : 0),
              switchInCurve: Curves.easeOutBack,
              transitionBuilder: (child, a) => AnimatedBuilder(
                animation: a,
                child: child,
                builder: (context, child) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateX((1 - a.value) * math.pi / 2),
                  child: child,
                ),
              ),
              child: digits,
            ),
          ),
        ),
        // The split between the two flaps, with its hinges.
        Container(height: 6, color: glass ? Colors.black54 : Colors.black),
        for (final x in [-1.0, 1.0])
          Align(
            alignment: Alignment(x, 0),
            child: Container(
              width: 14,
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: ShapeDecoration(shape: const StadiumBorder(), color: scheme.outlineVariant),
            ),
          ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Words

const _hourWords = [
  'twelve', 'one', 'two', 'three', 'four', 'five', 'six', //
  'seven', 'eight', 'nine', 'ten', 'eleven',
];
const _minuteWords = [
  '', 'five past', 'ten past', 'quarter past', 'twenty past', 'twenty-five past', 'half past', //
  'twenty-five to', 'twenty to', 'quarter to', 'ten to', 'five to',
];

/// The time in words, to the nearest five minutes: "It's quarter past
/// nine". Returns the lead-in, the minutes phrase and the hour.
(String, String, String) timeInWords(DateTime t) {
  final five = ((t.minute + 2.5) ~/ 5) % 12;
  // Round up into the next hour from "twenty-five to" on, and at :58+.
  final nextHour = five >= 7 || t.minute >= 58;
  final hour = _hourWords[(t.hour + (nextHour ? 1 : 0)) % 12];
  if (five == 0) return ('It’s', hour, 'o’clock');
  return ('It’s', _minuteWords[five], hour);
}

/// The time written out, big, with the hour in the accent colour.
class WordsClock extends StatelessWidget {
  const WordsClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return _Face(
      padding: 48,
      builder: (context, now, landscape) {
        final (lead, middle, last) = timeInWords(now);
        final dim = displayFont(weight: 500, size: 120, color: scheme.onSurfaceVariant).copyWith(height: 1.05);
        final bright = displayFont(weight: 850, size: 120, color: glass ? Colors.white : scheme.primary)
            .copyWith(height: 1.05);
        final oclock = last == 'o’clock';
        return Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            child: SizedBox(
              width: landscape ? 1000 : 520,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '$lead ', style: dim),
                  TextSpan(text: '$middle ', style: oclock ? bright : dim),
                  TextSpan(text: last, style: oclock ? dim : bright),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ Blocks

/// Each digit on its own tall tile, in four different tonal colours.
class BlocksClock extends StatelessWidget {
  const BlocksClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final colors = glass
        ? List.filled(4, (Colors.white.withValues(alpha: 0.14), Colors.white))
        : [
            (scheme.primaryContainer, scheme.onPrimaryContainer),
            (scheme.tertiaryContainer, scheme.onTertiaryContainer),
            (scheme.secondaryContainer, scheme.onSecondaryContainer),
            (scheme.primary, scheme.onPrimary),
          ];
    return _Face(builder: (context, now, landscape) {
      final (h, m) = _hhmm(now, settings);
      final digits = (h + m).characters.toList();
      Widget tile(int i) => Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(color: colors[i].$1, borderRadius: BorderRadius.circular(56)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: FittedBox(
                  child: Text(digits[i],
                      style: displayFont(weight: 850, size: 260, color: colors[i].$2).copyWith(height: 1)),
                ),
              ),
            ),
          );
      const gap = SizedBox(width: 16, height: 16);
      return landscape
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              tile(0), gap, tile(1), const SizedBox(width: 40), tile(2), gap, tile(3), //
            ])
          : Column(children: [
              Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tile(0), gap, tile(1)])),
              gap,
              Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [tile(2), gap, tile(3)])),
            ]);
    });
  }
}

// ------------------------------------------------------------------ Dots

/// 5 × 7 dot-matrix glyphs, top row first.
const _dotGlyphs = {
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11111', '00010', '00100', '00010', '00001', '10001', '01110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  ':': ['0', '0', '1', '0', '1', '0', '0'],
};

/// The time on an LED dot matrix; unlit dots glow faintly.
class DotsClock extends StatelessWidget {
  const DotsClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return _Face(builder: (context, now, landscape) {
      final (h, m) = _hhmm(now, settings);
      final text = landscape ? '$h:$m' : '$h\n$m';
      return Center(
        child: AspectRatio(
          aspectRatio: _DotsPainter.aspect(text),
          child: CustomPaint(
            painter: _DotsPainter(
              text: text,
              lit: glass ? Colors.white : scheme.primary,
              unlit: glass ? Colors.white.withValues(alpha: 0.07) : scheme.surfaceContainerHigh,
            ),
          ),
        ),
      );
    });
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter({required this.text, required this.lit, required this.unlit});

  final String text;
  final Color lit, unlit;

  /// Columns of one line, with one blank column between glyphs.
  static int _columns(String line) =>
      line.characters.fold<int>(0, (n, c) => n + _dotGlyphs[c]![0].length) + line.length - 1;

  static double aspect(String text) {
    final lines = text.split('\n');
    final cols = lines.map(_columns).reduce(math.max);
    return cols / (lines.length * 7 + (lines.length - 1) * 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lines = text.split('\n');
    final cols = lines.map(_columns).reduce(math.max);
    final rows = lines.length * 7 + (lines.length - 1) * 2;
    final cell = math.min(size.width / cols, size.height / rows);
    final on = Paint()..color = lit;
    final off = Paint()..color = unlit;
    for (final (li, line) in lines.indexed) {
      var x = (cols - _columns(line)) / 2;
      for (final c in line.characters) {
        final glyph = _dotGlyphs[c]!;
        for (var r = 0; r < 7; r++) {
          for (var k = 0; k < glyph[r].length; k++) {
            final center = Offset((x + k + 0.5) * cell, (li * 9 + r + 0.5) * cell);
            canvas.drawCircle(center, cell * 0.38, glyph[r][k] == '1' ? on : off);
          }
        }
        x += glyph[0].length + 1;
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.text != text || old.lit != lit || old.unlit != unlit;
}

// ------------------------------------------------------------------ Colour block

/// The whole screen in the accent's container colour, with huge digits.
class ColorBlockClock extends StatelessWidget {
  const ColorBlockClock({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final bg = glass ? Colors.white.withValues(alpha: 0.12) : scheme.primaryContainer;
    final fg = glass ? Colors.white : scheme.onPrimaryContainer;
    return ColoredBox(
      color: bg,
      child: _Face(
        padding: 36,
        builder: (context, now, landscape) {
          final (h, m) = _hhmm(now, settings);
          final style = displayFont(weight: 900, width: 110, size: 400, color: fg).copyWith(height: 0.95);
          return Stack(children: [
            Positioned.fill(
              child: FittedBox(
                child: landscape
                    ? Text('$h:$m', style: style)
                    : Text('$h\n$m', textAlign: TextAlign.center, style: style),
              ),
            ),
            Align(
              alignment: Alignment.bottomLeft,
              child: Text(formatDate(now), style: displayFont(weight: 700, size: 28, color: fg.withValues(alpha: 0.75))),
            ),
          ]);
        },
      ),
    );
  }
}
