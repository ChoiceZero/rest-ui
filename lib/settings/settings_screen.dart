import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../app_scope.dart';
import '../ui/surfaces.dart';
import '../widgets/clock_faces.dart';
import 'controls.dart';
import 'settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.focusLocation = false});

  /// Open the location picker straight away.
  final bool focusLocation;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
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
      body: RestBackground(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final s = controller.value;
            return CustomScrollView(slivers: [
              SliverAppBar.large(
                title: const Text('Settings'),
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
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
                          SettingsSection(title: 'Look', children: [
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
                            title: 'Background & motion',
                            children: [BackgroundControls(controller: controller)],
                          ),
                          SettingsSection(title: 'Pages', children: [PagesControls(controller: controller)]),
                          SettingsSection(title: 'Clock', children: [
                            ListTile(
                              leading: const Icon(Icons.schedule_rounded),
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
                              secondary: const Icon(Icons.access_time_rounded),
                              title: const Text('24-hour time'),
                              value: s.use24h,
                              onChanged: (v) => controller.update((s) => s.copyWith(use24h: v)),
                            ),
                            SwitchListTile(
                              secondary: const Icon(Icons.timer_outlined),
                              title: const Text('Show seconds'),
                              value: s.showSeconds,
                              onChanged: (v) => controller.update((s) => s.copyWith(showSeconds: v)),
                            ),
                          ]),
                          SettingsSection(title: 'Display', children: [
                            ListTile(
                              leading: const Icon(Icons.brightness_medium_rounded),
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
                              secondary: const Icon(Icons.lightbulb_outline_rounded),
                              title: const Text('Keep screen on'),
                              value: s.keepScreenOn,
                              onChanged: (v) => controller.update((s) => s.copyWith(keepScreenOn: v)),
                            ),
                          ]),
                          SettingsSection(
                            title: 'OLED burn-in protection',
                            children: [BurnInControls(controller: controller)],
                          ),
                          SettingsSection(
                            title: 'Timer & Pomodoro',
                            children: [TimerControls(controller: controller)],
                          ),
                          SettingsSection(title: 'Weather', children: [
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
                          if (AppScope.of(context).media.supported) const SettingsSection(title: 'Music', children: [MusicAccessTile()]),
                          SettingsSection(title: 'About', children: [
                            const ListTile(
                              leading: Icon(Icons.code_rounded),
                              title: Text('Source code'),
                              subtitle: Text(repoUrl),
                              onTap: openRepo,
                            ),
                            ListTile(
                              leading: const Icon(Icons.restart_alt_rounded),
                              title: const Text('Run setup again'),
                              onTap: () {
                                Navigator.of(context).popUntil((r) => r.isFirst);
                                controller.update((s) => s.copyWith(setupDone: false));
                              },
                            ),
                          ]),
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
