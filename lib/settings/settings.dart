import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Visual language for every surface in the app.
enum UiStyle { material, glass }

enum ClockFace { digital, analog }

enum TempUnit { celsius, fahrenheit }

/// Accent used when the platform has no dynamic (wallpaper) colours.
const accentSeeds = <int>[
  0xFF6750A4, // violet
  0xFF0B57D0, // blue
  0xFF146C2E, // green
  0xFFB3261E, // red
  0xFF8B5000, // amber
  0xFF006A6A, // teal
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

/// Immutable snapshot of every user preference.
@immutable
class Settings {
  const Settings({
    this.setupDone = false,
    this.uiStyle = UiStyle.material,
    this.useDynamicColor = true,
    this.accentSeed = 0xFF6750A4,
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
  });

  /// Onboarding has been completed at least once.
  final bool setupDone;
  final UiStyle uiStyle;

  /// Use Android 12+ wallpaper colours when available.
  final bool useDynamicColor;
  final int accentSeed;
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

  Settings copyWith({
    bool? setupDone,
    UiStyle? uiStyle,
    bool? useDynamicColor,
    int? accentSeed,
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
  }) {
    return Settings(
      setupDone: setupDone ?? this.setupDone,
      uiStyle: uiStyle ?? this.uiStyle,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      accentSeed: accentSeed ?? this.accentSeed,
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
    );
  }

  Map<String, Object?> toJson() => {
        'setupDone': setupDone,
        'uiStyle': uiStyle.name,
        'useDynamicColor': useDynamicColor,
        'accentSeed': accentSeed,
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
      };

  factory Settings.fromJson(Map<String, Object?> j) {
    const d = Settings();
    T pick<T>(String key, T fallback) {
      final v = j[key];
      return v is T ? v : fallback;
    }

    E pickEnum<E extends Enum>(String key, List<E> values, E fallback) {
      final v = j[key];
      return values.where((e) => e.name == v).firstOrNull ?? fallback;
    }

    return Settings(
      setupDone: pick('setupDone', d.setupDone),
      uiStyle: pickEnum('uiStyle', UiStyle.values, d.uiStyle),
      useDynamicColor: pick('useDynamicColor', d.useDynamicColor),
      accentSeed: pick('accentSeed', d.accentSeed),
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
    );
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
