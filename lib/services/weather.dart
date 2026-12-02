import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../settings/settings.dart';

/// Weather conditions grouped from WMO weather codes.
enum Sky { clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, storm }

Sky skyFromCode(int code) => switch (code) {
      0 || 1 => Sky.clear,
      2 => Sky.partlyCloudy,
      3 => Sky.cloudy,
      45 || 48 => Sky.fog,
      51 || 53 || 55 || 56 || 57 => Sky.drizzle,
      61 || 63 || 65 || 66 || 67 || 80 || 81 || 82 => Sky.rain,
      71 || 73 || 75 || 77 || 85 || 86 => Sky.snow,
      95 || 96 || 99 => Sky.storm,
      _ => Sky.cloudy,
    };

extension SkyX on Sky {
  String get label => switch (this) {
        Sky.clear => 'Clear',
        Sky.partlyCloudy => 'Partly cloudy',
        Sky.cloudy => 'Cloudy',
        Sky.fog => 'Fog',
        Sky.drizzle => 'Drizzle',
        Sky.rain => 'Rain',
        Sky.snow => 'Snow',
        Sky.storm => 'Thunderstorm',
      };

  IconData icon({bool day = true}) => switch (this) {
        Sky.clear => day ? Icons.sunny : Icons.nightlight_round,
        Sky.partlyCloudy => day ? Icons.wb_cloudy : Icons.nights_stay,
        Sky.cloudy => Icons.cloud,
        Sky.fog => Icons.foggy,
        Sky.drizzle => Icons.grain,
        Sky.rain => Icons.water_drop,
        Sky.snow => Icons.ac_unit,
        Sky.storm => Icons.thunderstorm,
      };
}

extension TempUnitX on TempUnit {
  /// Converts a reading in Celsius, the unit the weather is fetched in.
  double of(double celsius) => this == TempUnit.celsius ? celsius : celsius * 9 / 5 + 32;

  String get letter => this == TempUnit.celsius ? 'C' : 'F';
}

class HourForecast {
  const HourForecast(this.time, this.temperature, this.sky, this.isDay);
  final DateTime time;
  final double temperature;
  final Sky sky;
  final bool isDay;
}

/// Temperatures are in Celsius; show them with [TempUnitX.of].
class WeatherReport {
  const WeatherReport({
    required this.placeName,
    required this.temperature,
    required this.apparent,
    required this.sky,
    required this.isDay,
    required this.high,
    required this.low,
    required this.hours,
    required this.fetchedAt,
  });

  final String placeName;
  final double temperature;
  final double apparent;
  final Sky sky;
  final bool isDay;
  final double high;
  final double low;
  final List<HourForecast> hours;
  final DateTime fetchedAt;
}

enum WeatherStatus { idle, loading, ready, needsLocation, error }

