import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../settings/settings.dart';

/// An internet radio stream.
@immutable
class Station {
  const Station(this.id, this.name, this.genre, this.url, this.color);

  final String id;
  final String name;
  final String genre;
  final String url;
  final Color color;
}

/// Public, HTTPS, CORS-free streams that play in browsers and on devices.
const stations = <Station>[
  Station('rp-main', 'Radio Paradise', 'Eclectic', 'https://stream.radioparadise.com/aac-128', Color(0xFFE5A93B)),
  Station('rp-mellow', 'RP Mellow', 'Mellow mix', 'https://stream.radioparadise.com/mellow-128', Color(0xFF7FB7BE)),
  Station('rp-global', 'RP Global', 'World', 'https://stream.radioparadise.com/global-128', Color(0xFFD7735B)),
  Station('fip', 'FIP', 'Eclectic · Paris', 'https://icecast.radiofrance.fr/fip-hifi.aac', Color(0xFFE6007E)),
  Station('fip-groove', 'FIP Groove', 'Funk & soul', 'https://icecast.radiofrance.fr/fipgroove-hifi.aac', Color(0xFFF39200)),
  Station('fip-jazz', 'FIP Jazz', 'Jazz', 'https://icecast.radiofrance.fr/fipjazz-hifi.aac', Color(0xFF3AAA35)),
  Station('nightride', 'Nightride FM', 'Synthwave', 'https://stream.nightride.fm/nightride.mp3', Color(0xFFB04CFF)),
  Station('chillsynth', 'Chillsynth', 'Chill synth', 'https://stream.nightride.fm/chillsynth.mp3', Color(0xFF4C7DFF)),
];

enum PlayerStatus { idle, loading, playing, paused, error }

/// The built-in player: internet radio or a local audio file.
class PlayerService extends ChangeNotifier {
  PlayerService(this._settings) {
    _subs.add(_player.onPlayerStateChanged.listen((s) {
      status = switch (s) {
        PlayerState.playing => PlayerStatus.playing,
        PlayerState.paused => PlayerStatus.paused,
        PlayerState.completed || PlayerState.stopped => PlayerStatus.idle,
        PlayerState.disposed => PlayerStatus.idle,
      };
      _notify();
    }, onError: (Object _) => _fail()));
    _subs.add(_player.onPositionChanged.listen((p) {
      position = p;
      _notify();
    }, onError: (_) {}));
    _subs.add(_player.onDurationChanged.listen((d) {
      duration = d;
      _notify();
    }, onError: (_) {}));
    _player.setVolume(_settings.value.volume).catchError((_) {});
    final last = _settings.value.stationId;
    station = stations.where((s) => s.id == last).firstOrNull ?? stations.first;
  }

  final SettingsController _settings;
  final _player = AudioPlayer(playerId: 'rest-ui-player');
  final _subs = <StreamSubscription<Object?>>[];
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  PlayerStatus status = PlayerStatus.idle;

  /// Selected station; `null` while a local file is loaded.
  Station? station;
  String? fileName;
  Duration position = Duration.zero;
  Duration? duration;
  String? error;

  bool get playing => status == PlayerStatus.playing;
  bool get isFile => fileName != null;
  String get title => fileName ?? station?.name ?? '';
  String get subtitle => isFile ? 'Local file' : station?.genre ?? '';
  double get volume => _settings.value.volume;

  void _fail([String message = 'Couldn’t play this source']) {
    status = PlayerStatus.error;
    error = message;
    _notify();
  }

  Future<void> playStation(Station s) async {
    station = s;
    fileName = null;
    duration = null;
    position = Duration.zero;
    _settings.update((x) => x.copyWith(stationId: () => s.id));
    await _start(UrlSource(s.url));
  }

  Future<void> pickFile() async {
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(type: FileType.audio);
    } catch (_) {
      return _fail('File picker unavailable');
    }
    if (files.isEmpty) return;
    final file = files.first;
    fileName = file.name;
    station = null;
    duration = null;
    position = Duration.zero;
    Source source;
    if (file.path != null) {
      source = DeviceFileSource(file.path!);
    } else if (kIsWeb) {
      // Blob or data URL that the browser's audio element plays directly.
      source = UrlSource(file.uri.toString());
    } else {
      source = BytesSource(await file.xFile.readAsBytes());
    }
    await _start(source);
  }

  Future<void> _start(Source source) async {
    status = PlayerStatus.loading;
    error = null;
    _notify();
    try {
      await _player.stop();
      await _player.setReleaseMode(isFile ? ReleaseMode.loop : ReleaseMode.stop);
      await _player.play(source, volume: volume);
    } catch (_) {
      _fail();
    }
  }

  Future<void> toggle() async {
    try {
      if (playing) {
        await _player.pause();
      } else if (status == PlayerStatus.paused) {
        await _player.resume();
      } else if (station != null) {
        await playStation(station!);
      }
    } catch (_) {
      _fail();
    }
  }

  Future<void> seek(Duration to) => _player.seek(to).catchError((_) {});

  Future<void> skip(int delta) async {
    final i = station == null ? 0 : stations.indexOf(station!);
    await playStation(stations[(i + delta) % stations.length]);
  }

  void setVolume(double v) {
    _settings.update((s) => s.copyWith(volume: v));
    _player.setVolume(v).catchError((_) {});
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    super.dispose();
  }
}

/// Plays the alert chime for timers and Pomodoro.
class Chime {
  Chime(this._settings);

  final SettingsController _settings;
  AudioPlayer? _player;
  Timer? _stopLater;

  /// Rings [times] times (or until [stop]).
  Future<void> ring({int times = 1}) async {
    if (!_settings.value.sounds) return;
    try {
      final player = _player ??= AudioPlayer(playerId: 'rest-ui-chime');
      await player.stop();
      await player.setReleaseMode(times > 1 ? ReleaseMode.loop : ReleaseMode.stop);
      await player.play(AssetSource('sounds/chime.wav'), volume: 0.9);
      _stopLater?.cancel();
      if (times > 1) {
        _stopLater = Timer(Duration(milliseconds: 2200 * times), stop);
      }
    } catch (_) {
      // Audio can be blocked (e.g. browser autoplay rules); alerts stay visual.
    }
  }

  void stop() {
    _stopLater?.cancel();
    _player?.stop().catchError((_) {});
  }

  void dispose() {
    _stopLater?.cancel();
    _player?.dispose();
  }
}
