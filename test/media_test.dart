import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/services/media.dart';

class _Backend implements MediaBackend {
  final events = StreamController<Map<Object?, Object?>>.broadcast();

  @override
  Stream<Map<Object?, Object?>> get updates => events.stream;

  @override
  Future<bool> hasAccess() async => true;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> command(String method, [Object? argument]) async {}

  @override
  void dispose() => events.close();
}

Map<String, Object?> _session({Uint8List? art}) => {
      'title': 'Song',
      'playing': true,
      'artKey': 'Song|Artist',
      'art': ?art,
    };

void main() {
  test('artwork sent once is reused while the artKey stays the same', () async {
    final backend = _Backend();
    final media = MediaService(backend: backend);
    final art = Uint8List.fromList([1, 2, 3]);

    backend.events.add({'access': true, 'session': _session(art: art)});
    await pumpEventQueue();
    expect(media.nowPlaying?.art, art);

    // Bridges send only the key for unchanged artwork.
    backend.events.add({'access': true, 'session': _session()});
    await pumpEventQueue();
    expect(media.nowPlaying?.art, art);

    // A gap drops the cache; the bridge must send the bytes again.
    backend.events.add({'access': true, 'session': null});
    await pumpEventQueue();
    expect(media.nowPlaying, isNull);
    backend.events.add({'access': true, 'session': _session(art: art)});
    await pumpEventQueue();
    expect(media.nowPlaying?.art, art);

    media.dispose();
  });
}
