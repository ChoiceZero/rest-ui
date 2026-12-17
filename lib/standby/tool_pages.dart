import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:flutter/scheduler.dart';

import '../app_scope.dart';
import '../services/media.dart';
import '../services/timers.dart';
import '../settings/settings.dart';
import '../ui/effects.dart';
import '../ui/photos.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import '../widgets/clocks.dart';
import '../widgets/common.dart';

String formatDuration(Duration d, {bool centis = false}) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  final base = h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  return centis ? '$base.${two((d.inMilliseconds % 1000) ~/ 10)}' : base;
}

/// Rebuilds every frame while [active] returns true, otherwise only when
/// [listenable] changes. [active] is re-read on every change, so starting
/// the underlying service starts the frames without a parent rebuild.
class LiveBuilder extends StatefulWidget {
  const LiveBuilder({super.key, required this.listenable, required this.active, required this.builder});

  final Listenable listenable;
  final ValueGetter<bool> active;
  final WidgetBuilder builder;

  @override
  State<LiveBuilder> createState() => _LiveBuilderState();
}

class _LiveBuilderState extends State<LiveBuilder> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));

  void _sync() {
    final active = widget.active();
    if (active && !_ticker.isActive) _ticker.start();
    if (!active && _ticker.isActive) _ticker.stop();
  }

  void _changed() {
    _sync();
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
    _sync();
  }

  @override
  void didUpdateWidget(LiveBuilder old) {
    super.didUpdateWidget(old);
    if (old.listenable != widget.listenable) {
      old.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Lays out a hero (ring, art) next to controls in landscape, stacked in
/// portrait.
class _HeroLayout extends StatelessWidget {
  const _HeroLayout({required this.hero, required this.side});

  final Widget hero;
  final Widget side;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 64),
        child: OrientationBuilder(builder: (context, o) {
          if (o == Orientation.landscape) {
            return Row(children: [
              Expanded(flex: 5, child: Center(child: hero)),
              const SizedBox(width: 24),
              Expanded(flex: 4, child: Center(child: _grow(side))),
            ]);
          }
          // The side gets 4/9 of the height, or more when its content needs it.
          return LayoutBuilder(
            builder: (context, box) => Column(children: [
              Expanded(child: Center(child: hero)),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: (box.maxHeight - 16) * 4 / 9),
                child: Center(child: _grow(side)),
              ),
            ]),
          );
        }),
      ),
    );
  }
}

/// Scales small controls up to fill their half, within reason.
Widget _grow(Widget side) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 440),
      child: SizedBox.expand(child: FittedBox(child: side)),
    );

/// Circular progress ring with a centred label.
class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.progress, required this.child, this.color, this.pulse = false});

  final double progress;
  final Widget child;
  final Color? color;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    final glass = RestTheme.of(context).glass;
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, box) => Stack(fit: StackFit.expand, children: [
          WavyProgress(
            value: progress,
            circular: true,
            thickness: box.maxWidth * 0.035,
            color: color ?? (glass ? Colors.white : scheme.primary),
            trackColor: glass ? Colors.white.withValues(alpha: 0.12) : scheme.secondaryContainer,
          ),
          Padding(
            padding: EdgeInsets.all(box.maxWidth * 0.14),
            child: Center(child: FittedBox(child: child)),
          ),
        ]),
      ),
    );
  }
}

