import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Finds cover art online for a track whose player didn't send any, e.g.
/// the Android APK without notification access, which only gets titles
/// from the players' broadcasts. Asks the iTunes Search API and falls back
/// to Deezer when iTunes rate-limits or misses; neither needs a key.
Future<Uint8List?> findArtwork(String artist, String album, String title, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    for (final find in [
      () => _itunes(c, artist, album, title),
      () => _deezer(c, artist, album, title),
    ]) {
      try {
        final art = await find();
        if (art == null) continue;
        final res = await c.get(Uri.parse(art)).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) return res.bodyBytes;
      } catch (_) {}
    }
    return null;
  } finally {
    if (client == null) c.close();
  }
}

Future<Object?> _json(http.Client c, Uri uri) async {
  final res = await c.get(uri).timeout(const Duration(seconds: 8));
  return res.statusCode == 200 ? jsonDecode(res.body) : null;
}

Future<String?> _itunes(http.Client c, String artist, String album, String title) async {
  final byAlbum = album.isNotEmpty;
  final data = await _json(
    c,
    Uri.https('itunes.apple.com', '/search', {
      'term': '$artist ${byAlbum ? album : title}',
      'entity': byAlbum ? 'album' : 'song',
      'limit': '1',
    }),
  );
  if (data is! Map || data['results'] is! List || (data['results'] as List).isEmpty) return null;
  final url = ((data['results'] as List).first as Map)['artworkUrl100'] as String?;
  return url?.replaceFirst('100x100bb', '600x600bb');
}

Future<String?> _deezer(http.Client c, String artist, String album, String title) async {
  final byAlbum = album.isNotEmpty;
  final data = await _json(
    c,
    Uri.https('api.deezer.com', byAlbum ? '/search/album' : '/search', {
      // Plain words: field queries (artist:"…") miss on accents and punctuation.
      'q': '$artist ${byAlbum ? album : title}',
      'limit': '1',
    }),
  );
  if (data is! Map || data['data'] is! List || (data['data'] as List).isEmpty) return null;
  final hit = (data['data'] as List).first as Map;
  return (byAlbum ? hit['cover_xl'] : (hit['album'] as Map?)?['cover_xl']) as String?;
}
