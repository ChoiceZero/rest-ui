import 'dart:js_interop';

import 'package:web/web.dart' as web;

extension type _ActionDetails(JSObject _) implements JSObject {
  external double? get seekTime;
}

/// Publishes the in-app player to the browser's Media Session, so the
/// device's media keys, lock screen and system media controls show and
/// control it.
class MediaSessionBridge {
  static const _actions = ['play', 'pause', 'nexttrack', 'previoustrack', 'seekto'];

  web.MediaSession get _session => web.window.navigator.mediaSession;

  void bind({
    required void Function() play,
    required void Function() pause,
    required void Function() next,
    required void Function() previous,
    required void Function(Duration to) seek,
  }) {
    void handle(String action, void Function(_ActionDetails details) f) {
      try {
        _session.setActionHandler(action, ((JSObject d) => f(_ActionDetails(d))).toJS);
      } catch (_) {
        // Older browsers reject actions they don't know.
      }
    }

    handle('play', (_) => play());
    handle('pause', (_) => pause());
    handle('nexttrack', (_) => next());
    handle('previoustrack', (_) => previous());
    handle('seekto', (d) {
      final t = d.seekTime;
      if (t != null) seek(Duration(milliseconds: (t * 1000).round()));
    });
  }

  void update({
    required String title,
    required String album,
    required bool playing,
    required Duration position,
    required Duration duration,
  }) {
    try {
      _session.metadata = web.MediaMetadata(web.MediaMetadataInit(title: title, artist: 'Rest UI', album: album));
      _session.playbackState = playing ? 'playing' : 'paused';
      if (duration > Duration.zero) {
        _session.setPositionState(web.MediaPositionState(
          duration: duration.inMilliseconds / 1000,
          playbackRate: 1,
          position: (position.inMilliseconds.clamp(0, duration.inMilliseconds)) / 1000,
        ));
      }
    } catch (_) {}
  }

  void dispose() {
    for (final a in _actions) {
      try {
        _session.setActionHandler(a, null);
      } catch (_) {}
    }
  }
}