TextStyle _bigTime(BuildContext context, {double size = 120}) => RestTheme.of(context).clockFont.copyWith(
      fontSize: size,
      height: 1,
      color: Theme.of(context).colorScheme.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

// ------------------------------------------------------------------ Timer

class TimerPage extends StatelessWidget {
  const TimerPage({super.key});

  static const _presets = [1, 3, 5, 10, 15, 25, 30, 45, 60];

  @override
  Widget build(BuildContext context) {
    final timer = AppScope.of(context).countdown;
    final scheme = Theme.of(context).colorScheme;
    return LiveBuilder(
      listenable: timer,
      active: () => timer.running,
      builder: (context) {
        final now = DateTime.now();
        final done = timer.status == TimerStatus.done;
        final remaining = timer.remaining(now);
        final hero = _Pulse(
          active: done,
          child: ProgressRing(
            progress: done ? 1 : 1 - timer.progress(now),
            color: done ? scheme.error : null,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(done ? 'Time’s up' : 'Timer',
                  style: TextStyle(fontSize: 28, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
              Text(formatDuration(done ? timer.total : remaining), style: _bigTime(context)),
            ]),
          ),
        );

        final Widget side;
        if (done) {
          side = Wrap(spacing: 16, runSpacing: 16, alignment: WrapAlignment.center, children: [
            RestButton(label: 'Dismiss', icon: Icons.notifications_off_rounded, onPressed: timer.dismiss),
            RestButton(label: '+1 min', icon: Icons.add_rounded, onPressed: timer.addMinute),
          ]);
        } else if (timer.status == TimerStatus.ready) {
          final minutes = timer.total.inMinutes;
          side = Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              RestIconButton(icon: Icons.remove_rounded, onPressed: () => timer.setMinutes(minutes - 1)),
              SizedBox(
                width: 120,
                child: Text('$minutes min',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              ),
              RestIconButton(icon: Icons.add_rounded, onPressed: () => timer.setMinutes(minutes + 1)),
            ]),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              for (final p in _presets)
                ChoiceChip(
                  label: Text('$p'),
                  selected: p == minutes,
                  onSelected: (_) => timer.setMinutes(p),
                ),
            ]),
            const SizedBox(height: 20),
            RestIconButton(icon: Icons.play_arrow_rounded, size: 76, emphasized: true, onPressed: timer.start, tooltip: 'Start'),
          ]);
        } else {
          side = Row(mainAxisSize: MainAxisSize.min, children: [
            RestIconButton(icon: Icons.replay_rounded, size: 56, onPressed: timer.reset, tooltip: 'Reset'),
            const SizedBox(width: 20),
            RestIconButton(
              icon: timer.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 84,
              emphasized: true,
              onPressed: timer.running ? timer.pause : timer.start,
              tooltip: timer.running ? 'Pause' : 'Resume',
            ),
            const SizedBox(width: 20),
            RestIconButton(icon: Icons.exposure_plus_1_rounded, size: 56, onPressed: timer.addMinute, tooltip: '+1 min'),
          ]);
        }
        return _HeroLayout(hero: hero, side: side);
      },
    );
  }
}

/// Gentle breathing scale for alerts.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_Pulse old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.active) _c.value = 0;
    if (!widget.active) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: Tween(begin: 1.0, end: 1.05).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
        child: widget.child,
      );
}

// ------------------------------------------------------------------ Stopwatch

class StopwatchPage extends StatelessWidget {
  const StopwatchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final sw = AppScope.of(context).stopwatch;
    final scheme = Theme.of(context).colorScheme;
    return LiveBuilder(
      listenable: sw,
      active: () => sw.running,
      builder: (context) {
        final elapsed = sw.elapsed;
        // One revolution per minute, like a sweep hand.
        final sweep = (elapsed.inMilliseconds % 60000) / 60000;
        final hero = ProgressRing(
          progress: sw.started ? sweep : 0,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Stopwatch',
                style: TextStyle(fontSize: 28, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
            Text(formatDuration(elapsed, centis: true), style: _bigTime(context, size: 100)),
          ]),
        );
        final laps = sw.laps;
        final side = Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            RestIconButton(
              icon: sw.running ? Icons.flag_rounded : Icons.replay_rounded,
              size: 60,
              onPressed: sw.running ? sw.lap : (sw.started ? sw.reset : null),
              tooltip: sw.running ? 'Lap' : 'Reset',
            ),
            const SizedBox(width: 24),
            RestIconButton(
              icon: sw.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 84,
              emphasized: true,
              onPressed: sw.toggle,
              tooltip: sw.running ? 'Stop' : 'Start',
            ),
          ]),
          if (laps.isNotEmpty) ...[
            const SizedBox(height: 20),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360, maxHeight: 180),
              child: RestPanel(
                radius: 24,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: laps.length,
                  itemBuilder: (context, i) {
                    final n = laps.length - i;
                    final split = laps[i] - (i + 1 < laps.length ? laps[i + 1] : Duration.zero);
                    final style = TextStyle(
                      fontSize: 16,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: scheme.onSurface,
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Text('Lap $n', style: style.copyWith(color: scheme.onSurfaceVariant)),
                        const Spacer(),
                        Text('+${formatDuration(split, centis: true)}', style: style),
                        const SizedBox(width: 16),
                        Text(formatDuration(laps[i], centis: true), style: style.copyWith(fontWeight: FontWeight.w700)),
                      ]),
                    );
                  },
                ),
              ),
            ),
          ],
        ]);
        return _HeroLayout(hero: hero, side: side);
      },
    );
  }
}

