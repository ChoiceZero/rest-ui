import 'package:flutter/material.dart';

import '../services/clock.dart';

/// Lays [child] out at a fixed design size, then scales it uniformly to fit,
/// so cards look the same on a phone, tablet or desktop browser.
class Scaled extends StatelessWidget {
  const Scaled({super.key, required this.size, required this.child, this.alignment = Alignment.center});

  final Size size;
  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      alignment: alignment,
      child: SizedBox.fromSize(size: size, child: child),
    );
  }
}

enum TickPrecision { second, minute }

/// Rebuilds only when the time changes at the given precision.
class TickBuilder extends StatefulWidget {
  const TickBuilder({super.key, required this.clock, required this.builder, this.precision = TickPrecision.minute});

  final ClockTicker clock;
  final TickPrecision precision;
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<TickBuilder> createState() => _TickBuilderState();
}

class _TickBuilderState extends State<TickBuilder> {
  late DateTime _now = widget.clock.value;

  int _key(DateTime t) => widget.precision == TickPrecision.second
      ? t.millisecondsSinceEpoch ~/ 1000
      : t.millisecondsSinceEpoch ~/ 60000;

  void _onTick() {
    final t = widget.clock.value;
    if (_key(t) != _key(_now)) setState(() => _now = t);
  }

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(_onTick);
  }

  @override
  void didUpdateWidget(TickBuilder old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_onTick);
      widget.clock.addListener(_onTick);
    }
  }

  @override
  void dispose() {
    widget.clock.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// Small uppercase label used as a card header.
class CardLabel extends StatelessWidget {
  const CardLabel(this.text, {super.key, this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(icon, size: 18, color: c), const SizedBox(width: 6)],
      Flexible(
        child: Text(
          text.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.1),
        ),
      ),
    ]);
  }
}

/// Text whose characters roll vertically when they change, like a
/// mechanical counter.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style, this.animate = true});

  final String text;
  final TextStyle style;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (!animate) return Text(text, style: style);
    final chars = text.characters.toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (var i = 0; i < chars.length; i++)
          ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 550),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final incoming = child.key == ValueKey('$i${chars[i]}');
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(begin: Offset(0, incoming ? 0.65 : -0.65), end: Offset.zero)
                        .animate(animation),
                    child: child,
                  ),
                );
              },
              child: Text(chars[i], key: ValueKey('$i${chars[i]}'), style: style),
            ),
          ),
      ],
    );
  }
}
