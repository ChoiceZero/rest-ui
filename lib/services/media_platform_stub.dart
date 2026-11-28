import 'media.dart';

/// Browsers can't see or control other apps' playback, so the web build has
/// no media player.
MediaBackend? platformMediaBackend() => null;
