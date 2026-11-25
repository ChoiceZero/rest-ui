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
(Android APK, Windows installer, macOS DMG, Linux .deb / .tar.gz)

<a href="https://buymeacoffee.com/choicezero"><img src="docs/bmc-button.png" height="44" alt="Buy me a coffee"></a>

## Screenshots

| Material | Liquid glass |
|---|---|
| ![Widgets page, Material style](docs/screenshots/widgets-material.png) | ![Widgets page, Liquid glass style](docs/screenshots/widgets-glass.png) |
| ![Info page, Material style](docs/screenshots/info.png) | ![Full-screen analog clock, Liquid glass style](docs/screenshots/clock-glass.png) |

## Features

| | Android app | Web & desktop |
|---|---|---|
| Clock (digital / analog) | ✓ | ✓ |
| Weather (Open-Meteo, no API key) | ✓ | ✓ |
| Calendar | ✓ | ✓ |
| Now playing + controls | ✓ | — |
| Battery | ✓ | — |
| Link to this repo | — | ✓ |
| Radio & local audio player | ✓ | ✓ |
| Timer, stopwatch, Pomodoro | ✓ | ✓ |
| Scenery (live landscapes) | ✓ | ✓ |

## Pages

Swipe horizontally between pages, and swipe vertically inside a stack.
Tap anywhere to show the settings button.

- **Widgets**: two StandBy-style smart stacks. The left one holds the clocks;
  the right one holds weather, music, battery and the calendar. Music jumps to
  the front when playback starts.
- **Clock**: one full-screen clock.
- **Info**: the simple text-only view (the web build opens here first).
- **Player**: internet radio (Radio Paradise, FIP, Nightride FM) or audio
  files from your device.
- **Timer**, **Stopwatch** (with laps) and **Pomodoro** (configurable
  focus/break lengths). They keep running while you're on other pages: a pill
  at the top shows what's active, and the timer page comes forward when it
  rings.
- **Scenery**: procedural mountains, dunes, sea or forest, with the sky, sun,
  moon and stars following the real time of day.

You can switch any page on or off in Settings → Pages. Tap the screen to show
the page bar.

## Look

Choose **Material** (Material 3, Android wallpaper colours, pure-black OLED
background) or **Liquid glass** (frosted, saturated, refractive panels over
slowly drifting colour fields). You can switch at any time in Settings.

## Background & motion

Animated backgrounds: **Waves**, **Aurora**, **Particles** or **Scenery**, or
Off for a pure-black screen. They're capped at 30 fps. **Motion effects** adds
rolling clock digits and 3D depth transitions between pages. Both are
toggleable in setup and Settings.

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

On Linux, the player needs GStreamer: `gstreamer1.0-plugins-good` for MP3
and `gstreamer1.0-libav` for AAC.

## Build

```sh
flutter pub get
flutter run                      # Android device
flutter build apk                # Android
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
