<img src="assets/icon.svg" width="64" height="64" alt="">

# Rest UI

[![CI](https://github.com/ChoiceZero/rest-ui/actions/workflows/ci.yml/badge.svg)](https://github.com/ChoiceZero/rest-ui/actions/workflows/ci.yml)
[![Deploy web](https://github.com/ChoiceZero/rest-ui/actions/workflows/pages.yml/badge.svg)](https://github.com/ChoiceZero/rest-ui/actions/workflows/pages.yml)
[![Web app](https://img.shields.io/badge/web-choicezero.github.io%2Frest--ui-4285F4?logo=googlechrome&logoColor=white)](https://choicezero.github.io/rest-ui/)
![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20Web%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux-555)
![Built with Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B?logo=flutter&logoColor=white)

A StandBy-style always-on display for Android, with a lighter version for the
web and desktop. It's built with Flutter, so all of them come from one codebase.

**🌐 Website: [choicezero.github.io/rest-ui](https://choicezero.github.io/rest-ui/)** ·
**[Download a release](https://github.com/ChoiceZero/rest-ui/releases/latest)**
(Android APK, Windows installer, macOS DMG, Linux .deb / AppImage / .tar.gz)

<a href="https://buymeacoffee.com/choicezero"><img src="docs/bmc-button.png" height="44" alt="Buy me a coffee"></a>

## Screenshots

| Material | Liquid glass |
|---|---|
| ![Info page: clock, weather and music cards side by side, Material style](docs/screenshots/info.png) | ![Calendar page, Liquid glass style](docs/screenshots/calendar-glass.png) |
| ![Now playing page with the wavy seek bar, Material style](docs/screenshots/now-playing-material.png) | ![Weather page with the next hours as pills, Liquid glass style](docs/screenshots/weather-glass.png) |

The Material style follows Material 3 Expressive: rounded, heavy Google Sans
Flex for the big type, scalloped and clover shapes, and wavy progress.

## Features

| | Android | Windows & Linux | macOS | Web |
|---|---|---|---|---|
| Clock (ten faces) | ✓ | ✓ | ✓ | ✓ |
| Weather (Open-Meteo, no API key) | ✓ | ✓ | ✓ | ✓ |
| Control what the device is playing | ✓* | ✓ | — | — |
| Play and control music files from the device | — | — | ✓ | — |
| Calendar | ✓ | ✓ | ✓ | ✓ |
| Events and to-dos from iCal (.ics) links | ✓ | ✓ | ✓ | ✓† |
| Tasks | ✓ | ✓ | ✓ | ✓ |
| Favorite links | ✓ | ✓ | ✓ | ✓ |
| Battery | ✓ | — | — | — |
| Timer, stopwatch, Pomodoro, breathing | ✓ | ✓ | ✓ | ✓ |
| Landscape photos | ✓ | ✓ | ✓ | ✓ |
| Link to this repo | — | — | — | ✓ |

† Browsers can't read most calendar links directly (the servers send no
CORS headers). Run the small proxy in
[`tool/calendar-proxy`](tool/calendar-proxy/README.md), free on Cloudflare
Workers, and paste its address in Settings → Calendar & tasks → Calendar
proxy. Your links pass through it, so use your own.

Calendar links are the iCal (.ics) address every calendar shares: in Google
Calendar it's Settings → your calendar → *Secret address in iCal format*;
iCloud and Outlook offer a "publish" or "share" link. Repeats follow the
usual rules: daily, weekly on chosen days, monthly or yearly by date or by
weekday ("the second Monday", "the last Friday"), with skipped and moved
dates. Events set in another time zone show at your local time, daylight
saving included.

macOS gives apps no way to see or control other apps' playback, so there Now
playing plays audio files you open from the device instead. Browsers can't
either, so the web build has no music player.

\* On Android, reading other apps' playback needs notification access, and
Play Protect blocks any app that asks for it when you install it from a
browser or file manager ("App blocked to protect your device"). So the main
APK does without it: Now playing and the mini player play, pause and skip
whatever app is playing. Titles come from the track broadcasts many players
send (Samsung Music, Poweramp, Spotify with "Device broadcast status" turned
on in its settings, and others), and the artwork is looked up online from
iTunes or Deezer. There is no seek bar, and apps that don't broadcast (such as
YouTube Music) show no title. Each release also has a
`rest-ui-<version>-android-media-access.apk` with the full Now playing. Install that one with `adb install`, or turn off Play Protect
scanning first.

## Pages

Swipe horizontally between pages, and swipe vertically inside a stack.
Tap anywhere to show the settings button.

- **Clock**: one full-screen clock in ten faces. Swipe up and down between
  them, or use the arrows beside the dots on the right; the last one stays.
  You can also pick one in Settings → Clock.
  - **Digital**: two-tone rounded digits with the date in a pill.
  - **Bold**: heavy, narrow digits in the accent colour, with the day, the
    weather and when a running timer will ring beside them.
  - **Layered**: huge rounded digits that overlap each other.
  - **Flip**: hours and minutes on split-flap cards that flip over.
  - **Blocks**: each digit on its own tall tile, in four colours.
  - **Dots**: the time on an LED dot matrix.
  - **Words**: the time written out, like "It's quarter past nine".
  - **Colour block**: the whole screen in the accent colour, with huge digits.
  - **Code rain**: falling glyphs with the time outlined in a corner.
  - **Gauge**: the battery in big thin type over a bar, with the time below.
    Away from Android it shows how much of the day has gone.
- **Info**: StandBy-style cards side by side: a big clock with the date
  and battery, the weather, and what's playing (or today's date when
  nothing is). Stacked in portrait. The web build opens here first.
- **Calendar**: today in a big scalloped badge next to the month, with the
  week number. Add calendar links in Settings → Calendar & tasks and an
  **Up next** list of the week joins it, with a dot on each busy day. Info's
  date card then shows today's next event.
- **Tasks**: your own to-do list, kept on this device: add, tick off, clear
  the done ones. Open to-dos from your calendar links show below it.
- **Weather**: the temperature and sky now in big type, today's high, low
  and feels-like, and the next six hours as tall pills.
- **Now playing**: big artwork, title, a seek bar and play/pause/skip for
  whatever is playing on the device, in any app:
  - **Android**: through notification access in the `android-media-access`
    APK. The main APK only plays, pauses and skips (see above).
  - **Windows**: through the system media controls.
  - **Linux**: through MPRIS.
  - **macOS**: audio files you open from the device, played by Rest UI.
  - Not on the web.
- **Links**: tiles for your favorite websites. Tap one to open it, tap
  **Add link** to add one, and long-press a tile to rename or remove it.
- **Timers**: **Pomodoro** (configurable focus/break lengths), **Timer**,
  **Stopwatch** (with laps) and **Breathe** (box breathing, four seconds in,
  hold, out, hold, following a shape) share one page of the bar. Swipe up and down
  between them, or use the arrows above and below the dots on the right.
  They keep running while you're on other pages: a pill at the top shows
  what's active, and the timer comes forward when it rings.
- **Scenery**: real landscape photos with a slow pan and zoom. Pick one, or
  use **Auto**, which picks day, golden-hour or night photos to match the
  time and changes them every 20 minutes. The 14 photos are CC0; credits are
  in [`assets/scenery/CREDITS.md`](assets/scenery/CREDITS.md). **Add from
  device** uses your own pictures instead: the app keeps a copy (in the
  browser's storage on the web), and the ✕ on a photo removes it.

You can switch any page on or off in Settings → Pages. Tap the screen to show
the page bar: one pill per page, and Settings at its end. The chips under the
Settings title jump to each group. Settings → About has the developer, source
code, donations, privacy and licences.

## Look

Choose **Material** (Material 3, Android wallpaper colours, pure-black OLED
background) or **Liquid glass** (frosted, saturated, refractive panels over
slowly drifting colour fields). You can switch at any time in Settings.

## Background & motion

- **Background**: animated dot fields (**Dot waves**, **Dot ripples** or a
  perspective **Dot terrain**, capped at 30 fps), a dimmed landscape
  **Photo**, or **Off** for a pure-black screen.
- **Page transition**: Slide, Fade, Zoom, Depth, Cube or Stack.
- **Motion effects**: rolling clock digits and photo drift.

All of these are in setup and Settings.

## OLED burn-in protection

You can turn this on during setup or in Settings.

- **Pixel checker mask**: switches off every other physical pixel in a 1–3 px
  checker pattern, then inverts the pattern every 1/5/15/30 minutes, so every
  pixel rests half the time.
- **Pixel shift**: moves all content around a 4 px orbit, one step per minute.
- **Brightness**: dims all content down to 20%.

## Permissions (Android)

- **Location** (approximate) for the weather. You can pick a city instead.
- **Notification access** to read and control the active media session
  (`MediaListenerService`).

On Linux, timer chimes play through GStreamer (`gstreamer1.0-plugins-good`).

## Build

```sh
flutter pub get
flutter run                      # Android device
flutter build apk                # Android
flutter build apk --dart-define=MEDIA_ACCESS=true   # Android with Now playing
flutter build web --release      # static site in build/web
flutter build linux              # or windows / macos
tool/make_icons.sh               # regenerate every icon from assets/icon.svg
```

## Releasing

GitHub Actions does all of it:

- **CI** (`ci.yml`): analyzes and tests every push and pull request.
- **Deploy web** (`pages.yml`): publishes every push to `main` on GitHub Pages.
- **Release** (`release.yml`): a tag builds and publishes every installer:

  ```sh
  git tag v1.1.0 && git push origin v1.1.0
  ```

  The tag sets the version name. The workflow run number sets the Android
  version code. Run the workflow by hand to build artifacts without
  publishing a release.

Android release signing reads `android/key.properties`, which is git-ignored.
CI writes that file from the `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`
repository secrets. Without them, release builds fall back to a debug key.

## Support

If Rest UI is useful to you, you can support its development:

<a href="https://buymeacoffee.com/choicezero"><img src="docs/bmc-button.png" height="44" alt="Buy me a coffee"></a>
