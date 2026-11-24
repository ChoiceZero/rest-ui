import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_scope.dart';
import '../burnin/burn_in.dart';
import '../settings/settings.dart';
import '../settings/settings_screen.dart';
import '../ui/surfaces.dart';
import 'pages.dart';

/// The always-on display: swipe horizontally between pages, tap to reveal
/// the settings button and page indicator.
class StandbyScreen extends StatefulWidget {
  const StandbyScreen({super.key});

  @override
  State<StandbyScreen> createState() => _StandbyScreenState();
}

class _StandbyScreenState extends State<StandbyScreen> with WidgetsBindingObserver {
  final _pages = PageController();
  int _page = 0;
  bool _chromeVisible = true;
  Timer? _hideTimer;
  bool? _wakelockOn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _scheduleHide();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _pages.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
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

  Future<void> _openSettings({bool focusLocation = false}) async {
    _hideTimer?.cancel();
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsScreen(focusLocation: focusLocation),
    ));
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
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
        final pages = _buildPages(s);
        return Scaffold(
          backgroundColor: Colors.black,
          body: BurnInGuard(
            settings: s,
            child: Stack(fit: StackFit.expand, children: [
              RestBackground(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _showChrome,
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (i) {
                      setState(() => _page = i);
                      _showChrome();
                    },
                    children: pages,
                  ),
                ),
              ),
              if (s.dim < 1)
                IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: 1 - s.dim))),
              _Chrome(
                visible: _chromeVisible,
                page: _page,
                count: pages.length,
                onSettings: _openSettings,
              ),
            ]),
          ),
        );
      },
    );
  }

  List<Widget> _buildPages(Settings s) {
    void setLocation() => _openSettings(focusLocation: true);
    final widgets = WidgetsPage(settings: s, onSetLocation: setLocation);
    final clock = ClockPage(settings: s);
    final info = InfoPage(settings: s);
    // The web build leads with the simple info view.
    return kIsWeb ? [info, widgets, clock] : [widgets, clock, info];
  }
}

class _Chrome extends StatelessWidget {
  const _Chrome({
    required this.visible,
    required this.page,
    required this.count,
    required this.onSettings,
  });

  final bool visible;
  final int page;
  final int count;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: SafeArea(
          child: Stack(children: [
            Positioned(
              top: 12,
              right: 12,
              child: RestIconButton(icon: Icons.settings_rounded, onPressed: onSettings, tooltip: 'Settings'),
            ),
            Positioned(
              bottom: 6,
              left: 0,
              right: 0,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < count; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == page ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: i == page ? 0.9 : 0.35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
