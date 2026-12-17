import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/services/artwork.dart';
import 'package:rest_ui/services/local_player.dart';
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

/// Records what the in-app player asks the audio engine to do.
class FakeEngine implements AudioEngine {
  final playing = StreamController<bool>.broadcast();
  final duration = StreamController<Duration>.broadcast();
  final complete = StreamController<void>.broadcast();
  final played = <String>[];
  final calls = <String>[];
  Duration pos = Duration.zero;

  @override
  Stream<bool> get onPlaying => playing.stream;
  @override
  Stream<Duration> get onDuration => duration.stream;
  @override
  Stream<void> get onComplete => complete.stream;
  @override
  Future<Duration> position() async => pos;
  @override
  Future<void> play(Source source) async => played.add((source as UrlSource).url);
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> resume() async => calls.add('resume');
  @override
  Future<void> seek(Duration to) async {
    calls.add('seek ${to.inSeconds}');
    pos = to;
  }

  @override
  void dispose() {}
}

List<LocalTrack> twoTracks() => [LocalTrack('First', UrlSource('blob:a')), LocalTrack('Second', UrlSource('blob:b'))];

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

  test('the in-app player plays, pauses, skips and stops after the last file', () async {
    final engine = FakeEngine();
    final media = MediaService(backend: LocalPlayerBackend(engine: engine, pick: () async => twoTracks()));
    expect(media.playsFiles, isTrue);

    await media.openFiles();
    await pumpEventQueue();
    expect(engine.played, ['blob:a']);
    expect(media.nowPlaying?.title, 'First');
    expect(media.nowPlaying?.album, 'Track 1 of 2');
    expect(media.nowPlaying?.playing, isTrue);

    await media.toggle();
    await pumpEventQueue();
    expect(engine.calls, ['pause']);
    expect(media.nowPlaying?.playing, isFalse);

    await media.next();
    await pumpEventQueue();
    expect(engine.played, ['blob:a', 'blob:b']);
    expect(media.nowPlaying?.title, 'Second');

    // Well into a track, "previous" restarts it instead of going back.
    engine.pos = const Duration(seconds: 40);
    await media.previous();
    await pumpEventQueue();
    expect(engine.calls.last, 'seek 0');
    expect(media.nowPlaying?.title, 'Second');

    engine.complete.add(null);
    await pumpEventQueue();
    expect(media.nowPlaying?.playing, isFalse);
    expect(engine.played, ['blob:a', 'blob:b']);

    media.dispose();
  });

  test('a cancelled file picker leaves the player empty', () async {
    final media = MediaService(backend: LocalPlayerBackend(engine: FakeEngine(), pick: () async => const []));
    await media.openFiles();
    await media.toggle();
    await pumpEventQueue();
    expect(media.nowPlaying, isNull);
    media.dispose();
  });

  test('tracks without artwork get it from the online lookup, once per album', () async {
    final backend = _Backend();
    final asked = <String>[];
    final cover = Uint8List.fromList([9, 9]);
    final media = MediaService(
      backend: backend,
      artLookup: (artist, album, title) async {
        asked.add('$artist|$album|$title');
        return cover;
      },
    );

    // The keys-only placeholder has no artist, so nothing is looked up.
    backend.events.add({'access': true, 'session': {'title': 'Playing', 'album': 'Play, pause and skip'}});
    await pumpEventQueue();
    expect(asked, isEmpty);

    final track = {'title': 'Song', 'artist': 'Band', 'album': 'Record', 'playing': true};
    backend.events.add({'access': true, 'session': track});
    await pumpEventQueue();
    expect(media.nowPlaying?.art, cover);

    // Another track from the same album reuses it.
    backend.events.add({'access': true, 'session': {...track, 'title': 'Next song'}});
    await pumpEventQueue();
    expect(media.nowPlaying?.art, cover);
    expect(asked, ['Band|Record|Song']);

    // Art the player sends wins.
    final own = Uint8List.fromList([1]);
    backend.events.add({'access': true, 'session': {...track, 'art': own}});
    await pumpEventQueue();
    expect(media.nowPlaying?.art, own);
    expect(asked, hasLength(1));

    media.dispose();
  });

  test('findArtwork asks iTunes, then Deezer when iTunes fails', () async {
    final hits = <String>[];
    final client = MockClient((req) async {
      hits.add(req.url.host);
      switch (req.url.host) {
        case 'itunes.apple.com':
          return http.Response('rate limited', 403);
        case 'api.deezer.com':
          expect(req.url.queryParameters['q'], 'Band Record');
          return http.Response(
              jsonEncode({
                'data': [
                  {'artist': {'name': 'Lullaby Band'}, 'cover_xl': 'https://img.test/wrong.jpg'},
                  {'artist': {'name': 'Band'}, 'cover_xl': 'https://img.test/cover.jpg'},
                ]
              }),
              200);
        default:
          return req.url.path == '/cover.jpg' ? http.Response.bytes([7, 7, 7], 200) : http.Response('', 404);
      }
    });
    expect(await findArtwork('Band', 'Record', 'Song', client: client), [7, 7, 7]);
    expect(hits, ['itunes.apple.com', 'api.deezer.com', 'img.test']);

    final itunes = MockClient((req) async => req.url.host == 'itunes.apple.com'
        ? http.Response(jsonEncode({'results': [{'artistName': 'BAND', 'artworkUrl100': 'https://img.test/a/100x100bb.jpg'}]}), 200)
        : req.url.path == '/a/600x600bb.jpg'
            ? http.Response.bytes([5], 200)
            : http.Response('', 404));
    expect(await findArtwork('Band', '', 'Song', client: itunes), [5]);
  });
}