// ------------------------------------------------------------------ Pomodoro

class PomodoroPage extends StatelessWidget {
  const PomodoroPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pomo = AppScope.of(context).pomodoro;
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    return LiveBuilder(
      listenable: pomo,
      active: () => pomo.running,
      builder: (context) {
        final now = DateTime.now();
        final focus = pomo.phase == PomodoroPhase.focus;
        final color = focus
            ? (glass ? const Color(0xFFFF6B5E) : scheme.primary)
            : (glass ? const Color(0xFF5EE0A0) : scheme.tertiary);
        final hero = ProgressRing(
          progress: 1 - pomo.progress(now),
          color: color,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(focus ? Icons.psychology_rounded : Icons.local_cafe_rounded, color: color, size: 30),
              const SizedBox(width: 8),
              Text(pomo.phase.label, style: TextStyle(fontSize: 28, color: color, fontWeight: FontWeight.w700)),
            ]),
            Text(formatDuration(pomo.remaining(now)), style: _bigTime(context)),
            const SizedBox(height: 10),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < pomo.rounds; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < pomo.completed ? color : Colors.transparent,
                    border: Border.all(color: color, width: 2),
                  ),
                ),
            ]),
          ]),
        );
        final side = Row(mainAxisSize: MainAxisSize.min, children: [
          RestIconButton(icon: Icons.replay_rounded, size: 56, onPressed: pomo.reset, tooltip: 'Reset'),
          const SizedBox(width: 20),
          RestIconButton(
            icon: pomo.running ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 84,
            emphasized: true,
            onPressed: pomo.toggle,
            tooltip: pomo.running ? 'Pause' : 'Start',
          ),
          const SizedBox(width: 20),
          RestIconButton(icon: Icons.skip_next_rounded, size: 56, onPressed: pomo.skip, tooltip: 'Skip phase'),
        ]);
        return _HeroLayout(hero: hero, side: side);
      },
    );
  }
}

// ------------------------------------------------------------------ Now playing

/// Big controls for whatever is playing on the device.
class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final media = AppScope.of(context).media;
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        final np = media.nowPlaying;
        if (!media.supported) {
          return const _MediaMessage(
            icon: Icons.devices_other_rounded,
            title: 'Now playing isn’t available here',
            body: 'Browsers and macOS can’t see what other apps are playing. '
                'Use the Android, Windows or Linux app to show and control it.',
            showGetApp: true,
          );
        }
        if (!media.hasAccess && media.needsAccessGrant) {
          return _MediaMessage(
            icon: Icons.key_rounded,
            title: 'Allow notification access',
            body: 'Android only shares what other apps are playing with apps that have notification access.',
            action: RestButton(label: 'Grant access', icon: Icons.key_rounded, onPressed: media.openAccessSettings),
          );
        }
        if (np == null && media.playsFiles) {
          return _MediaMessage(
            icon: Icons.library_music_rounded,
            title: 'Play music from this device',
            body: 'Open audio files and control them here. The device’s media keys and '
                'system media controls work too.',
            action: RestButton(label: 'Open files', icon: Icons.folder_open_rounded, onPressed: media.openFiles),
          );
        }
        if (np == null) {
          return const _MediaMessage(
            icon: Icons.music_off_rounded,
            title: 'Nothing playing',
            body: 'Start music, a podcast or a video in any app and it will show up here.',
          );
        }
        return Stack(fit: StackFit.expand, children: [
          if (np.art != null) _ArtBackdrop(art: np.art!),
          _HeroLayout(
            hero: _BigArt(art: np.art, playing: np.playing),
            side: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _NowPlayingDetails(media: media, np: np),
            ),
          ),
        ]);
      },
    );
  }
}

class _NowPlayingDetails extends StatelessWidget {
  const _NowPlayingDetails({required this.media, required this.np});

