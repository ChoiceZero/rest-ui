import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dbus/dbus.dart';
import 'package:http/http.dart' as http;

import 'local_player.dart';
import 'media.dart';

/// Android reads other apps' playback through notification access, which gets
/// a sideloaded APK blocked by Play Protect. Only builds made with
/// `--dart-define=MEDIA_ACCESS=true` declare it (see android/app/build.gradle.kts).
const _androidMediaAccess = bool.fromEnvironment('MEDIA_ACCESS');

MediaBackend? platformMediaBackend() {
  if (Platform.isAndroid) return _androidMediaAccess ? ChannelMediaBackend() : null;
  if (Platform.isWindows) return ChannelMediaBackend();
  if (Platform.isLinux) return MprisMediaBackend();
  // macOS has no public API for other apps' playback: play files instead.
  return LocalPlayerBackend();
}

/// Linux: reads and controls MPRIS players over the D-Bus session bus.
class MprisMediaBackend implements MediaBackend {
  static const _prefix = 'org.mpris.MediaPlayer2.';
  static const _playerIface = 'org.mpris.MediaPlayer2.Player';
  static final _path = DBusObjectPath('/org/mpris/MediaPlayer2');

  DBusClient? _client;
  final _controller = StreamController<Map<Object?, Object?>>.broadcast();
  Timer? _poll;
  String? _activeName;
  String? _trackId;
  String? _artKey;
  Uint8List? _artBytes;
  bool _busy = false;

  /// Bus name of the player that last reported "Playing".
  String? _lastPlaying;

  DBusClient get _bus => _client ??= DBusClient.session();

  @override
  Stream<Map<Object?, Object?>> get updates {
    _poll ??= Timer.periodic(const Duration(milliseconds: 1500), (_) => refresh());
    return _controller.stream;
  }

  @override
  Future<bool> hasAccess() async => true;

  @override
  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      _controller.add({'access': true, 'session': await _snapshot()});
    } catch (_) {
      _controller.add({'access': true, 'session': null});
    } finally {
      _busy = false;
    }
  }

  Future<Map<String, Object?>?> _snapshot() async {
    final names = (await _bus.listNames()).where((n) => n.startsWith(_prefix)).toList()
      // playerctld only mirrors other players.
      ..removeWhere((n) => n.endsWith('.playerctld'));
    if (names.isEmpty) {
      _activeName = null;
      return null;
    }

    final players = <String, Map<String, DBusValue>>{};
    for (final name in names) {
      try {
        players[name] = await DBusRemoteObject(_bus, name: name, path: _path).getAllProperties(_playerIface);
      } catch (_) {}
    }
    bool playing(String n) => (players[n]?['PlaybackStatus'] as DBusString?)?.value == 'Playing';
    bool hasTitle(String n) => _metadata(players[n])['xesam:title'] != null;

    // Prefer what is playing now, then what played last, then anything with a title.
    final candidates = players.keys.where(hasTitle).toList();
    final name = candidates.where(playing).firstOrNull ??
        candidates.where((n) => n == _lastPlaying).firstOrNull ??
        candidates.firstOrNull;
    if (name == null) return null;
    if (playing(name)) _lastPlaying = name;
    _activeName = name;

    final props = players[name]!;
    final meta = _metadata(props);
    _trackId = (meta['mpris:trackid'] as DBusObjectPath?)?.value;
    final artists = meta['xesam:artist'];
    final artist = artists is DBusArray ? artists.children.whereType<DBusString>().map((s) => s.value).join(', ') : '';
    final length = _int(meta['mpris:length']);
    final artUrl = (meta['mpris:artUrl'] as DBusString?)?.value;
    await _loadArt(artUrl);

    String identity = name.substring(_prefix.length).split('.').first;
    try {
      final id = await DBusRemoteObject(_bus, name: name, path: _path).getProperty('org.mpris.MediaPlayer2', 'Identity');
      if (id is DBusString && id.value.isNotEmpty) identity = id.value;
    } catch (_) {}

    return {
      'title': (meta['xesam:title'] as DBusString?)?.value ?? '',
      'artist': artist,
      'album': (meta['xesam:album'] as DBusString?)?.value ?? '',
      'appName': identity,
      'playing': playing(name),
      'position': _int(props['Position']) ~/ 1000,
      'duration': length ~/ 1000,
      'speed': (props['Rate'] as DBusDouble?)?.value ?? 1.0,
      'canSeek': (props['CanSeek'] as DBusBoolean?)?.value ?? false,
      'artKey': _artKey,
      'art': _artBytes,
    };
  }

  static Map<String, DBusValue> _metadata(Map<String, DBusValue>? props) {
    final m = props?['Metadata'];
    if (m is! DBusDict) return const {};
    return {
      for (final e in m.children.entries)
        if (e.key is DBusString) (e.key as DBusString).value: e.value is DBusVariant ? (e.value as DBusVariant).value : e.value,
    };
  }

  static int _int(DBusValue? v) => switch (v) {
        DBusInt64(:final value) => value,
        DBusUint64(:final value) => value,
        DBusInt32(:final value) => value,
        DBusUint32(:final value) => value,
        DBusVariant(:final value) => _int(value),
        _ => 0,
      };

  Future<void> _loadArt(String? url) async {
    if (url == _artKey) return;
    _artKey = url;
    _artBytes = null;
    if (url == null || url.isEmpty) return;
    try {
      final uri = Uri.parse(url);
      if (uri.scheme == 'file') {
        _artBytes = await File.fromUri(uri).readAsBytes();
      } else if (uri.scheme == 'http' || uri.scheme == 'https') {
        final res = await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) _artBytes = res.bodyBytes;
      }
    } catch (_) {}
  }

  @override
  Future<void> command(String method, [Object? argument]) async {
    final name = _activeName;
    if (name == null) return;
    final player = DBusRemoteObject(_bus, name: name, path: _path);
    switch (method) {
      case 'toggle':
        await player.callMethod(_playerIface, 'PlayPause', const []);
      case 'next':
        await player.callMethod(_playerIface, 'Next', const []);
      case 'previous':
        await player.callMethod(_playerIface, 'Previous', const []);
      case 'seek':
        final track = _trackId;
        if (track == null || argument is! int) return;
        await player.callMethod(_playerIface, 'SetPosition', [DBusObjectPath(track), DBusInt64(argument * 1000)]);
      default:
        return;
    }
    // Reflect the change right away instead of waiting for the next poll.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.close();
    _client?.close();
  }
}
