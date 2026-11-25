import 'dart:async';

import 'package:flutter/material.dart';

/// Light of day a photo was taken in, used to match it to the clock.
enum PhotoMood { day, golden, night }

/// A bundled landscape photo (CC0, see assets/scenery/CREDITS.md).
@immutable
class ScenePhoto {
  const ScenePhoto(this.id, this.title, this.photographer, this.mood);

  final String id;
  final String title;
  final String photographer;
  final PhotoMood mood;

  String get asset => 'assets/scenery/$id.webp';
}

const scenePhotos = <ScenePhoto>[
  ScenePhoto('lake-mirror', 'Mirror lake', 'Ales Krivec', PhotoMood.day),
  ScenePhoto('kirkjufell', 'Kirkjufell, Iceland', 'Ivars Krutainis', PhotoMood.day),
  ScenePhoto('moraine-lake', 'Moraine Lake, Canada', 'Ezra Jeffrey', PhotoMood.day),
  ScenePhoto('crete-coast', 'Coast of Crete', 'Jebulon', PhotoMood.day),
  ScenePhoto('icy-peaks', 'Icy peaks', 'Roman Pohorecki', PhotoMood.day),
  ScenePhoto('fuji-dawn', 'Mount Fuji at dawn', 'Romain Guy', PhotoMood.golden),
  ScenePhoto('desert-dunes', 'Desert dunes', 'Joe Mania', PhotoMood.golden),
  ScenePhoto('mountain-sunset', 'Mountain sunset', 'Sergey Pesterev', PhotoMood.golden),
  ScenePhoto('beach-sunset', 'Beach sunset', 'Joshua Fuller', PhotoMood.golden),
  ScenePhoto('blue-hour-coast', 'Blue hour coast', 'Kaiwen Wang', PhotoMood.golden),
  ScenePhoto('milky-way-lake', 'Milky Way over a lake', 'Andrew Coelho', PhotoMood.night),
  ScenePhoto('milky-way-peaks', 'Milky Way over peaks', 'Teddy Kelley', PhotoMood.night),
  ScenePhoto('aurora-forest', 'Aurora over a forest', 'Vincent Guth', PhotoMood.night),
  ScenePhoto('aurora-lofoten', 'Aurora, Lofoten', 'Johannes Groll', PhotoMood.night),
];

PhotoMood moodAt(DateTime t) {
  final h = t.hour + t.minute / 60;
  if (h >= 8 && h < 17) return PhotoMood.day;
  if ((h >= 5.5 && h < 8) || (h >= 17 && h < 20)) return PhotoMood.golden;
  return PhotoMood.night;
}

/// The photo to show: the chosen one, or one that suits the time of day,
/// rotating every 20 minutes.
ScenePhoto resolvePhoto(String? id, DateTime now) {
  final chosen = scenePhotos.where((p) => p.id == id).firstOrNull;
  if (chosen != null) return chosen;
  final pool = scenePhotos.where((p) => p.mood == moodAt(now)).toList();
  return pool[(now.millisecondsSinceEpoch ~/ (20 * 60 * 1000)) % pool.length];
}

/// Full-bleed landscape photo with a slow Ken Burns drift and crossfades.
class PhotoScene extends StatefulWidget {
  const PhotoScene({super.key, this.photoId, this.motion = true, this.dim = 0});

  /// `null` follows the time of day.
  final String? photoId;
  final bool motion;

  /// Black overlay strength, 0–1.
  final double dim;

  @override
  State<PhotoScene> createState() => _PhotoSceneState();
}

class _PhotoSceneState extends State<PhotoScene> with SingleTickerProviderStateMixin {
  late ScenePhoto _photo = resolvePhoto(widget.photoId, DateTime.now());
  Timer? _timer;
  late final _drift = AnimationController(vsync: this, duration: const Duration(seconds: 70));

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _refresh());
    if (widget.motion) _drift.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(PhotoScene old) {
    super.didUpdateWidget(old);
    if (old.photoId != widget.photoId) _refresh();
    if (widget.motion && !_drift.isAnimating) _drift.repeat(reverse: true);
    if (!widget.motion) _drift.stop();
  }

  void _refresh() {
    final next = resolvePhoto(widget.photoId, DateTime.now());
    if (next.id != _photo.id) setState(() => _photo = next);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      _photo.asset,
      key: ValueKey(_photo.id),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black),
    );
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Colors.black),
      AnimatedSwitcher(
        duration: const Duration(seconds: 2),
        layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
        child: AnimatedBuilder(
          key: ValueKey(_photo.id),
          animation: _drift,
          child: image,
          builder: (context, child) {
            final t = Curves.easeInOutSine.transform(_drift.value);
            return Transform.scale(
              scale: 1.04 + 0.08 * t,
              alignment: Alignment.lerp(const Alignment(-0.6, -0.3), const Alignment(0.6, 0.3), t)!,
              child: child,
            );
          },
        ),
      ),
      if (widget.dim > 0) ColoredBox(color: Colors.black.withValues(alpha: widget.dim)),
    ]);
  }
}

/// "Photo: name" caption for the current photo.
class PhotoCredit extends StatelessWidget {
  const PhotoCredit({super.key, required this.photo});

  final ScenePhoto photo;

  @override
  Widget build(BuildContext context) => Text(
        '${photo.title} · Photo: ${photo.photographer} (CC0)',
        style: const TextStyle(
          fontSize: 11,
          color: Colors.white70,
          shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
        ),
      );
}