  final MediaService media;
  final NowPlaying np;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(np.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: displayFont(weight: 750, size: 40).copyWith(height: 1.1)),
              const SizedBox(height: 8),
              Text(
                [np.artist, np.album].where((s) => s.isNotEmpty).join(' — '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 22, color: scheme.onSurfaceVariant),
              ),
            ]),
          ),
          const SizedBox(height: 24),
          _SeekBar(media: media, np: np),
          const SizedBox(height: 22),
          SizedBox(
            height: 84,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                flex: 2,
                child: _PillButton(icon: Icons.skip_previous_rounded, onPressed: media.previous, tooltip: 'Previous'),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: _PillButton(
                  icon: np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  emphasized: true,
                  // Squares up while playing, rounds out while paused.
                  radius: np.playing ? 28 : 42,
                  onPressed: media.toggle,
                  tooltip: np.playing ? 'Pause' : 'Play',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _PillButton(icon: Icons.skip_next_rounded, onPressed: media.next, tooltip: 'Next'),
              ),
            ]),
          ),
          if (media.playsFiles) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: 72,
              height: 56,
              child: _PillButton(icon: Icons.folder_open_rounded, radius: 28, onPressed: media.openFiles, tooltip: 'Open files'),
            ),
          ],
        ]),
      ),
    );
  }
}

/// A big rounded transport button, filling the space it's given.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.emphasized = false,
    this.radius = 30,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;
  final bool emphasized;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final fg = glass ? Colors.white : (emphasized ? scheme.onPrimary : scheme.onSecondaryContainer);
    return Tooltip(
      message: tooltip,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: radius),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutBack,
        builder: (context, r, _) {
          final ink = Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(r),
              onTap: onPressed,
              child: Center(child: Icon(icon, size: emphasized ? 44 : 36, color: fg)),
            ),
          );
          if (glass) {
            return Glass(radius: r, blur: 14, tint: emphasized ? Colors.white.withValues(alpha: 0.6) : null, child: ink);
          }
          return DecoratedBox(
            decoration: BoxDecoration(
              color: emphasized ? scheme.primary : scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(r),
            ),
            child: ink,
          );
        },
      ),
    );
  }
}

/// `m:ss`, or `h:mm:ss` past an hour, like a music player's clock.
String _trackTime(Duration d) {
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  if (d.inHours == 0) return '${d.inMinutes}:$s';
  return '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:$s';
}

/// Progress that follows playback and can be dragged to seek, with the
/// elapsed and total time either side of a pill naming the source app.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.media, required this.np});

  final MediaService media;
  final NowPlaying np;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    final np = widget.np;
    final total = np.durationMs;
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final label = TextStyle(fontSize: 17, color: scheme.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()]);
    final source = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: glass ? Colors.white.withValues(alpha: 0.12) : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (np.playing)
          SizedBox(width: 18, height: 14, child: FxTime(fps: 20, builder: (_, t) => CustomPaint(painter: _EqPainter(t))))
        else
          Icon(Icons.pause_rounded, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Flexible(
          child: Text(np.appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, color: scheme.onSurface, fontWeight: FontWeight.w500)),
        ),
      ]),
    );
    if (total <= 0) return Center(child: source);
    return LiveBuilder(
      listenable: widget.media,
      active: () => widget.np.playing && _dragMs == null,
      builder: (context) {
        final pos = _dragMs ?? np.positionAt(DateTime.now()).inMilliseconds.toDouble();
        return Column(children: [
          _WavySeek(
            value: pos.clamp(0, total.toDouble()) / total,
            playing: np.playing && _dragMs == null,
            color: glass ? Colors.white : null,
            onChanged: np.canSeek ? (v) => setState(() => _dragMs = v * total) : null,
            onChangeEnd: np.canSeek
                ? (v) {
                    widget.media.seek(Duration(milliseconds: (v * total).round()));
                    setState(() => _dragMs = null);
                  }
                : null,
          ),
          const SizedBox(height: 14),
          Row(children: [
            Text(_trackTime(Duration(milliseconds: pos.round())), style: label),
            const SizedBox(width: 12),
            Expanded(child: Center(child: source)),
            const SizedBox(width: 12),
            Text(_trackTime(Duration(milliseconds: total)), style: label),
          ]),
        ]);
      },
    );
  }
}

/// Material 3 Expressive wavy seek bar: the played part ripples while
/// music plays, with a bar-shaped handle; drag or tap to seek.
class _WavySeek extends StatelessWidget {
  const _WavySeek({required this.value, required this.playing, this.color, this.onChanged, this.onChangeEnd});

