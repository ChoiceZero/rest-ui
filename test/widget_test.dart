import 'package:flutter_test/flutter_test.dart';
import 'package:rest_ui/services/weather.dart';
import 'package:rest_ui/settings/settings.dart';

void main() {
  test('settings survive a JSON round trip', () {
    const original = Settings(
      setupDone: true,
      uiStyle: UiStyle.glass,
      checkerEnabled: true,
      checkerCell: 2,
      invertMinutes: 15,
      place: Place(name: 'Bilbao', latitude: 43.26, longitude: -2.93),
    );
    final restored = Settings.fromJson(original.toJson());
    expect(restored.uiStyle, UiStyle.glass);
    expect(restored.checkerEnabled, isTrue);
    expect(restored.checkerCell, 2);
    expect(restored.invertMinutes, 15);
    expect(restored.place?.name, 'Bilbao');
  });

  test('unknown or out-of-range values fall back to defaults', () {
    final s = Settings.fromJson({'uiStyle': 'neon', 'checkerCell': 9, 'dim': 0});
    expect(s.uiStyle, UiStyle.material);
    expect(s.checkerCell, 3);
    expect(s.dim, 0.2);
  });

  test('Celsius readings convert to the chosen unit', () {
    expect(TempUnit.celsius.of(8.5), 8.5);
    expect(TempUnit.fahrenheit.of(8.5), closeTo(47.3, 0.01));
    expect(TempUnit.fahrenheit.of(-40), -40);
    expect(TempUnit.celsius.letter, 'C');
    expect(TempUnit.fahrenheit.letter, 'F');
  });

  test('WMO weather codes map to sky groups', () {
    expect(skyFromCode(0), Sky.clear);
    expect(skyFromCode(63), Sky.rain);
    expect(skyFromCode(75), Sky.snow);
    expect(skyFromCode(95), Sky.storm);
  });

  test('settings from older versions migrate to their replacements', () {
    final s = Settings.fromJson({
      'backgroundFx': 'waves',
      'pages': ['widgets', 'player', 'scenery'],
      'scene': 'mountains',
      'volume': 0.5,
    });
    expect(s.backgroundFx, BackgroundFx.dotWaves);
    expect(s.pages, [
      StandbyPage.calendar,
      StandbyPage.tasks,
      StandbyPage.weather,
      StandbyPage.nowPlaying,
      StandbyPage.links,
      StandbyPage.breathe,
      StandbyPage.scenery,
    ]);
    expect(s.scenePhoto, isNull);
  });

  test('favorite links survive a JSON round trip and bad ones are dropped', () {
    const links = [FavoriteLink(name: 'News', url: 'https://example.com/news')];
    final restored = Settings.fromJson(const Settings(links: links, pages: [StandbyPage.clock]).toJson());
    expect(restored.links, links);
    // Saved with the links page switched off: it stays off.
    expect(restored.pages, [StandbyPage.clock]);
    final bad = Settings.fromJson({
      'links': [
        {'name': 'Ok', 'url': 'example.org'},
        {'name': 'Bad', 'url': 'not a url'},
        'junk',
      ],
    });
    expect(bad.links, const [FavoriteLink(name: 'Ok', url: 'https://example.org')]);
  });

  test('pages added since the settings were saved are switched on, once', () {
    // Saved before the weather page existed.
    final old = Settings.fromJson({'pages': ['clock', 'links'], 'links': []});
    expect(old.pages, [StandbyPage.clock, StandbyPage.tasks, StandbyPage.weather, StandbyPage.links, StandbyPage.breathe]);
    // Switched off since: it stays off.
    final restored = Settings.fromJson(const Settings(pages: [StandbyPage.clock]).toJson());
    expect(restored.pages, [StandbyPage.clock]);
  });

  test('typed web addresses become absolute http(s) URLs', () {
    expect(normalizeUrl(' example.com/news '), 'https://example.com/news');
    expect(normalizeUrl('http://example.com'), 'http://example.com');
    expect(normalizeUrl('ftp://example.com'), isNull);
    expect(normalizeUrl('javascript:alert(1)'), isNull);
    expect(normalizeUrl('localhost'), isNull);
    expect(normalizeUrl(''), isNull);
  });
}
