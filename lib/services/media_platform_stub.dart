import 'local_player.dart';
import 'media.dart';

/// Browsers can't see other apps' playback: play files from the device.
MediaBackend? platformMediaBackend() => LocalPlayerBackend();