  final double value;
  final bool playing;
  final Color? color;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final motion = AppScope.of(context).settings.value.motion;
    return LayoutBuilder(builder: (context, box) {
      double at(Offset p) => (p.dx / box.maxWidth).clamp(0.0, 1.0);
      final bar = SizedBox(
        height: 44,
        child: Stack(children: [
          Positioned.fill(
            child: WavyProgress(
              value: value,
              moving: playing && motion,
              color: color,
              trackColor: glass ? Colors.white.withValues(alpha: 0.15) : null,
            ),
          ),
          if (onChanged != null)
            Positioned(
              left: (box.maxWidth - 6) * value,
              top: 2,
              bottom: 2,
              child: Container(
                width: 6,
                decoration: ShapeDecoration(shape: const StadiumBorder(), color: color ?? scheme.primary),
              ),
            ),
        ]),
      );
      if (onChanged == null) return bar;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (d) => onChanged!(at(d.localPosition)),
        onHorizontalDragEnd: (_) => onChangeEnd!(value),
        onTapUp: (d) => onChangeEnd!(at(d.localPosition)),
        child: bar,
      );
    });
  }
}

/// Album art, large, with a soft glow; a placeholder when there is none.
class _BigArt extends StatelessWidget {
  const _BigArt({required this.art, required this.playing});

  final Uint8List? art;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      aspectRatio: 1,
      child: AnimatedScale(
        // Shrinks a little while paused, like a record being lifted.
        scale: playing ? 1 : 0.9,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutBack,
        child: LayoutBuilder(builder: (context, box) {
          // Generous corners that keep their proportion at any size.
          final radius = BorderRadius.circular(box.maxWidth * 0.12);
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 40, offset: const Offset(0, 16))],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: art == null
                  ? ColoredBox(
                      color: scheme.surfaceContainerHigh,
                      child: FittedBox(child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Icon(Icons.album_rounded, color: scheme.onSurfaceVariant),
                      )),
                    )
                  : Image.memory(art!, fit: BoxFit.cover, gaplessPlayback: true),
            ),
          );
        }),
      ),
    );
  }
}

/// The artwork, hugely blurred and darkened, as the page's backdrop.
class _ArtBackdrop extends StatelessWidget {
  const _ArtBackdrop({required this.art});

  final Uint8List art;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60, tileMode: TileMode.decal),
          child: Image.memory(art, fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 200),
        ),
        ColoredBox(color: Colors.black.withValues(alpha: 0.55)),
      ]);
}

class _MediaMessage extends StatelessWidget {
  const _MediaMessage({required this.icon, required this.title, required this.body, this.action, this.showGetApp = false});

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  final bool showGetApp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 72),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 460,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 72, color: scheme.onSurfaceVariant),
                const SizedBox(height: 16),
                Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(body, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: scheme.onSurfaceVariant)),
                if (action != null) ...[const SizedBox(height: 22), action!],
                if (showGetApp) ...[
                  const SizedBox(height: 22),
                  RestButton(label: 'Get the app', icon: Icons.download_rounded, onPressed: openRepo),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _EqPainter extends CustomPainter {
  _EqPainter(this.t) : super(repaint: t);

  final ValueNotifier<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 4;
    final w = size.width / (bars * 2 - 1);
    final p = Paint()..color = Colors.white.withValues(alpha: 0.9);
    for (var i = 0; i < bars; i++) {
      final v = 0.25 +
          0.75 * ((math.sin(t.value * (3.1 + i * 0.7) + i * 1.9) + math.sin(t.value * (5.3 - i * 0.4) + i)) / 4 + 0.5);
      final h = size.height * v;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * i * 2, size.height - h, w, h), Radius.circular(w / 2)),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_EqPainter old) => false;
}

// ------------------------------------------------------------------ Scenery

