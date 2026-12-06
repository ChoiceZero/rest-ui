import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../ui/surfaces.dart';
import '../ui/theme.dart';

/// Items that share one slot of the pager, swiped vertically. A rail on the
/// right shows where you are, with buttons above and below it that cycle up
/// and down without swiping.
class VerticalStack<T> extends StatefulWidget {
  const VerticalStack({
    super.key,
    required this.items,
    required this.index,
    required this.motion,
    required this.railVisible,
    required this.onChanged,
    required this.builder,
  });

  final List<T> items;
  final int index;
  final bool motion;
  final bool railVisible;
  final ValueChanged<int> onChanged;
  final Widget Function(T item) builder;

  @override
  State<VerticalStack<T>> createState() => _VerticalStackState<T>();
}

class _VerticalStackState<T> extends State<VerticalStack<T>> {
  late final _controller = PageController(initialPage: widget.index);

  @override
  void didUpdateWidget(VerticalStack<T> old) {
    super.didUpdateWidget(old);
    // Follow an item chosen from outside, such as the timer ringing.
    if (widget.index != old.index && widget.index != _shown) _show(widget.index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _shown => _controller.hasClients ? (_controller.page ?? widget.index).round() : widget.index;

  void _show(int i) {
    if (!_controller.hasClients) return;
    if (widget.motion) {
      _controller.animateToPage(i, duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubicEmphasized);
    } else {
      _controller.jumpToPage(i);
    }
  }

  /// Moves one item up or down, wrapping around at the ends.
  void _step(int delta) => _show((_shown + delta) % widget.items.length);

  Duration? _lastWheel;

  /// A mouse wheel or trackpad scroll moves one whole item, instead of
  /// dragging the page part of the way. A burst of wheel events counts once.
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final last = _lastWheel;
      if (last != null && event.timeStamp - last < const Duration(milliseconds: 350)) return;
      _lastWheel = event.timeStamp;
      final target = (_shown + ((event as PointerScrollEvent).scrollDelta.dy > 0 ? 1 : -1)).clamp(
        0,
        widget.items.length - 1,
      );
      if (target != _shown) _show(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.index.clamp(0, widget.items.length - 1);
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          scrollDirection: Axis.vertical,
          itemCount: widget.items.length,
          onPageChanged: widget.onChanged,
          // The listener sits inside the PageView so it claims wheel events
          // before the PageView's own scrolling does.
          itemBuilder: (context, i) => Listener(
            onPointerSignal: _onPointerSignal,
            child: Padding(
              // Room for the rail.
              padding: const EdgeInsets.only(right: 24),
              child: KeyedSubtree(key: ValueKey(widget.items[i]), child: widget.builder(widget.items[i])),
            ),
          ),
        ),
        IgnorePointer(
          ignoring: !widget.railVisible,
          child: AnimatedOpacity(
            opacity: widget.railVisible ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: SafeArea(
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RestIconButton(
                        icon: Icons.keyboard_arrow_up_rounded,
                        size: 36,
                        tooltip: 'Up',
                        onPressed: () => _step(-1),
                      ),
                      const SizedBox(height: 10),
                      _StackDots(count: widget.items.length, index: current),
                      const SizedBox(height: 10),
                      RestIconButton(
                        icon: Icons.keyboard_arrow_down_rounded,
                        size: 36,
                        tooltip: 'Down',
                        onPressed: () => _step(1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Vertical page indicator: one dot per item, the current one stretched.
class _StackDots extends StatelessWidget {
  const _StackDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    final on = glass ? Colors.white : scheme.primary;
    final off = glass ? Colors.white.withValues(alpha: 0.5) : scheme.onSurfaceVariant.withValues(alpha: 0.7);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(vertical: 3),
            width: 6,
            height: i == index ? 20 : 6,
            decoration: BoxDecoration(color: i == index ? on : off, borderRadius: BorderRadius.circular(3)),
          ),
      ],
    );
  }
}
