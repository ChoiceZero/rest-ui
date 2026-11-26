/// No system media session to feed outside the browser.
class MediaSessionBridge {
  void bind({
    required void Function() play,
    required void Function() pause,
    required void Function() next,
    required void Function() previous,
    required void Function(Duration to) seek,
  }) {}

  void update({
    required String title,
    required String album,
    required bool playing,
    required Duration position,
    required Duration duration,
  }) {}

  void dispose() {}
}
