import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../settings/settings.dart';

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
