import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Visual language for every surface in the app.
enum UiStyle { material, glass }

/// Looks of the clock page, in the order they are swiped through.
enum ClockFace { digital, bold, layered, flip, blocks, dots, words, colorBlock, codeRain, gauge }

/// Where the accent colour comes from.
enum ColorSource { accent, albumArt, photo }

enum TempUnit { celsius, fahrenheit }

/// Animated layer drawn behind every page.
enum BackgroundFx { off, dotWaves, dotRipples, dotTerrain, matrix, photo, albumArt }

/// How one standby page hands over to the next while swiping.
enum PageTransition { slide, fade, zoom, depth, cube, stack }

/// Swipeable standby pages, in display order.
enum StandbyPage { clock, info, calendar, tasks, weather, nowPlaying, links, timer, stopwatch, pomodoro, breathe, scenery }

/// Names used by earlier versions, mapped to their replacements.
const _legacyFx = {'waves': 'dotWaves', 'particles': 'dotRipples', 'aurora': 'dotTerrain', 'scenery': 'photo'};
// The calendar took the widgets page's place.
const _legacyPages = {'player': 'nowPlaying', 'widgets': 'calendar'};
// Every page that existed before settings recorded `knownPages`.
const _pagesBeforeKnown = {'clock', 'info', 'calendar', 'nowPlaying', 'links', 'timer', 'stopwatch', 'pomodoro', 'scenery'};

/// Accent used when the platform has no dynamic (wallpaper) colours.
const accentSeeds = <int>[
  0xFF6750A4, // violet
  0xFF0B57D0, // blue
  0xFF146C2E, // green
  0xFFB3261E, // red
  0xFF8B5000, // amber
  0xFF006A6A, // teal
  0xFF9C4146, // rose
  0xFF4355B9, // indigo
  0xFF4C6700, // lime
  0xFF8E4E00, // orange
];

/// A manually chosen weather location.
@immutable
class Place {
  const Place({required this.name, required this.latitude, required this.longitude});

  final String name;
  final double latitude;
  final double longitude;

  Map<String, Object> toJson() => {'name': name, 'lat': latitude, 'lon': longitude};

  static Place? fromJson(Object? json) {
    if (json is! Map) return null;
    final lat = json['lat'], lon = json['lon'], name = json['name'];
    if (lat is! num || lon is! num || name is! String) return null;
    return Place(name: name, latitude: lat.toDouble(), longitude: lon.toDouble());
  }
}

/// A website on the favorite links page.
@immutable
class FavoriteLink {
  const FavoriteLink({required this.name, required this.url});

  final String name;

  /// Always an absolute http(s) URL; see [normalizeUrl].
  final String url;

  Map<String, Object> toJson() => {'name': name, 'url': url};

  static FavoriteLink? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'], url = json['url'];
    if (name is! String || url is! String) return null;
    final normalized = normalizeUrl(url);
    return normalized == null ? null : FavoriteLink(name: name, url: normalized);
  }

  @override
  bool operator ==(Object other) => other is FavoriteLink && other.name == name && other.url == url;

  @override
  int get hashCode => Object.hash(name, url);
}

/// A to-do on the tasks page.
@immutable
class TaskItem {
  const TaskItem({required this.title, this.done = false});

  final String title;
  final bool done;

  Map<String, Object> toJson() => {'title': title, 'done': done};

  static TaskItem? fromJson(Object? json) {
    if (json is! Map || json['title'] is! String) return null;
    return TaskItem(title: json['title'] as String, done: json['done'] == true);
  }

  @override
  bool operator ==(Object other) => other is TaskItem && other.title == title && other.done == done;

  @override
  int get hashCode => Object.hash(title, done);
}

/// Turns what someone typed ("example.com/news") into an absolute http(s)
/// URL, or `null` if it can't be one.
String? normalizeUrl(String input) {
  final text = input.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || !uri.host.contains('.')) return null;
  return uri.toString();
}

