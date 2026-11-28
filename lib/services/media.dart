import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'local_player.dart';
import 'media_platform.dart';

/// What the device's active media session is playing.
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
    this.album = '',
    this.art,
    this.canSeek = false,
  });

  final String title;
  final String artist;
  final String album;
  final String appName;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final double speed;
  final bool canSeek;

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

  /// Parses the map sent by the native bridges. [previousArt] is reused when
  /// the bridge only sends an `artKey` for unchanged artwork.
  static NowPlaying? fromMap(Object? raw, {(String, Uint8List)? previousArt}) {
    if (raw is! Map) return null;
    var art = raw['art'] as Uint8List?;
    final artKey = raw['artKey'] as String?;
    if (art == null && artKey != null && previousArt?.$1 == artKey) art = previousArt!.$2;
    return NowPlaying(
      title: (raw['title'] as String?) ?? '',
      artist: (raw['artist'] as String?) ?? '',
      album: (raw['album'] as String?) ?? '',
      appName: (raw['appName'] as String?) ?? '',
      playing: raw['playing'] == true,
      positionMs: (raw['position'] as num?)?.toInt() ?? 0,
      durationMs: (raw['duration'] as num?)?.toInt() ?? 0,
      speed: (raw['speed'] as num?)?.toDouble() ?? 1,
      canSeek: raw['canSeek'] == true,
      updatedAt: DateTime.now(),
      art: art,
    );
  }
}

/// Whether this Android build declares notification access, which reads
/// other apps' media sessions. Play Protect blocks sideloaded apps that
/// declare it, so only builds made with `--dart-define=MEDIA_ACCESS=true`
/// do (see android/app/build.gradle.kts). Without it the app sends media
/// keys: play/pause/skip, with no title or artwork.
const kAndroidMediaAccess = bool.fromEnvironment('MEDIA_ACCESS');

/// A source of the device's now-playing state.
abstract class MediaBackend {
  /// Emits `{access: bool, session: Map?}` like the native bridges.
  Stream<Map<Object?, Object?>> get updates;
  Future<bool> hasAccess();
  Future<void> refresh();
  Future<void> command(String method, [Object? argument]);
  void dispose();
}

/// Android (NotificationListenerService) and Windows (System Media
/// Transport Controls) share this channel contract.
class ChannelMediaBackend implements MediaBackend {
  static const _method = MethodChannel('rest_ui/media');
  static const _events = EventChannel('rest_ui/media/events');

  @override
  Stream<Map<Object?, Object?>> get updates =>
      _events.receiveBroadcastStream().where((e) => e is Map).cast<Map<Object?, Object?>>();

  @override
  Future<bool> hasAccess() async => await _method.invokeMethod<bool>('hasAccess') ?? false;

  @override
  Future<void> refresh() => _method.invokeMethod('refresh');

  @override
  Future<void> command(String method, [Object? argument]) => _method.invokeMethod(method, argument);

  @override
  void dispose() {}
}

/// Reads and controls whatever is playing on the device: Android via
/// notification access, Windows via the system media controls, Linux via
/// MPRIS. macOS can't see other apps' playback, so there it plays audio
/// files from the device itself. Browsers can't either, so the web build has
/// no player at all.
class MediaService extends ChangeNotifier {
  MediaService({MediaBackend? backend}) : _backend = backend ?? platformMediaBackend() {
    final backend = _backend;
    if (backend == null) return;
    _sub = backend.updates.listen(_onEvent, onError: (_) {});
    checkAccess();
  }

  final MediaBackend? _backend;

  /// Whether there is any playback to show and control here.
  bool get supported => _backend != null;

  /// Playback happens in this app (from files the user opens), not in
  /// another app.
  bool get playsFiles => _backend is LocalPlayerBackend;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Android needs the user to grant notification access; elsewhere it's
  /// implicit.
  bool get needsAccessGrant => _android && kAndroidMediaAccess;

  /// Android without notification access: play/pause/skip only, no title,
  /// artwork or seek bar.
  bool get controlsOnly => _android && !kAndroidMediaAccess && supported;

  StreamSubscription<Object?>? _sub;
  bool _disposed = false;
  bool hasAccess = false;
  NowPlaying? nowPlaying;
  (String, Uint8List)? _art;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onEvent(Map<Object?, Object?> event) {
    hasAccess = event['access'] == true;
    final session = event['session'];
    nowPlaying = NowPlaying.fromMap(session, previousArt: _art);
    final key = session is Map ? session['artKey'] as String? : null;
    final art = nowPlaying?.art;
    _art = key != null && art != null ? (key, art) : null;
    _notify();
  }

  Future<void> checkAccess() async {
    final backend = _backend;
    if (backend == null) return;
    try {
      final access = await backend.hasAccess();
      if (access != hasAccess) {
        hasAccess = access;
        _notify();
      }
      if (access) await backend.refresh();
    } on Exception catch (_) {}
  }

  Future<void> openAccessSettings() => _call('openAccessSettings');
  Future<void> openFiles() => _call('open');
  Future<void> toggle() => _call('toggle');
  Future<void> next() => _call('next');
  Future<void> previous() => _call('previous');
  Future<void> seek(Duration to) => _call('seek', to.inMilliseconds);

  Future<void> _call(String method, [Object? argument]) async {
    try {
      await _backend?.command(method, argument);
    } on Exception catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _backend?.dispose();
    super.dispose();
  }
}
