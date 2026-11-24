import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the active media session on the device is playing.
@immutable
class NowPlaying {
  const NowPlaying({
    required this.title,
    required this.artist,
    required this.appName,
    required this.playing,
    required this.positionMs,
    required this.durationMs,
    required this.speed,
    required this.updatedAt,
    this.art,
  });

  final String title;
  final String artist;
  final String appName;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final double speed;

  /// Wall-clock time [positionMs] was sampled at, for interpolation.
  final DateTime updatedAt;
  final Uint8List? art;

  /// Playback position extrapolated to [now].
  Duration positionAt(DateTime now) {
    var ms = positionMs;
    if (playing) ms += (now.difference(updatedAt).inMilliseconds * speed).round();
    if (durationMs > 0) ms = ms.clamp(0, durationMs);
    return Duration(milliseconds: ms);
  }

  static NowPlaying? fromMap(Object? raw) {
    if (raw is! Map) return null;
    return NowPlaying(
      title: (raw['title'] as String?) ?? '',
      artist: (raw['artist'] as String?) ?? '',
      appName: (raw['appName'] as String?) ?? '',
      playing: raw['playing'] == true,
      positionMs: (raw['position'] as num?)?.toInt() ?? 0,
      durationMs: (raw['duration'] as num?)?.toInt() ?? 0,
      speed: (raw['speed'] as num?)?.toDouble() ?? 1,
      updatedAt: DateTime.now(),
      art: raw['art'] as Uint8List?,
    );
  }
}

/// Reads and controls the device's active media session via a native
/// NotificationListenerService (needs "Notification access").
class MediaService extends ChangeNotifier {
  MediaService() {
    if (!supported) return;
    _sub = _events.receiveBroadcastStream().listen(_onEvent, onError: (_) {});
    checkAccess();
  }

  static const _method = MethodChannel('rest_ui/media');
  static const _events = EventChannel('rest_ui/media/events');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  StreamSubscription<dynamic>? _sub;
  bool hasAccess = false;
  NowPlaying? nowPlaying;

  void _onEvent(dynamic event) {
    if (event is! Map) return;
    hasAccess = event['access'] == true;
    nowPlaying = NowPlaying.fromMap(event['session']);
    notifyListeners();
  }

  Future<void> checkAccess() async {
    if (!supported) return;
    try {
      final access = await _method.invokeMethod<bool>('hasAccess') ?? false;
      if (access != hasAccess) {
        hasAccess = access;
        notifyListeners();
      }
      if (access) await _method.invokeMethod('refresh');
    } on Exception catch (_) {}
  }

  Future<void> openAccessSettings() => _call('openAccessSettings');
  Future<void> toggle() => _call('toggle');
  Future<void> next() => _call('next');
  Future<void> previous() => _call('previous');

  Future<void> _call(String method) async {
    if (!supported) return;
    try {
      await _method.invokeMethod(method);
    } on Exception catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
