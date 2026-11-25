import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/media.dart';
import '../services/weather.dart';
import '../settings/settings.dart';
import '../ui/theme.dart';
import '../widgets/cards.dart';
import '../widgets/clocks.dart';
import '../widgets/common.dart';

bool get _isAndroidApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Two side-by-side stacks of swipeable widgets, StandBy style.
class WidgetsPage extends StatelessWidget {
  const WidgetsPage({super.key, required this.settings, this.onSetLocation});

  final Settings settings;
  final VoidCallback? onSetLocation;

  @override
  Widget build(BuildContext context) {
    final clocks = [
      DigitalClockCard(settings: settings),
      AnalogClockCard(settings: settings),
    ];
    if (settings.clockFace == ClockFace.analog) clocks.setAll(0, clocks.reversed.toList());

    final info = <Widget>[
      WeatherCard(onSetLocation: onSetLocation),
      if (_isAndroidApp) const MusicCard(),
      if (_isAndroidApp) const BatteryCard(),
      const CalendarCard(),
      if (!_isAndroidApp) const GetAppCard(),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: OrientationBuilder(builder: (context, orientation) {
          final landscape = orientation == Orientation.landscape;
          final children = [
            Expanded(flex: landscape ? 5 : 1, child: SmartStack(motion: settings.motion, children: clocks)),
            const SizedBox(width: 16, height: 16),
            Expanded(
              flex: landscape ? 4 : 1,
              child: SmartStack(
                motion: settings.motion,
                // Music jumps to the front when something starts playing.
                focusIndex: _isAndroidApp ? 1 : null,
                focusWhen: _isAndroidApp ? AppScope.of(context).media : null,
                children: info,
              ),
            ),
          ];
          return landscape ? Row(children: children) : Column(children: children);
        }),
      ),
    );
  }
}

/// A vertically swipeable stack of cards with a small side indicator.
class SmartStack extends StatefulWidget {
  const SmartStack({super.key, required this.children, this.focusIndex, this.focusWhen, this.motion = true});

  final List<Widget> children;

  /// Cards shrink and fade as they scroll away.
  final bool motion;

  /// When [focusWhen] reports playback starting, scroll to this card.
  final int? focusIndex;
  final MediaService? focusWhen;

  @override
  State<SmartStack> createState() => _SmartStackState();
}

class _SmartStackState extends State<SmartStack> {
  final _controller = PageController();
  int _index = 0;
  bool _wasPlaying = false;

  @override
  void initState() {
    super.initState();
    widget.focusWhen?.addListener(_onMedia);
  }

  @override
  void didUpdateWidget(SmartStack old) {
    super.didUpdateWidget(old);
    if (old.focusWhen != widget.focusWhen) {
      old.focusWhen?.removeListener(_onMedia);
      widget.focusWhen?.addListener(_onMedia);
    }
  }

  void _onMedia() {
    final playing = widget.focusWhen?.nowPlaying?.playing ?? false;
    if (playing && !_wasPlaying && widget.focusIndex != null && _controller.hasClients) {
      _controller.animateToPage(widget.focusIndex!,
          duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubicEmphasized);
    }
    _wasPlaying = playing;
  }

  @override
  void dispose() {
    widget.focusWhen?.removeListener(_onMedia);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      PageView(
        controller: _controller,
        scrollDirection: Axis.vertical,
        onPageChanged: (i) => setState(() => _index = i),
        children: [
          for (var i = 0; i < widget.children.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: !widget.motion
                  ? widget.children[i]
                  : AnimatedBuilder(
                      animation: _controller,
                      child: widget.children[i],
                      builder: (context, child) {
                        var page = i.toDouble();
                        if (_controller.hasClients && _controller.position.haveDimensions) {
                          page = _controller.page ?? page;
                        }
                        final d = (page - i).abs().clamp(0.0, 1.0);
                        return Opacity(
                          opacity: 1 - d * 0.6,
                          child: Transform.scale(scale: 1 - d * 0.14, child: child),
                        );
                      },
                    ),
            ),
        ],
      ),
      if (widget.children.length > 1)
        Positioned(
          right: 6,
          top: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < widget.children.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  width: 5,
                  height: i == _index ? 16 : 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: i == _index ? 0.8 : 0.3),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ]),
          ),
        ),
    ]);
  }
}

/// One huge clock filling the screen.
class ClockPage extends StatelessWidget {
  const ClockPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: settings.clockFace == ClockFace.digital
            ? Center(child: DigitalClock(settings: settings))
            : OrientationBuilder(builder: (context, o) {
                final date = TickBuilder(
                  clock: AppScope.of(context).clock,
                  builder: (context, now) => Text(
                    formatDate(now),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                );
                final clock = Expanded(child: Center(child: AnalogClock(settings: settings)));
                return o == Orientation.landscape
                    ? Row(children: [clock, const SizedBox(width: 32), Expanded(child: Center(child: date))])
                    : Column(children: [clock, const SizedBox(height: 24), date]);
              }),
      ),
    );
  }
}

/// The simple info view: plain text, few lit pixels.
class InfoPage extends StatelessWidget {
  const InfoPage({super.key, required this.settings});

  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final rest = RestTheme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dimText = TextStyle(fontSize: 26, color: scheme.onSurfaceVariant, height: 1.4);

    final lines = <Widget>[
      ListenableBuilder(
        listenable: scope.weather,
        builder: (context, _) {
          final r = scope.weather.report;
          if (r == null) return const SizedBox.shrink();
          return _InfoLine(
            icon: r.sky.icon(day: r.isDay),
            text: '${r.temperature.round()}° ${r.sky.label} · H ${r.high.round()}° L ${r.low.round()}° · ${r.placeName}',
            style: dimText,
          );
        },
      ),
      if (_isAndroidApp)
        ListenableBuilder(
          listenable: scope.battery,
          builder: (context, _) {
            final b = scope.battery;
            if (b.level == null) return const SizedBox.shrink();
            return _InfoLine(
              icon: b.charging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
              text: '${b.level}%${b.charging ? ' · Charging' : ''}',
              style: dimText,
            );
          },
        ),
      if (_isAndroidApp)
        ListenableBuilder(
          listenable: scope.media,
          builder: (context, _) {
            final np = scope.media.nowPlaying;
            if (np == null) return const SizedBox.shrink();
            return _InfoLine(
              icon: np.playing ? Icons.graphic_eq_rounded : Icons.pause_rounded,
              text: np.artist.isEmpty ? np.title : '${np.title} — ${np.artist}',
              style: dimText,
            );
          },
        ),
      if (!_isAndroidApp)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextButton.icon(
            onPressed: openRepo,
            icon: const Icon(Icons.android_rounded),
            label: const Text('Get the Android app'),
            style: TextButton.styleFrom(
              foregroundColor: rest.glass ? Colors.white : scheme.primary,
              textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
    ];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: TickBuilder(
              clock: scope.clock,
              builder: (context, now) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatTime(now, use24h: settings.use24h),
                    style: rest.clockFont.copyWith(fontSize: 150, height: 1, letterSpacing: -3),
                  ),
                  Text(formatDate(now),
                      style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                  const SizedBox(height: 16),
                  ...lines,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, required this.style});

  final IconData icon;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: (style.fontSize ?? 20) * 1.1, color: style.color),
      const SizedBox(width: 12),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ]);
  }
}
