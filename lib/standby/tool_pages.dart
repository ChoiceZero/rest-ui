import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app_scope.dart';
import '../services/audio.dart';
import '../services/timers.dart';
import '../settings/settings.dart';
import '../ui/effects.dart';
import '../ui/scenery.dart';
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

/// Rebuilds every frame (capped) while [active], otherwise only when
/// [listenable] changes.
class LiveBuilder extends StatefulWidget {
  const LiveBuilder({super.key, required this.listenable, required this.active, required this.builder});

  final Listenable listenable;
  final bool active;
  final WidgetBuilder builder;

  @override
  State<LiveBuilder> createState() => _LiveBuilderState();
}

class _LiveBuilderState extends State<LiveBuilder> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}));

  void _sync() {
    if (widget.active && !_ticker.isActive) _ticker.start();
    if (!widget.active && _ticker.isActive) _ticker.stop();
  }

  void _changed() => setState(() {});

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
              Expanded(flex: 4, child: Center(child: side)),
            ]);
          }
          return Column(children: [
            Expanded(flex: 5, child: Center(child: hero)),
            const SizedBox(height: 16),
            Expanded(flex: 4, child: Center(child: side)),
          ]);
        }),
      ),
    );
  }
}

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
      child: CustomPaint(
        painter: _RingPainter(
          progress: progress.clamp(0, 1),
          color: color ?? (glass ? Colors.white : scheme.primary),
          track: glass ? Colors.white.withValues(alpha: 0.12) : scheme.surfaceContainerHigh,
        ),
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Center(child: FittedBox(child: child)),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, required this.track});

  final double progress;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide * 0.045;
    final rect = (Offset.zero & size).deflate(stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    if (progress <= 0) return;
    final sweep = math.pi * 2 * progress;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, p..color = color);
    if (progress >= 1) return;
    // Glowing head.
    final a = -math.pi / 2 + sweep;
    final head = rect.center + Offset(math.cos(a), math.sin(a)) * rect.width / 2;
    canvas.drawCircle(
      head,
      stroke * 1.4,
      Paint()
        ..color = color.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 0.8),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color || old.track != track;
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
      active: timer.running,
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
      active: sw.running,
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
      active: pomo.running,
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

// ------------------------------------------------------------------ Player

class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final accent = player.station?.color ?? scheme.primary;
        final hero = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: RestPanel(
            tint: accent,
            padding: const EdgeInsets.all(24),
            child: Scaled(
              size: const Size(440, 340),
              child: Column(children: [
                Row(children: [
                  _CoverArt(color: accent, playing: player.playing, isFile: player.isFile),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CardLabel(player.isFile ? 'Local file' : 'Internet radio',
                          icon: player.isFile ? Icons.audio_file_rounded : Icons.radio_rounded),
                      const SizedBox(height: 6),
                      Text(player.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.1)),
                      Text(
                        switch (player.status) {
                          PlayerStatus.loading => 'Connecting…',
                          PlayerStatus.error => player.error ?? 'Error',
                          _ => player.subtitle,
                        },
                        style: TextStyle(
                          fontSize: 17,
                          color: player.status == PlayerStatus.error ? scheme.error : scheme.onSurfaceVariant,
                        ),
                      ),
                    ]),
                  ),
                ]),
                const Spacer(),
                if (player.isFile && (player.duration ?? Duration.zero) > Duration.zero)
                  Row(children: [
                    Text(formatDuration(player.position), style: const TextStyle(fontSize: 13)),
                    Expanded(
                      child: Slider(
                        value: player.position.inMilliseconds
                            .clamp(0, player.duration!.inMilliseconds)
                            .toDouble(),
                        max: player.duration!.inMilliseconds.toDouble(),
                        onChanged: (v) => player.seek(Duration(milliseconds: v.round())),
                      ),
                    ),
                    Text(formatDuration(player.duration!), style: const TextStyle(fontSize: 13)),
                  ]),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  RestIconButton(
                    icon: Icons.skip_previous_rounded,
                    size: 56,
                    onPressed: player.isFile ? null : () => player.skip(-1),
                    tooltip: 'Previous station',
                  ),
                  const SizedBox(width: 22),
                  RestIconButton(
                    icon: player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 76,
                    emphasized: true,
                    onPressed: player.toggle,
                    tooltip: player.playing ? 'Pause' : 'Play',
                  ),
                  const SizedBox(width: 22),
                  RestIconButton(
                    icon: Icons.skip_next_rounded,
                    size: 56,
                    onPressed: player.isFile ? null : () => player.skip(1),
                    tooltip: 'Next station',
                  ),
                ]),
                Row(children: [
                  const Icon(Icons.volume_down_rounded, size: 22),
                  Expanded(child: Slider(value: player.volume, onChanged: player.setVolume)),
                  const Icon(Icons.volume_up_rounded, size: 22),
                ]),
              ]),
            ),
          ),
        );

        final list = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: RestPanel(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final s in stations)
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: s.color.withValues(alpha: 0.25),
                      child: Icon(Icons.radio_rounded, color: s.color),
                    ),
                    title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(s.genre),
                    trailing: player.station == s && player.playing
                        ? Icon(Icons.graphic_eq_rounded, color: s.color)
                        : null,
                    selected: player.station == s,
                    onTap: () => player.playStation(s),
                  ),
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.folder_open_rounded)),
                  title: const Text('Open audio file…', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Play music from this device'),
                  onTap: player.pickFile,
                ),
              ],
            ),
          ),
        );
        return _HeroLayout(hero: hero, side: list);
      },
    );
  }
}