/// Fetches weather from Open-Meteo (no API key) and refreshes periodically.
class WeatherService extends ChangeNotifier {
  WeatherService(this._settings) {
    _settings.addListener(_onSettings);
    _lastKey = _settingsKey(_settings.value);
    _lastUnit = _settings.value.tempUnit;
    refresh();
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => refresh());
  }

  final SettingsController _settings;
  Timer? _timer;
  String _lastKey = '';
  late TempUnit _lastUnit;

  WeatherStatus status = WeatherStatus.idle;
  WeatherReport? report;
  String? error;

  String _settingsKey(Settings s) =>
      '${s.place?.latitude}|${s.place?.longitude}|${s.setupDone}';

  void _onSettings() {
    // The unit is only applied when drawing, so a change needs no new fetch,
    // and a reading can never show in a unit other than the one chosen.
    final unit = _settings.value.tempUnit;
    if (unit != _lastUnit) {
      _lastUnit = unit;
      notifyListeners();
    }
    final key = _settingsKey(_settings.value);
    if (key == _lastKey) return;
    _lastKey = key;
    refresh();
  }

  Future<void> refresh() async {
    final settings = _settings.value;
    if (report == null) {
      status = WeatherStatus.loading;
      notifyListeners();
    }
    try {
      final place = settings.place ?? await _devicePlace();
      if (place == null) {
        status = WeatherStatus.needsLocation;
        notifyListeners();
        return;
      }
      report = await _fetch(place);
      status = WeatherStatus.ready;
      error = null;
    } catch (e) {
      error = e.toString();
      if (report == null) status = WeatherStatus.error;
    }
    notifyListeners();
  }

  /// Asks for location permission if needed. Returns whether it was granted.
  static Future<bool> requestLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      return perm == LocationPermission.always || perm == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  Future<Place?> _devicePlace() async {
    final perm = await Geolocator.checkPermission();
    if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) {
      return null;
    }
    Position? pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      pos = await Geolocator.getLastKnownPosition();
    }
    if (pos == null) return null;
    final name = await _reverseGeocode(pos.latitude, pos.longitude);
    return Place(name: name ?? 'Current location', latitude: pos.latitude, longitude: pos.longitude);
  }

  Future<String?> _reverseGeocode(double lat, double lon) async {
    try {
      final uri = Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client', {
        'latitude': '$lat',
        'longitude': '$lon',
        'localityLanguage': 'en',
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final city = (j['city'] as String?)?.trim();
      final locality = (j['locality'] as String?)?.trim();
      if (city != null && city.isNotEmpty) return city;
      if (locality != null && locality.isNotEmpty) return locality;
    } catch (_) {}
    return null;
  }

  Future<WeatherReport> _fetch(Place place) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': place.latitude.toStringAsFixed(4),
      'longitude': place.longitude.toStringAsFixed(4),
      'current': 'temperature_2m,apparent_temperature,weather_code,is_day',
      'hourly': 'temperature_2m,weather_code,is_day',
      'daily': 'temperature_2m_max,temperature_2m_min',
      'temperature_unit': 'celsius',
      'timezone': 'auto',
      'forecast_days': '2',
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('Weather service returned ${res.statusCode}');
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final cur = j['current'] as Map<String, dynamic>;
    final daily = j['daily'] as Map<String, dynamic>;
    final hourly = j['hourly'] as Map<String, dynamic>;

    final times = (hourly['time'] as List).cast<String>();
    final temps = (hourly['temperature_2m'] as List);
    final codes = (hourly['weather_code'] as List);
    final days = (hourly['is_day'] as List);
    // Open-Meteo returns local times (timezone=auto) without an offset; compare
    // against the location's current local hour from the `current` block.
    final nowLocal = DateTime.parse(cur['time'] as String);
    final hours = <HourForecast>[];
    for (var i = 0; i < times.length && hours.length < 6; i++) {
      final t = DateTime.parse(times[i]);
      if (t.isBefore(DateTime(nowLocal.year, nowLocal.month, nowLocal.day, nowLocal.hour + 1))) {
        continue;
      }
      hours.add(HourForecast(
        t,
        (temps[i] as num).toDouble(),
        skyFromCode((codes[i] as num).toInt()),
        days[i] == 1,
      ));
    }

    return WeatherReport(
      placeName: place.name,
      temperature: (cur['temperature_2m'] as num).toDouble(),
      apparent: (cur['apparent_temperature'] as num).toDouble(),
      sky: skyFromCode((cur['weather_code'] as num).toInt()),
      isDay: cur['is_day'] == 1,
      high: ((daily['temperature_2m_max'] as List).first as num).toDouble(),
      low: ((daily['temperature_2m_min'] as List).first as num).toDouble(),
      hours: hours,
      fetchedAt: DateTime.now(),
    );
  }

  /// City search for the manual-location picker.
  static Future<List<Place>> searchPlaces(String query) async {
    if (query.trim().length < 2) return const [];
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': query.trim(),
      'count': '8',
      'language': 'en',
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return const [];
    final results = (jsonDecode(res.body) as Map<String, dynamic>)['results'] as List?;
    if (results == null) return const [];
    return [
      for (final r in results.cast<Map<String, dynamic>>())
        Place(
          name: [r['name'], r['admin1'], r['country']]
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .toSet()
              .join(', '),
          latitude: (r['latitude'] as num).toDouble(),
          longitude: (r['longitude'] as num).toDouble(),
        ),
    ];
  }

  @override
  void dispose() {
    _timer?.cancel();
    _settings.removeListener(_onSettings);
    super.dispose();
  }
}
