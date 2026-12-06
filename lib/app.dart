import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'settings/settings.dart';
import 'setup/setup_screen.dart';
import 'standby/standby_screen.dart';
import 'ui/photos.dart';
import 'ui/theme.dart';

/// Whether the platform supplied wallpaper-based colours.
class DynamicColorAvailability extends InheritedWidget {
  const DynamicColorAvailability({super.key, required this.available, required super.child});

  final bool available;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DynamicColorAvailability>()?.available ?? false;

  @override
  bool updateShouldNotify(DynamicColorAvailability old) => old.available != available;
}

class RestApp extends StatefulWidget {
  const RestApp({super.key});

  @override
  State<RestApp> createState() => _RestAppState();
}

class _RestAppState extends State<RestApp> {
  AppScope? _scope;

  /// Album cover bytes or photo id the [_artSeed] was taken from.
  Object? _seedSource;
  Color? _artSeed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_scope != null) return;
    final scope = _scope = AppScope.of(context);
    scope.media.addListener(_updateArtSeed);
    scope.settings.addListener(_updateArtSeed);
    // Auto photos change with the time of day.
    scope.clock.addListener(_updateArtSeed);
    _updateArtSeed();
  }

  @override
  void dispose() {
    _scope?.media.removeListener(_updateArtSeed);
    _scope?.settings.removeListener(_updateArtSeed);
    _scope?.clock.removeListener(_updateArtSeed);
    super.dispose();
  }

  /// Picks the accent out of the album cover or the landscape photo, when
  /// that's the chosen colour source.
  Future<void> _updateArtSeed() async {
    final scope = _scope!;
    final s = scope.settings.value;
    final cover = s.colorSource == ColorSource.albumArt ? scope.media.nowPlaying?.art : null;
    final photo = s.colorSource == ColorSource.photo
        ? resolvePhoto(s.scenePhoto, scope.clock.value, scope.photos.photos)
        : null;
    final Object? source = cover ?? photo?.id;
    if (source is String ? source == _seedSource : identical(source, _seedSource)) return;
    _seedSource = source;
    if (source == null) {
      setState(() => _artSeed = null);
      return;
    }
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(cover != null ? MemoryImage(cover) : photo!.image, width: 64, height: 64),
        brightness: Brightness.dark,
      );
      if (mounted && identical(source, _seedSource)) setState(() => _artSeed = scheme.primary);
    } on Object catch (_) {
      // Undecodable artwork: keep the usual accent.
    }
  }

  (Color, UiStyle, bool)? _themeKey;
  ThemeData? _theme;

  ThemeData _themeFor(Color seed, UiStyle style, bool translucent) {
    if (_themeKey != (seed, style, translucent)) {
      _themeKey = (seed, style, translucent);
      _theme = buildTheme(
        scheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        style: style,
        translucent: translucent,
      );
    }
    return _theme!;
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).settings;
    return DynamicColorBuilder(
      builder: (light, dark) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final s = settings.value;
          // Re-seed from the wallpaper primary so every M3 surface role exists.
          final seed = _artSeed ?? (s.useDynamicColor && dark != null ? dark.primary : Color(s.accentSeed));
          return DynamicColorAvailability(
            available: dark != null,
            child: MaterialApp(
              title: 'Rest UI',
              debugShowCheckedModeBanner: false,
              theme: _themeFor(seed, s.uiStyle, s.backgroundFx != BackgroundFx.off),
              themeMode: ThemeMode.dark,
              scrollBehavior: const _AllPointersScrollBehavior(),
              home: AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                child: s.setupDone
                    ? const StandbyScreen(key: ValueKey('standby'))
                    : const SetupScreen(key: ValueKey('setup')),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Lets mouse and trackpad drag the page views on the web build.
class _AllPointersScrollBehavior extends MaterialScrollBehavior {
  const _AllPointersScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}