/// Immutable snapshot of every user preference.
@immutable
class Settings {
  const Settings({
    this.setupDone = false,
    this.uiStyle = UiStyle.material,
    this.useDynamicColor = true,
    this.accentSeed = 0xFF6750A4,
    this.colorSource = ColorSource.accent,
    this.clockFace = ClockFace.digital,
    this.use24h = true,
    this.showSeconds = false,
    this.dim = 1.0,
    this.keepScreenOn = true,
    this.tempUnit = TempUnit.celsius,
    this.place,
    this.checkerEnabled = false,
    this.checkerCell = 1,
    this.invertMinutes = 5,
    this.pixelShift = true,
    this.backgroundFx = BackgroundFx.dotWaves,
    this.pageTransition = PageTransition.depth,
    this.motion = true,
    this.pages = StandbyPage.values,
    this.scenePhoto,
    this.sounds = true,
    this.timerMinutes = 5,
    this.pomodoroFocus = 25,
    this.pomodoroShort = 5,
    this.pomodoroLong = 15,
    this.pomodoroRounds = 4,
    this.pomodoroAutoStart = true,
    this.links = const [],
    this.calendarFeeds = const [],
    this.tasks = const [],
    this.calendarProxy,
  });

  /// Onboarding has been completed at least once.
  final bool setupDone;
  final UiStyle uiStyle;

  /// Use Android 12+ wallpaper colours when available.
  final bool useDynamicColor;
  final int accentSeed;

  /// Take the accent from the album cover or the landscape photo instead.
  /// Falls back to the usual accent when there is no such picture.
  final ColorSource colorSource;
  final ClockFace clockFace;
  final bool use24h;
  final bool showSeconds;

  /// Content brightness, 0.2–1.0. Lower values reduce OLED wear.
  final double dim;
  final bool keepScreenOn;
  final TempUnit tempUnit;

  /// Manual weather location; `null` means use device location.
  final Place? place;

  /// OLED burn-in protection: switch off pixels in a fine checker pattern.
  final bool checkerEnabled;

  /// Size of one checker cell in physical pixels (1–3).
  final int checkerCell;

  /// Minutes between swapping which pixels are switched off.
  final int invertMinutes;

  /// Slowly orbit all content by a few pixels.
  final bool pixelShift;

  final BackgroundFx backgroundFx;
  final PageTransition pageTransition;

  /// Animated clock digits and page transitions.
  final bool motion;

  /// Enabled pages, always in [StandbyPage] order and never empty.
  final List<StandbyPage> pages;
  /// Scenery photo id; `null` picks one to suit the time of day.
  final String? scenePhoto;

  /// Chimes for timers and Pomodoro.
  final bool sounds;
  final int timerMinutes;
  final int pomodoroFocus;
  final int pomodoroShort;
  final int pomodoroLong;

  /// Focus sessions before a long break.
  final int pomodoroRounds;
  final bool pomodoroAutoStart;

  /// Websites on the favorite links page, in the order they were added.
  final List<FavoriteLink> links;

  /// iCalendar (.ics) links whose events and to-dos the app shows.
  final List<String> calendarFeeds;

  /// To-dos on the tasks page, in the order they were added.
  final List<TaskItem> tasks;

  /// The web version's calendar proxy, which fetches calendar links the
  /// browser may not read itself; `null` for none.
  final String? calendarProxy;

