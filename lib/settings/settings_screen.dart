import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../app_scope.dart';
import '../widgets/clock_faces.dart';
import 'about_section.dart';
import 'controls.dart';
import 'settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.focusLocation = false});

  /// Open the location picker straight away.
  final bool focusLocation;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

const _jumpBarHeight = 56.0;

class _SettingsScreenState extends State<SettingsScreen> {
  final _scroll = ScrollController();

  /// The sections the chip row under the title jumps to.
  final _keys = {
    for (final name in ['Look', 'Motion', 'Pages', 'Clock', 'Display', 'Timers', 'Calendar', 'Weather', 'Music', 'About'])
      name: GlobalKey(),
  };

  /// Scrolls [name]'s section to just under the pinned title and chips.
  void _jump(String name) {
    final box = _keys[name]!.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !_scroll.hasClients) return;
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight + _jumpBarHeight + 8;
    final target = (_scroll.offset + box.localToGlobal(Offset.zero).dy - top)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 500), curve: Curves.easeInOutCubicEmphasized);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (widget.focusLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showLocationPicker(context, AppScope.of(context).settings);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).settings;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SettingsBackdrop(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final s = controller.value;
            return CustomScrollView(controller: _scroll, slivers: [
              SliverAppBar.large(
                title: const Text('Settings'),
                backgroundColor: settingsBarColor(context),
                surfaceTintColor: Colors.transparent,
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(_jumpBarHeight),
                  child: SizedBox(
                    height: _jumpBarHeight,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      // Lines the chips up with the centred sections on wide screens.
                      padding: EdgeInsets.symmetric(
                        horizontal: math.max(16, (MediaQuery.sizeOf(context).width - 720) / 2),
                        vertical: 8,
                      ),
                      children: [
                        for (final name in _keys.keys)
                          if (name != 'Music' || AppScope.of(context).media.supported)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(label: Text(name), onPressed: () => _jump(name)),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverSafeArea(
                top: false,
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(children: [
                          SettingsSection(key: _keys['Look'], title: 'Look', icon: Icons.palette_outlined, children: [
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: StylePicker(controller: controller),
                            ),
                            AccentControls(
                              controller: controller,
                              dynamicAvailable: DynamicColorAvailability.of(context),
                            ),
                          ]),
                          SettingsSection(
                            key: _keys['Motion'],
                            title: 'Background & motion',
                            icon: Icons.animation_rounded,
                            children: [BackgroundControls(controller: controller)],
                          ),
                          SettingsSection(key: _keys['Pages'], title: 'Pages', icon: Icons.view_carousel_outlined, children: [PagesControls(controller: controller)]),
                          SettingsSection(key: _keys['Clock'], title: 'Clock', icon: Icons.schedule_rounded, children: [
                            ListTile(
                              leading: const TileIcon(Icons.schedule_rounded),
                              title: const Text('Clock face'),
                              subtitle: const Text('Or swipe up and down on the clock page'),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                              child: Wrap(spacing: 8, runSpacing: 8, children: [
                                for (final face in ClockFace.values)
                                  ChoiceChip(
                                    avatar: Icon(face.icon, size: 18),
                                    label: Text(face.label),
                                    selected: s.clockFace == face,
                                    showCheckmark: false,
                                    onSelected: (_) => controller.update((s) => s.copyWith(clockFace: face)),
                                  ),
                              ]),
                            ),
                            SwitchListTile(
                              secondary: const TileIcon(Icons.access_time_rounded),
                              title: const Text('24-hour time'),
                              value: s.use24h,
                              onChanged: (v) => controller.update((s) => s.copyWith(use24h: v)),
                            ),
                            SwitchListTile(
                              secondary: const TileIcon(Icons.timer_outlined),
                              title: const Text('Show seconds'),
                              value: s.showSeconds,
                              onChanged: (v) => controller.update((s) => s.copyWith(showSeconds: v)),
                            ),
                          ]),
                          SettingsSection(key: _keys['Display'], title: 'Display', icon: Icons.brightness_6_outlined, children: [
                            ListTile(
                              leading: const TileIcon(Icons.brightness_medium_rounded),
                              title: const Text('Brightness'),
                              subtitle: Slider(
                                value: s.dim,
                                min: 0.2,
                                max: 1,
                                divisions: 8,
                                label: '${(s.dim * 100).round()}%',
                                onChanged: (v) => controller.update((s) => s.copyWith(dim: v)),
                              ),
                            ),
                            SwitchListTile(
                              secondary: const TileIcon(Icons.lightbulb_outline_rounded),
                              title: const Text('Keep screen on'),
                              value: s.keepScreenOn,
                              onChanged: (v) => controller.update((s) => s.copyWith(keepScreenOn: v)),
                            ),
                          ]),
                          SettingsSection(
                            title: 'OLED burn-in protection',
                            icon: Icons.shield_moon_outlined,
                            children: [BurnInControls(controller: controller)],
                          ),
                          SettingsSection(
                            key: _keys['Timers'],
                            title: 'Timer & Pomodoro',
                            icon: Icons.timer_outlined,
                            children: [TimerControls(controller: controller)],
                          ),
                          SettingsSection(
                            key: _keys['Calendar'],
                            title: 'Calendar & tasks',
                            icon: Icons.event_rounded,
                            children: [CalendarControls(controller: controller)],
                          ),
                          SettingsSection(key: _keys['Weather'], title: 'Weather', icon: Icons.wb_sunny_outlined, children: [
                            LocationTile(controller: controller),
                            ControlTile(
                              icon: Icons.thermostat_rounded,
                              title: 'Units',
                              control: Choice<TempUnit>(
                                value: s.tempUnit,
                                options: const {TempUnit.celsius: '°C', TempUnit.fahrenheit: '°F'},
                                onChanged: (v) => controller.update((s) => s.copyWith(tempUnit: v)),
                              ),
                            ),
                          ]),
                          if (AppScope.of(context).media.supported) SettingsSection(key: _keys['Music'], title: 'Music', icon: Icons.music_note_rounded, children: const [MusicAccessTile()]),
                          AboutSection(
                            key: _keys['About'],
                            onRunSetup: () {
                              Navigator.of(context).popUntil((r) => r.isFirst);
                              controller.update((s) => s.copyWith(setupDone: false));
                            },
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}
