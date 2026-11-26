import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'media.dart';
import 'media_session.dart';

/// One audio file picked from the device.
@immutable
class LocalTrack {
  const LocalTrack(this.title, this.source);

  final String title;
  final Source source;

  static LocalTrack fromFile(PlatformFile file) {
    final dot = file.name.lastIndexOf('.');
    final title = dot > 0 ? file.name.substring(0, dot) : file.name;
    final path = file.path;
    // Browsers hand out a blob: URL that the audio element plays directly.
    return LocalTrack(title, path != null ? DeviceFileSource(path) : UrlSource(file.uri.toString()));
  }
}

/// What [LocalPlayerBackend] needs from an audio player; a seam for tests.
abstract class AudioEngine {
  Stream<bool> get onPlaying;
  Stream<Duration> get onDuration;
  Stream<void> get onComplete;
  Future<Duration> position();
  Future<void> play(Source source);
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration to);
  void dispose();
}

class _AudioPlayersEngine implements AudioEngine {
  final _player = AudioPlayer(playerId: 'rest-ui-local');

  @override
  Stream<bool> get onPlaying => _player.onPlayerStateChanged.map((s) => s == PlayerState.playing);

  @override
  Stream<Duration> get onDuration => _player.onDurationChanged;

  @override
  Stream<void> get onComplete => _player.onPlayerComplete;

  @override
  Future<Duration> position() async => await _player.getCurrentPosition() ?? Duration.zero;

  @override
  Future<void> play(Source source) async {
    await _player.stop();
    // Keep the source after it ends, so Play starts it again.
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.play(source);
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> seek(Duration to) => _player.seek(to);

  @override
  void dispose() => _player.dispose();
}

/// Plays audio files from this device, for platforms that can't see other
/// apps' playback (browsers, macOS). On the web it also feeds the browser's
/// Media Session, so media keys, the lock screen and the system media
/// controls drive it too.
class LocalPlayerBackend implements MediaBackend {
  LocalPlayerBackend({AudioEngine? engine, Future<List<LocalTrack>> Function()? pick, MediaSessionBridge? session})
      : _engine = engine ?? _AudioPlayersEngine(),
        _pick = pick ?? _pickFiles,
        _session = session ?? MediaSessionBridge() {
    _subs.addAll([
      _engine.onPlaying.listen((p) {
        _playing = p;
        _sync();
      }, onError: (_) {}),
      _engine.onDuration.listen((d) {
        _duration = d;
        _sync();
      }, onError: (_) {}),
      _engine.onComplete.listen(
        (_) => (_index < _queue.length - 1 ? _play(_index + 1) : _ended()).catchError((_) {}),
        onError: (_) {},
      ),
    ]);
    _session.bind(
      play: () => _playing ? null : command('toggle'),
      pause: () => _playing ? command('toggle') : null,
      next: () => command('next'),
      previous: () => command('previous'),
      seek: (to) => command('seek', to.inMilliseconds),
    );
  }

  final AudioEngine _engine;
  final Future<List<LocalTrack>> Function() _pick;
  final MediaSessionBridge _session;
  final _controller = StreamController<Map<Object?, Object?>>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];

  List<LocalTrack> _queue = const [];
  int _index = 0;
  bool _playing = false;
  Duration _duration = Duration.zero;

  static Future<List<LocalTrack>> _pickFiles() async {
    final files = await FilePicker.pickFiles(type: FileType.audio, dialogTitle: 'Choose music');
    return [for (final f in files) LocalTrack.fromFile(f)];
  }

  @override
  Stream<Map<Object?, Object?>> get updates => _controller.stream;

  @override
  Future<bool> hasAccess() async => true;

  @override
  Future<void> refresh() => _sync();

  @override
  Future<void> command(String method, [Object? argument]) async {
    switch (method) {
      case 'open':
        final picked = await _pick();
        if (picked.isEmpty) return;
        _queue = List.unmodifiable(picked);
        await _play(0);
      case 'toggle' when _queue.isNotEmpty:
        if (_playing) {
          _playing = false;
          await _engine.pause();
        } else {
          _playing = true;
          await _engine.resume();
        }
        await _sync();
      case 'next' when _queue.isNotEmpty:
        await _play((_index + 1) % _queue.length);
      case 'previous' when _queue.isNotEmpty:
        // Like most players: restart the track unless it has only just begun.
        if ((await _engine.position()) > const Duration(seconds: 3)) {
          await _engine.seek(Duration.zero);
          await _sync();
        } else {
          await _play((_index - 1) % _queue.length);
        }
      case 'seek' when _queue.isNotEmpty && argument is int:
        await _engine.seek(Duration(milliseconds: argument));
        await _sync();
    }
  }

  Future<void> _play(int index) async {
    _index = index;
    _duration = Duration.zero;
    _playing = true;
    await _sync();
    await _engine.play(_queue[index].source);
  }

  Future<void> _ended() async {
    _playing = false;
    await _engine.seek(Duration.zero);
    await _sync();
  }

  Future<void> _sync() async {
    if (_controller.isClosed) return;
    if (_queue.isEmpty) {
      _controller.add({'access': true, 'session': null});
      return;
    }
    final position = await _engine.position();
    if (_controller.isClosed) return;
    final title = _queue[_index].title;
    final album = _queue.length > 1 ? 'Track ${_index + 1} of ${_queue.length}' : '';
    _controller.add({
      'access': true,
      'session': {
        'title': title,
        'artist': '',
        'album': album,
        'appName': 'On this device',
        'playing': _playing,
        'position': position.inMilliseconds,
        'duration': _duration.inMilliseconds,
        'speed': 1.0,
        'canSeek': _duration > Duration.zero,
      },
    });
    _session.update(title: title, album: album, playing: _playing, position: position, duration: _duration);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _controller.close();
    _session.dispose();
    _engine.dispose();
  }
}
