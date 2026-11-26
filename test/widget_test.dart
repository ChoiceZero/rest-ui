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
    expect(s.pages, [StandbyPage.calendar, StandbyPage.nowPlaying, StandbyPage.scenery]);
    expect(s.scenePhoto, isNull);
  });
}
