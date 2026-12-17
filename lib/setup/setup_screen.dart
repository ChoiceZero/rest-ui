import 'package:flutter/material.dart';

import '../app.dart';
import '../app_scope.dart';
import '../services/weather.dart';
import '../settings/controls.dart';
import '../settings/settings.dart';
import '../ui/expressive.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import '../widgets/clocks.dart';

/// First-run walkthrough: look, burn-in protection, weather and music.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _pages = PageController();
  int _step = 0;

  static const _steps = 4;

  void _go(int step) {
    if (step >= _steps) {
      AppScope.of(context).settings.update((s) => s.copyWith(setupDone: true));
      return;
    }
    setState(() => _step = step);
    _pages.animateToPage(step, duration: const Duration(milliseconds: 450), curve: Curves.easeInOutCubicEmphasized);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).settings;
    final media = AppScope.of(context).media;
    final music = media.supported;
    return Scaffold(
      backgroundColor: Colors.black,
      body: RestBackground(
        child: SafeArea(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: (_step + 1) / _steps),
                    duration: const Duration(milliseconds: 400),
                    builder: (context, v, _) => WavyProgress(value: v, thickness: 6),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _Step(
                      title: 'Rest UI',
                      subtitle: 'A calm, always-on display for your desk or nightstand. '
                          'Swipe between a big clock, a simple info view, a calendar'
                          '${music ? ' and your music' : ' and your links'}.',
                      child: SizedBox(height: 160, child: DigitalClock(settings: controller.value)),
                    ),
                    _Step(
                      title: 'Choose a look',
                      subtitle: 'You can switch any time in settings.',
                      child: Column(children: [
                        StylePicker(controller: controller),
                        const SizedBox(height: 8),
                        AccentControls(
                          controller: controller,
                          dynamicAvailable: DynamicColorAvailability.of(context),
                        ),
                        const SizedBox(height: 16),
                        RestPanel(
                          radius: 28,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: BackgroundControls(controller: controller),
                        ),
                      ]),
                    ),
                    _Step(
                      title: 'Protect your screen',
                      subtitle: 'OLED pixels that show the same thing for hours can burn in. '
                          'The checker mask switches off half the pixels and rotates which half; '
                          'pixel shift keeps edges moving.',
                      child: RestPanel(
                        radius: 28,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: BurnInControls(controller: controller),
                      ),
                    ),
                    _Step(
                      title: music ? 'Weather & music' : 'Weather',
                      subtitle: !music
                          ? 'Use your location or pick a city.'
                          : media.controlsOnly
                              ? 'Location powers the weather widget.'
                              : 'Location powers the weather widget. Notification access lets Rest UI '
                                  'show and control what’s playing.',
                      child: const _PermissionsStep(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Row(children: [
                  if (_step > 0) TextButton(onPressed: () => _go(_step - 1), child: const Text('Back')),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => _go(_step + 1),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                      backgroundColor: RestTheme.of(context).glass ? Colors.white : null,
                      foregroundColor: RestTheme.of(context).glass ? Colors.black : null,
                    ),
                    child: Text(_step == _steps - 1 ? 'Start' : 'Next'),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.subtitle, required this.child});

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text(subtitle,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 28),
            child,
          ]),
        ),
      ),
    );
  }
}

class _PermissionsStep extends StatefulWidget {
  const _PermissionsStep();

  @override
  State<_PermissionsStep> createState() => _PermissionsStepState();
}

class _PermissionsStepState extends State<_PermissionsStep> {
  bool? _locationGranted;

  Future<void> _requestLocation() async {
    final scope = AppScope.of(context);
    final ok = await WeatherService.requestLocation();
    if (!mounted) return;
    setState(() => _locationGranted = ok);
    if (ok) {
      scope.settings.update((s) => s.copyWith(place: () => null));
      scope.weather.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context).settings;
    final place = controller.value.place;
    return RestPanel(
      radius: 28,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(children: [
        ListTile(
          leading: const Icon(Icons.my_location_rounded),
          title: const Text('Use my location'),
          subtitle: Text(switch (_locationGranted) {
            true => place == null ? 'Granted' : 'Granted (a city is selected below)',
            false => 'Not granted — pick a city instead',
            null => 'Approximate location is enough',
          }),
          trailing: _locationGranted == true
              ? const Icon(Icons.check_circle_rounded)
              : FilledButton.tonal(onPressed: _requestLocation, child: const Text('Allow')),
        ),
        ListTile(
          leading: const Icon(Icons.search_rounded),
          title: const Text('Pick a city'),
          subtitle: Text(place?.name ?? 'Search by name'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showLocationPicker(context, controller),
        ),
        ControlTile(
          icon: Icons.thermostat_rounded,
          title: 'Units',
          control: Choice<TempUnit>(
            value: controller.value.tempUnit,
            options: const {TempUnit.celsius: '°C', TempUnit.fahrenheit: '°F'},
            onChanged: (v) => controller.update((s) => s.copyWith(tempUnit: v)),
          ),
        ),
        if (AppScope.of(context).media.supported) const MusicAccessTile(),
      ]),
    );
  }
}
