import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_scope.dart';
import '../burnin/burn_in.dart';
import '../services/timers.dart';
import '../settings/settings.dart';
import '../settings/settings_screen.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import 'links_page.dart';
import 'pages.dart';
import 'tool_pages.dart';
import 'weather_page.dart';

extension StandbyPageX on StandbyPage {
  String get label => switch (this) {
        StandbyPage.clock => 'Clock',
        StandbyPage.info => 'Info',
        StandbyPage.calendar => 'Calendar',
        StandbyPage.weather => 'Weather',
        StandbyPage.nowPlaying => 'Now playing',
        StandbyPage.links => 'Links',
        StandbyPage.timer => 'Timer',
        StandbyPage.stopwatch => 'Stopwatch',
        StandbyPage.pomodoro => 'Pomodoro',
        StandbyPage.scenery => 'Scenery',
      };

  IconData get icon => switch (this) {
        StandbyPage.clock => Icons.schedule_rounded,
        StandbyPage.info => Icons.notes_rounded,
        StandbyPage.calendar => Icons.calendar_month_rounded,
        StandbyPage.weather => Icons.wb_cloudy_rounded,
        StandbyPage.nowPlaying => Icons.graphic_eq_rounded,
        StandbyPage.links => Icons.link_rounded,
        StandbyPage.timer => Icons.hourglass_bottom_rounded,
        StandbyPage.stopwatch => Icons.timer_outlined,
        StandbyPage.pomodoro => Icons.self_improvement_rounded,
        StandbyPage.scenery => Icons.landscape_rounded,
      };
}

/// Pages to show on this platform, in order. The web build leads with the
/// info view; "Now playing" needs a media backend.
List<StandbyPage> orderedPages(Settings s, {required bool mediaSupported}) {
  var pages = s.pages.where((p) => mediaSupported || p != StandbyPage.nowPlaying).toList();
  if (pages.isEmpty) pages = [StandbyPage.clock];
  if (kIsWeb) {
    pages = [...pages.where((p) => p == StandbyPage.info), ...pages.where((p) => p != StandbyPage.info)];
  }
  return pages;
}

/// The tool pages, in the order they sit in their vertical stack.
const toolStack = [StandbyPage.pomodoro, StandbyPage.timer, StandbyPage.stopwatch];

/// Groups [pages] into the slots of the horizontal pager. The enabled tool
/// pages share one slot, where the first of them would be, and are swiped
/// vertically inside it.
List<List<StandbyPage>> pageSlots(List<StandbyPage> pages) {
  final tools = [for (final p in toolStack) if (pages.contains(p)) p];
  return [
    for (final p in pages)
      if (!toolStack.contains(p)) [p] else if (p == pages.firstWhere(toolStack.contains)) tools,
  ];
}

String _slotLabel(List<StandbyPage> slot) => slot.length == 1 ? slot.single.label : 'Timers';

IconData _slotIcon(List<StandbyPage> slot) => slot.length == 1 ? slot.single.icon : Icons.av_timer_rounded;

/// The always-on display: swipe horizontally between pages, tap to reveal
/// the page bar and settings button.
class StandbyScreen extends StatefulWidget {
  const StandbyScreen({super.key});

  @override
  State<StandbyScreen> createState() => _StandbyScreenState();
}

