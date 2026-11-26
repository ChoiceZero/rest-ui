import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/media.dart';
import '../ui/surfaces.dart';
import '../ui/theme.dart';
import 'common.dart';

/// A compact strip with what's playing and play/pause/skip, for pages
/// that aren't the full Now playing view. Empty when there is nothing to
/// show or do.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  static const width = 580.0;

  @override
  Widget build(BuildContext context) {
    final media = AppScope.of(context).media;
    return ListenableBuilder(
      listenable: media,
      builder: (context, _) {
        final np = media.nowPlaying;
        if (np != null) return _Playing(media: media, np: np);
        if (!media.hasAccess && media.needsAccessGrant) {
          return _Prompt(
            icon: Icons.key_rounded,
            text: 'Allow notification access to show what’s playing',
            action: RestButton(label: 'Grant access', onPressed: media.openAccessSettings),
          );
        }
        if (media.playsFiles) {
          return _Prompt(
            icon: Icons.library_music_rounded,
            text: 'Play music from this device',
            action: RestButton(label: 'Open files', icon: Icons.folder_open_rounded, onPressed: media.openFiles),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

class _Playing extends StatelessWidget {
  const _Playing({required this.media, required this.np});

  final MediaService media;
  final NowPlaying np;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [np.artist, np.album].where((s) => s.isNotEmpty).join(' — ');
    return SizedBox(
      width: MiniPlayer.width,
      child: RestPanel(
        radius: 26,
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          _Art(art: np.art),
          const SizedBox(width: 16),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(np.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.2)),
              Text(subtitle.isEmpty ? np.appName : subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              _ThinProgress(np: np),
            ]),
          ),
          const SizedBox(width: 12),
          RestIconButton(icon: Icons.skip_previous_rounded, size: 44, onPressed: media.previous, tooltip: 'Previous'),
          const SizedBox(width: 8),
          RestIconButton(
            icon: np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 56,
            emphasized: true,
            onPressed: media.toggle,
            tooltip: np.playing ? 'Pause' : 'Play',
          ),
          const SizedBox(width: 8),
          RestIconButton(icon: Icons.skip_next_rounded, size: 44, onPressed: media.next, tooltip: 'Next'),
        ]),
      ),
    );
  }
}

class _Prompt extends StatelessWidget {
  const _Prompt({required this.icon, required this.text, required this.action});

  final IconData icon;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: MiniPlayer.width,
      child: RestPanel(
        radius: 26,
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
        child: Row(children: [
          Icon(icon, size: 26, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
          const SizedBox(width: 12),
          action,
        ]),
      ),
    );
  }
}

class _Art extends StatelessWidget {
  const _Art({required this.art});

  final Uint8List? art;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox.square(
        dimension: 64,
        child: art == null
            ? ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: Icon(Icons.music_note_rounded, size: 30, color: scheme.onSurfaceVariant),
              )
            : Image.memory(art!, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

class _ThinProgress extends StatelessWidget {
  const _ThinProgress({required this.np});

  final NowPlaying np;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = RestTheme.of(context).glass;
    if (np.durationMs <= 0) return const SizedBox(height: 4);
    return TickBuilder(
      clock: AppScope.of(context).clock,
      precision: TickPrecision.second,
      builder: (context, now) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          value: (np.positionAt(now).inMilliseconds / np.durationMs).clamp(0.0, 1.0),
          minHeight: 4,
          color: glass ? Colors.white : scheme.primary,
          backgroundColor: glass ? Colors.white24 : scheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}