  Settings copyWith({
    bool? setupDone,
    UiStyle? uiStyle,
    bool? useDynamicColor,
    int? accentSeed,
    ColorSource? colorSource,
    ClockFace? clockFace,
    bool? use24h,
    bool? showSeconds,
    double? dim,
    bool? keepScreenOn,
    TempUnit? tempUnit,
    Place? Function()? place,
    bool? checkerEnabled,
    int? checkerCell,
    int? invertMinutes,
    bool? pixelShift,
    BackgroundFx? backgroundFx,
    PageTransition? pageTransition,
    bool? motion,
    List<StandbyPage>? pages,
    String? Function()? scenePhoto,
    bool? sounds,
    int? timerMinutes,
    int? pomodoroFocus,
    int? pomodoroShort,
    int? pomodoroLong,
    int? pomodoroRounds,
    bool? pomodoroAutoStart,
    List<FavoriteLink>? links,
    List<String>? calendarFeeds,
    List<TaskItem>? tasks,
    String? Function()? calendarProxy,
  }) {
    return Settings(
      setupDone: setupDone ?? this.setupDone,
      uiStyle: uiStyle ?? this.uiStyle,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      accentSeed: accentSeed ?? this.accentSeed,
      colorSource: colorSource ?? this.colorSource,
      clockFace: clockFace ?? this.clockFace,
      use24h: use24h ?? this.use24h,
      showSeconds: showSeconds ?? this.showSeconds,
      dim: dim ?? this.dim,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      tempUnit: tempUnit ?? this.tempUnit,
      place: place != null ? place() : this.place,
      checkerEnabled: checkerEnabled ?? this.checkerEnabled,
      checkerCell: checkerCell ?? this.checkerCell,
      invertMinutes: invertMinutes ?? this.invertMinutes,
      pixelShift: pixelShift ?? this.pixelShift,
      backgroundFx: backgroundFx ?? this.backgroundFx,
      pageTransition: pageTransition ?? this.pageTransition,
      motion: motion ?? this.motion,
      pages: pages == null ? this.pages : _normalizePages(pages),
      scenePhoto: scenePhoto != null ? scenePhoto() : this.scenePhoto,
      sounds: sounds ?? this.sounds,
      timerMinutes: timerMinutes ?? this.timerMinutes,
      pomodoroFocus: pomodoroFocus ?? this.pomodoroFocus,
      pomodoroShort: pomodoroShort ?? this.pomodoroShort,
      pomodoroLong: pomodoroLong ?? this.pomodoroLong,
      pomodoroRounds: pomodoroRounds ?? this.pomodoroRounds,
      pomodoroAutoStart: pomodoroAutoStart ?? this.pomodoroAutoStart,
      links: links == null ? this.links : List.unmodifiable(links),
      calendarFeeds: calendarFeeds == null ? this.calendarFeeds : List.unmodifiable(calendarFeeds),
      tasks: tasks == null ? this.tasks : List.unmodifiable(tasks),
      calendarProxy: calendarProxy != null ? calendarProxy() : this.calendarProxy,
    );
  }

  Map<String, Object?> toJson() => {
        'setupDone': setupDone,
        'uiStyle': uiStyle.name,
        'useDynamicColor': useDynamicColor,
        'accentSeed': accentSeed,
        'colorSource': colorSource.name,
        'clockFace': clockFace.name,
        'use24h': use24h,
        'showSeconds': showSeconds,
        'dim': dim,
        'keepScreenOn': keepScreenOn,
        'tempUnit': tempUnit.name,
        'place': place?.toJson(),
        'checkerEnabled': checkerEnabled,
        'checkerCell': checkerCell,
        'invertMinutes': invertMinutes,
        'pixelShift': pixelShift,
        'backgroundFx': backgroundFx.name,
        'pageTransition': pageTransition.name,
        'motion': motion,
        'pages': [for (final p in pages) p.name],
        // Lets a later version switch on pages added after this save.
        'knownPages': [for (final p in StandbyPage.values) p.name],
        'scenePhoto': scenePhoto,
        'sounds': sounds,
        'timerMinutes': timerMinutes,
        'pomodoroFocus': pomodoroFocus,
        'pomodoroShort': pomodoroShort,
        'pomodoroLong': pomodoroLong,
        'pomodoroRounds': pomodoroRounds,
        'pomodoroAutoStart': pomodoroAutoStart,
        'links': [for (final l in links) l.toJson()],
        'calendarFeeds': calendarFeeds,
        'tasks': [for (final t in tasks) t.toJson()],
        'calendarProxy': calendarProxy,
      };