class _StandbyScreenState extends State<StandbyScreen> with WidgetsBindingObserver {
  final _pages = PageController();
  /// The slot shown in the horizontal pager, and the page shown inside the
  /// tool stack.
  int _index = 0;
  int _stackIndex = 0;
  bool _chromeVisible = true;
  Timer? _hideTimer;
  bool? _wakelockOn;
  TimerStatus? _lastTimerStatus;
  List<List<StandbyPage>> _slots = const [];
  CountdownService? _countdown;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _scheduleHide();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final countdown = AppScope.of(context).countdown;
    if (countdown != _countdown) {
      _countdown?.removeListener(_onTimer);
      _countdown = countdown..addListener(_onTimer);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdown?.removeListener(_onTimer);
    _hideTimer?.cancel();
    _pages.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// Bring the timer forward when it rings, like StandBy's live activities.
  void _onTimer() {
    final status = _countdown!.status;
    if (status == TimerStatus.done && _lastTimerStatus != TimerStatus.done) {
      _goTo(StandbyPage.timer);
    }
    _lastTimerStatus = status;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The user may have just granted notification access in system settings.
    final scope = AppScope.of(context);
    scope.media.checkAccess();
    final fetched = scope.weather.report?.fetchedAt;
    if (fetched == null || DateTime.now().difference(fetched) > const Duration(minutes: 10)) {
      scope.weather.refresh();
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _wakelockOn = null; // re-apply, the OS drops it while backgrounded
  }

  void _syncWakelock(bool on) {
    if (_wakelockOn == on) return;
    _wakelockOn = on;
    WakelockPlus.toggle(enable: on).catchError((_) {});
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _chromeVisible = false);
    });
  }

  void _showChrome() {
    setState(() => _chromeVisible = true);
    _scheduleHide();
  }

  /// The page on screen, inside the tool stack if that is the slot shown.
  StandbyPage? get _current {
    final slot = _slots.elementAtOrNull(_index);
    return slot?[_stackIndex.clamp(0, slot.length - 1)];
  }

  void _goTo(StandbyPage page) {
    final i = _slots.indexWhere((slot) => slot.contains(page));
    if (i < 0) return;
    if (_slots[i].length > 1) setState(() => _stackIndex = _slots[i].indexOf(page));
    _goToSlot(i);
  }

  void _goToSlot(int i) {
    if (!_pages.hasClients) return;
    final motion = AppScope.of(context).settings.value.motion;
    if (motion && (i - _index).abs() <= 2) {
      _pages.animateToPage(i, duration: const Duration(milliseconds: 550), curve: Curves.easeInOutCubicEmphasized);
    } else {
      _pages.jumpToPage(i);
    }
    _showChrome();
  }

  Future<void> _openSettings() async {
    _hideTimer?.cancel();
    final current = _current;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const SettingsScreen(),
    ));
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    // Pages may have been switched on or off: stay on the same page if it
    // still exists.
    final scope = AppScope.of(context);
    final slots = pageSlots(orderedPages(scope.settings.value, mediaSupported: scope.media.supported));
    final i = current == null ? -1 : slots.indexWhere((slot) => slot.contains(current));
    if (i >= 0 && slots[i].length > 1) setState(() => _stackIndex = slots[i].indexOf(current!));
    if (_pages.hasClients) _pages.jumpToPage(i < 0 ? 0 : i);
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).settings;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = controller.value;
        _syncWakelock(s.keepScreenOn);
        final order = orderedPages(s, mediaSupported: AppScope.of(context).media.supported);
        _slots = pageSlots(order);
        if (_index >= _slots.length) _index = _slots.length - 1;
        final stack = _slots.firstWhere((slot) => slot.length > 1, orElse: () => const []);
        if (_stackIndex >= stack.length) _stackIndex = math.max(0, stack.length - 1);
        return Scaffold(
          backgroundColor: Colors.black,
          body: BurnInGuard(
            settings: s,
            child: Stack(fit: StackFit.expand, children: [
              RestBackground(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _showChrome,
                  child: PageView.builder(
                    controller: _pages,
                    itemCount: _slots.length,
                    onPageChanged: (i) {
                      setState(() => _index = i);
                      _showChrome();
                    },
                    itemBuilder: (context, i) => _PageTransitionFx(
                      controller: _pages,
                      index: i,
                      style: s.pageTransition,
                      child: _buildSlot(_slots[i], s),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: 1 - s.dim,
                  duration: const Duration(milliseconds: 300),
                  child: const ColoredBox(color: Colors.black),
                ),
              ),
              _LiveActivity(current: _current, pages: order, onTap: _goTo),
              _Chrome(
                visible: _chromeVisible,
                slots: _slots,
                index: _index,
                onSelect: _goToSlot,
                onSettings: _openSettings,
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildSlot(List<StandbyPage> slot, Settings s) {
    if (slot.length == 1) return KeyedSubtree(key: ValueKey(slot.single), child: _buildPage(slot.single, s));
    return _PageStack(
      key: const ValueKey('tools'),
      pages: slot,
      index: _stackIndex,
      motion: s.motion,
      railVisible: _chromeVisible,
      onChanged: (i) {
        setState(() => _stackIndex = i);
        _showChrome();
      },
      builder: (page) => _buildPage(page, s),
    );
  }

  Widget _buildPage(StandbyPage page, Settings s) => switch (page) {
        StandbyPage.clock => ClockPage(settings: s),
        StandbyPage.info => InfoPage(settings: s),
        StandbyPage.calendar => const CalendarPage(),
        StandbyPage.weather => WeatherPage(settings: s),
        StandbyPage.nowPlaying => const NowPlayingPage(),
        StandbyPage.links => LinksPage(settings: s),
        StandbyPage.timer => const TimerPage(),
        StandbyPage.stopwatch => const StopwatchPage(),
        StandbyPage.pomodoro => const PomodoroPage(),
        StandbyPage.scenery => SceneryPage(settings: s),
      };
}

extension PageTransitionX on PageTransition {
  String get label => switch (this) {
        PageTransition.slide => 'Slide',
        PageTransition.fade => 'Fade',
        PageTransition.zoom => 'Zoom',
        PageTransition.depth => 'Depth',
        PageTransition.cube => 'Cube',
        PageTransition.stack => 'Stack',
      };
}

/// Applies the chosen transition to one page of the swipeable [PageView],
/// from its offset `o` (0 = centred, ±1 = one page away).
class _PageTransitionFx extends StatelessWidget {
  const _PageTransitionFx({required this.controller, required this.index, required this.style, required this.child});

  final PageController controller;
  final int index;
  final PageTransition style;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (style == PageTransition.slide) return child;
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: controller,
        child: child,
        builder: (context, child) {
          var page = index.toDouble();
          if (controller.hasClients && controller.position.haveDimensions) {
            page = controller.page ?? page;
          }
          final o = (page - index).clamp(-1.0, 1.0);
          final d = o.abs();
          if (d == 0) return child!;
          // Cancels the PageView's own slide, for transitions that stay put.
          final pin = Offset(o * box.maxWidth, 0);
          return switch (style) {
            PageTransition.fade => Transform.translate(
                offset: pin,
                child: Opacity(opacity: (1 - d).clamp(0.0, 1.0), child: child),
              ),
            PageTransition.zoom => Transform.translate(
                offset: pin,
                child: Opacity(
                  opacity: (1 - d).clamp(0.0, 1.0),
                  // Leaving pages grow past you; arriving ones grow into place.
                  child: Transform.scale(scale: o > 0 ? 1 + d * 0.25 : 1 - d * 0.25, child: child),
                ),
              ),
            PageTransition.depth => Opacity(
                opacity: (1 - d * 0.7).clamp(0.0, 1.0),
                child: Transform(
                  alignment: o > 0 ? Alignment.centerRight : Alignment.centerLeft,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateY(o * 0.45)
                    ..scaleByDouble(1 - d * 0.12, 1 - d * 0.12, 1, 1),
                  child: child,
                ),
              ),
            PageTransition.cube => Transform(
                alignment: o > 0 ? Alignment.centerRight : Alignment.centerLeft,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0009)
                  ..rotateY(o * math.pi / 2),
                child: Opacity(opacity: (1 - d * 0.5).clamp(0.0, 1.0), child: child),
              ),
            // The page underneath stays and sinks back; the next one slides over it.
            PageTransition.stack => o > 0
                ? Transform.translate(
                    offset: pin,
                    child: Opacity(
                      opacity: (1 - d * 0.8).clamp(0.0, 1.0),
                      child: Transform.scale(scale: 1 - d * 0.1, child: child),
                    ),
                  )
                : child!,
            PageTransition.slide => child!,
          };
        },
      ),
    );
  }
}

class _Chrome extends StatelessWidget {
  const _Chrome({
    required this.visible,
    required this.slots,
    required this.index,
    required this.onSelect,
    required this.onSettings,
  });

  final bool visible;
  final List<List<StandbyPage>> slots;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 0.03),
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          child: SafeArea(
            child: Stack(children: [
              Positioned(
                top: 12,
                right: 12,
                child: RestIconButton(icon: Icons.settings_rounded, onPressed: onSettings, tooltip: 'Settings'),
              ),
              if (slots.length > 1)
                Positioned(
                  bottom: 10,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: _Bar(
                        glass: glass,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          for (var i = 0; i < slots.length; i++)
                            Tooltip(
                              message: _slotLabel(slots[i]),
                              child: InkResponse(
                                onTap: () => onSelect(i),
                                radius: 26,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeOutCubic,
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  padding: EdgeInsets.symmetric(horizontal: i == index ? 16 : 10, vertical: 9),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(30),
                                    color: i == index
                                        ? (glass ? Colors.white.withValues(alpha: 0.22) : scheme.secondaryContainer)
                                        : Colors.transparent,
                                  ),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    Icon(
                                      _slotIcon(slots[i]),
                                      size: 22,
                                      color: i == index
                                          ? (glass ? Colors.white : scheme.onSecondaryContainer)
                                          : scheme.onSurfaceVariant,
                                    ),
                                    AnimatedSize(
                                      duration: const Duration(milliseconds: 300),
                                      curve: Curves.easeOutCubic,
                                      child: i == index
                                          ? Padding(
                                              padding: const EdgeInsets.only(left: 8),
                                              child: Text(
                                                _slotLabel(slots[i]),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  color: glass ? Colors.white : scheme.onSecondaryContainer,
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ]),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Pages that share one slot of the pager, swiped vertically. A rail on the
/// right shows where you are, with buttons above and below it that cycle up
/// and down without swiping.
class _PageStack extends StatefulWidget {
  const _PageStack({
    super.key,
    required this.pages,
    required this.index,
    required this.motion,
    required this.railVisible,
    required this.onChanged,
    required this.builder,
  });

  final List<StandbyPage> pages;
  final int index;
  final bool motion;
  final bool railVisible;
  final ValueChanged<int> onChanged;
  final Widget Function(StandbyPage page) builder;

  @override
  State<_PageStack> createState() => _PageStackState();
}

class _PageStackState extends State<_PageStack> {
  late final _controller = PageController(initialPage: widget.index);

  @override
  void didUpdateWidget(_PageStack old) {
    super.didUpdateWidget(old);
    // Follow a page chosen from outside, such as the timer ringing.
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

  /// Moves one page up or down, wrapping around at the ends.
  void _step(int delta) => _show((_shown + delta) % widget.pages.length);

  @override
  Widget build(BuildContext context) {
    final current = widget.index.clamp(0, widget.pages.length - 1);
    return Stack(fit: StackFit.expand, children: [
      PageView.builder(
        controller: _controller,
        scrollDirection: Axis.vertical,
        itemCount: widget.pages.length,
        onPageChanged: widget.onChanged,
        itemBuilder: (context, i) => Padding(
          // Room for the rail.
          padding: const EdgeInsets.only(right: 24),
          child: KeyedSubtree(key: ValueKey(widget.pages[i]), child: widget.builder(widget.pages[i])),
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
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  RestIconButton(
                    icon: Icons.keyboard_arrow_up_rounded,
                    size: 36,
                    tooltip: 'Up',
                    onPressed: () => _step(-1),
                  ),
                  const SizedBox(height: 10),
                  _StackDots(count: widget.pages.length, index: current),
                  const SizedBox(height: 10),
                  RestIconButton(
                    icon: Icons.keyboard_arrow_down_rounded,
                    size: 36,
                    tooltip: 'Down',
                    onPressed: () => _step(1),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Vertical page indicator: one dot per page, the current one stretched.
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
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(vertical: 3),
          width: 6,
          height: i == index ? 20 : 6,
          decoration: BoxDecoration(color: i == index ? on : off, borderRadius: BorderRadius.circular(3)),
        ),
    ]);
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.glass, required this.child});

  final bool glass;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.all(6);
    if (glass) return Glass(radius: 40, blur: 16, child: Padding(padding: padding, child: child));
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(40),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Small pill for whatever is running elsewhere (timer, Pomodoro,
/// stopwatch, music). Tap to jump to it.
class _LiveActivity extends StatelessWidget {
  const _LiveActivity({required this.current, required this.pages, required this.onTap});

  final StandbyPage? current;
  final List<StandbyPage> pages;
  final ValueChanged<StandbyPage> onTap;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return LiveBuilder(
      listenable: Listenable.merge([scope.countdown, scope.pomodoro, scope.stopwatch, scope.media, scope.clock]),
      active: () => false,
      builder: (context) {
        final now = DateTime.now();
        final items = <(StandbyPage, IconData, String, Color?)>[
          if (scope.countdown.status == TimerStatus.done)
            (StandbyPage.timer, Icons.alarm_rounded, 'Time’s up', scheme.error)
          else if (scope.countdown.running)
            (StandbyPage.timer, Icons.hourglass_bottom_rounded, formatDuration(scope.countdown.remaining(now)), null),
          if (scope.pomodoro.running)
            (StandbyPage.pomodoro, Icons.self_improvement_rounded,
                '${scope.pomodoro.phase.label} · ${formatDuration(scope.pomodoro.remaining(now))}', null),
          if (scope.stopwatch.running)
            (StandbyPage.stopwatch, Icons.timer_outlined, formatDuration(scope.stopwatch.elapsed), null),
          if (scope.media.nowPlaying case final np? when np.playing)
            (StandbyPage.nowPlaying, Icons.graphic_eq_rounded, np.artist.isEmpty ? np.title : '${np.title} · ${np.artist}', null),
        ]
            // Info has its own mini player.
            .where((e) => e.$1 != current && pages.contains(e.$1))
            .where((e) => !(e.$1 == StandbyPage.nowPlaying && current == StandbyPage.info))
            .toList();

        return SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 300),
                alignment: Alignment.topCenter,
                child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  for (final (page, icon, text, color) in items)
                    GestureDetector(
                      onTap: () => onTap(page),
                      child: _Bar(
                        glass: glass,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(icon, size: 18, color: color ?? (glass ? Colors.white : scheme.primary)),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: Text(
                                text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: color ?? scheme.onSurface,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