/// A digital photo frame: the photo in a big rounded frame, slowly
/// drifting, next to a clock card. Stacked in portrait.
class SceneryPage extends StatelessWidget {
  const SceneryPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(48),
      child: Stack(fit: StackFit.expand, children: [
        PhotoScene(photoId: settings.scenePhoto, motion: settings.motion),
        Positioned(
          top: 16,
          right: 16,
          child: RestIconButton(
            icon: Icons.photo_library_rounded,
            size: 52,
            tooltip: 'Choose photo',
            onPressed: () => showPhotoPicker(context, scope.settings),
          ),
        ),
        Positioned(
          left: 16,
          bottom: 16,
          right: 16,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: TickBuilder(
              clock: scope.clock,
              builder: (context, now) => DecoratedBox(
                decoration: ShapeDecoration(shape: const StadiumBorder(), color: Colors.black.withValues(alpha: 0.45)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: PhotoCredit(photo: resolvePhoto(settings.scenePhoto, now, scope.photos.photos)),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
    final clock = RestPanel(
      radius: 48,
      padding: const EdgeInsets.all(28),
      child: SizedBox.expand(
        child: FittedBox(
          child: TickBuilder(
            clock: scope.clock,
            builder: (context, now) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              ShapeBadge(
                shape: const WavyShape.sunny(),
                size: 72,
                color: glass ? Colors.white.withValues(alpha: 0.16) : scheme.tertiaryContainer,
                child: Icon(Icons.photo_rounded, size: 34, color: glass ? Colors.white : scheme.onTertiaryContainer),
              ),
              const SizedBox(height: 18),
              RollingText(
                formatTime(now, use24h: settings.use24h),
                animate: settings.motion,
                style: RestTheme.of(context).clockFont.copyWith(
                      fontSize: 120,
                      height: 1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
              const SizedBox(height: 10),
              Text(DateFormat('EEEE').format(now), style: displayFont(weight: 700, size: 34, color: scheme.onSurface)),
              Text(DateFormat('d MMMM').format(now), style: TextStyle(fontSize: 24, color: scheme.onSurfaceVariant)),
            ]),
          ),
        ),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 76),
        child: OrientationBuilder(
          builder: (context, o) => o == Orientation.landscape
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 2, child: photo),
                  const SizedBox(width: 16),
                  Expanded(child: clock),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 2, child: photo),
                  const SizedBox(height: 16),
                  Expanded(child: clock),
                ]),
        ),
      ),
    );
  }
}

/// Grid of "Auto (time of day)", the bundled photos and the user's own,
/// with a tile to add more from the device.
Future<void> showPhotoPicker(BuildContext context, SettingsController controller) {
  final photos = AppScope.of(context).photos;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    builder: (context) => ListenableBuilder(
      listenable: Listenable.merge([controller, photos]),
      builder: (context, _) {
        final selected = controller.value.scenePhoto;
        final scheme = Theme.of(context).colorScheme;
        void pick(String? id) {
          controller.update((s) => s.copyWith(scenePhoto: () => id));
          Navigator.pop(context);
        }

        Future<void> add() async {
          final messenger = ScaffoldMessenger.maybeOf(context);
          try {
            final id = await photos.pick();
            if (id != null && context.mounted) pick(id);
          } catch (_) {
            messenger?.showSnackBar(const SnackBar(content: Text("Couldn't add that photo")));
          }
        }

        Future<void> remove(String id) async {
          if (selected == id) controller.update((s) => s.copyWith(scenePhoto: () => null));
          await photos.remove(id);
        }

        Widget tile({
          required bool active,
          required VoidCallback onTap,
          required Widget child,
          required String label,
          Widget? action,
        }) {
          return InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: [
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: active ? scheme.primary : Colors.transparent, width: 3),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          child,
                          if (action != null) Positioned(top: 4, right: 4, child: action),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ],
            ),
          );
        }

        Widget thumbnail(ScenePhoto p) => Image(
          image: ResizeImage(p.image, width: 400),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: Icon(Icons.broken_image_rounded, color: scheme.onSurfaceVariant),
          ),
        );

        return SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: GridView.extent(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            maxCrossAxisExtent: 220,
            childAspectRatio: 1.25,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              tile(
                active: selected == null,
                onTap: () => pick(null),
                label: 'Auto (time of day)',
                child: ColoredBox(
                  color: scheme.secondaryContainer,
                  child: Icon(Icons.schedule_rounded, size: 40, color: scheme.onSecondaryContainer),
                ),
              ),
              tile(
                active: false,
                onTap: add,
                label: 'Add from device',
                child: ColoredBox(
                  color: scheme.primaryContainer,
                  child: Icon(Icons.add_photo_alternate_rounded, size: 40, color: scheme.onPrimaryContainer),
                ),
              ),
              for (final p in photos.photos)
                tile(
                  active: selected == p.id,
                  onTap: () => pick(p.id),
                  label: p.title,
                  child: thumbnail(p),
                  action: IconButton.filledTonal(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Remove photo',
                    onPressed: () => remove(p.id),
                  ),
                ),
              for (final p in scenePhotos)
                tile(active: selected == p.id, onTap: () => pick(p.id), label: p.title, child: thumbnail(p)),
            ],
          ),
        );
      },
    ),
  );
}

/// Small live preview of a background effect, for settings.
class FxPreview extends StatelessWidget {
  const FxPreview({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 120,
          child: ColoredBox(
            color: Colors.black,
            child: FxLayer(fx: settings.backgroundFx, photoId: settings.scenePhoto, motion: settings.motion),
          ),
        ),
      );
}