  factory Settings.fromJson(Map<String, Object?> j) {
    const d = Settings();
    T pick<T>(String key, T fallback) {
      final v = j[key];
      return v is T ? v : fallback;
    }

    E pickEnum<E extends Enum>(String key, List<E> values, E fallback) {
      final v = j[key];
      final name = key == 'backgroundFx' ? _legacyFx[v] ?? v : v;
      return values.where((e) => e.name == name).firstOrNull ?? fallback;
    }

    final Iterable<Object?> knownPages = j['knownPages'] is List ? j['knownPages'] as List : _pagesBeforeKnown;

    return Settings(
      setupDone: pick('setupDone', d.setupDone),
      uiStyle: pickEnum('uiStyle', UiStyle.values, d.uiStyle),
      useDynamicColor: pick('useDynamicColor', d.useDynamicColor),
      accentSeed: pick('accentSeed', d.accentSeed),
      colorSource: pickEnum('colorSource', ColorSource.values, d.colorSource),
      clockFace: pickEnum('clockFace', ClockFace.values, d.clockFace),
      use24h: pick('use24h', d.use24h),
      showSeconds: pick('showSeconds', d.showSeconds),
      dim: (pick<num>('dim', d.dim)).toDouble().clamp(0.2, 1.0),
      keepScreenOn: pick('keepScreenOn', d.keepScreenOn),
      tempUnit: pickEnum('tempUnit', TempUnit.values, d.tempUnit),
      place: Place.fromJson(j['place']),
      checkerEnabled: pick('checkerEnabled', d.checkerEnabled),
      checkerCell: pick('checkerCell', d.checkerCell).clamp(1, 3),
      invertMinutes: pick('invertMinutes', d.invertMinutes).clamp(1, 60),
      pixelShift: pick('pixelShift', d.pixelShift),
      backgroundFx: pickEnum('backgroundFx', BackgroundFx.values, d.backgroundFx),
      pageTransition: pickEnum('pageTransition', PageTransition.values, d.pageTransition),
      motion: pick('motion', d.motion),
      pages: _normalizePages([
        for (final name in (j['pages'] is List ? j['pages'] as List : StandbyPage.values.map((p) => p.name)))
          ...StandbyPage.values.where((p) => p.name == (_legacyPages[name] ?? name)),
        // Settings saved before the links page existed: switch it on.
        if (j['pages'] is List && j['links'] == null) StandbyPage.links,
        // Pages added since the save: switch them on.
        if (j['pages'] is List) ...StandbyPage.values.where((p) => !knownPages.contains(p.name)),
      ]),
      scenePhoto: j['scenePhoto'] as String?,
      sounds: pick('sounds', d.sounds),
      timerMinutes: pick('timerMinutes', d.timerMinutes).clamp(1, 180),
      pomodoroFocus: pick('pomodoroFocus', d.pomodoroFocus).clamp(1, 120),
      pomodoroShort: pick('pomodoroShort', d.pomodoroShort).clamp(1, 60),
      pomodoroLong: pick('pomodoroLong', d.pomodoroLong).clamp(1, 60),
      pomodoroRounds: pick('pomodoroRounds', d.pomodoroRounds).clamp(1, 12),
      pomodoroAutoStart: pick('pomodoroAutoStart', d.pomodoroAutoStart),
      links: List.unmodifiable([
        if (j['links'] is List)
          for (final l in j['links'] as List) ?FavoriteLink.fromJson(l),
      ]),
      calendarFeeds: List.unmodifiable([
        if (j['calendarFeeds'] is List)
          for (final f in j['calendarFeeds'] as List)
            if (f is String) f,
      ]),
      tasks: List.unmodifiable([
        if (j['tasks'] is List)
          for (final t in j['tasks'] as List) ?TaskItem.fromJson(t),
      ]),
      calendarProxy: j['calendarProxy'] is String ? normalizeUrl(j['calendarProxy'] as String) : null,
    );
  }

  /// Dedupes, restores canonical order, and never returns an empty list.
  static List<StandbyPage> _normalizePages(List<StandbyPage> pages) {
    final set = pages.toSet();
    final ordered = [for (final p in StandbyPage.values) if (set.contains(p)) p];
    return ordered.isEmpty ? const [StandbyPage.clock] : List.unmodifiable(ordered);
  }
}

/// Owns the current [Settings] and persists every change.
class SettingsController extends ChangeNotifier {
  SettingsController._(this._prefs, this._value);

  static const _key = 'settings.v1';

  final SharedPreferences _prefs;
  Settings _value;

  Settings get value => _value;

  static Future<SettingsController> load() async {
    final prefs = await SharedPreferences.getInstance();
    var settings = const Settings();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        settings = Settings.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
      } catch (_) {
        // Corrupt or outdated payload: start from defaults.
      }
    }
    return SettingsController._(prefs, settings);
  }

  void update(Settings Function(Settings s) change) {
    final next = change(_value);
    _value = next;
    notifyListeners();
    _prefs.setString(_key, jsonEncode(next.toJson()));
  }
}