/// Station colour tile with dancing equaliser bars while playing.
class _CoverArt extends StatelessWidget {
  const _CoverArt({required this.color, required this.playing, required this.isFile});

  final Color color;
  final bool playing;
  final bool isFile;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      height: 130,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.55)!],
        ),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 30)],
      ),
      child: playing
          ? FxTime(
              fps: 24,
              builder: (context, t) => CustomPaint(painter: _EqPainter(t)),
            )
          : Icon(isFile ? Icons.music_note_rounded : Icons.radio_rounded, size: 56, color: Colors.white),
    );
  }
}

class _EqPainter extends CustomPainter {
  _EqPainter(this.t) : super(repaint: t);

  final ValueNotifier<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 5;
    final w = size.width / (bars * 2 + 1);
    final p = Paint()..color = Colors.white.withValues(alpha: 0.9);
    for (var i = 0; i < bars; i++) {
      final v = 0.25 +
          0.75 * ((math.sin(t.value * (3.1 + i * 0.7) + i * 1.9) + math.sin(t.value * (5.3 - i * 0.4) + i)) / 4 + 0.5);
      final h = size.height * 0.6 * v;
      final x = w * (1 + i * 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height * 0.8 - h, w, h), Radius.circular(w / 2)),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_EqPainter old) => false;
}

// ------------------------------------------------------------------ Scenery

class SceneryPage extends StatelessWidget {
  const SceneryPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    const shadow = [Shadow(color: Colors.black54, blurRadius: 24)];
    return Stack(fit: StackFit.expand, children: [
      AnimatedSwitcher(
        duration: Duration(milliseconds: settings.motion ? 900 : 0),
        // The default layout loosens constraints; scenes must fill the page.
        layoutBuilder: (current, previous) =>
            Stack(fit: StackFit.expand, children: [...previous, ?current]),
        child: RepaintBoundary(
          key: ValueKey(settings.scene),
          child: FxTime(
            builder: (context, t) => CustomPaint(
              size: Size.infinite,
              painter: ScenePainter(kind: settings.scene, time: t),
            ),
          ),
        ),
      ),
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 28, 36, 64),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TickBuilder(
              clock: scope.clock,
              builder: (context, now) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RollingText(
                  formatTime(now, use24h: settings.use24h),
                  animate: settings.motion,
                  style: RestTheme.of(context).clockFont.copyWith(
                        fontSize: 96,
                        height: 1,
                        color: Colors.white,
                        shadows: shadow,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                Text(formatDate(now),
                    style: const TextStyle(fontSize: 22, color: Colors.white, fontWeight: FontWeight.w600, shadows: shadow)),
                ]),
              ),
            ),
            const Spacer(),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final k in SceneKind.values)
                RestIconButton(
                  icon: k.icon,
                  size: 46,
                  emphasized: k == settings.scene,
                  tooltip: k.label,
                  onPressed: () => scope.settings.update((s) => s.copyWith(scene: k)),
                ),
            ]),
          ]),
        ),
      ),
    ]);
  }
}

/// Reusable preview of an effect for settings.
class FxPreview extends StatelessWidget {
  const FxPreview({super.key, required this.fx, required this.scene});

  final BackgroundFx fx;
  final SceneKind scene;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 120,
          child: ColoredBox(color: Colors.black, child: FxLayer(fx: fx, scene: scene)),
        ),
      );
}
