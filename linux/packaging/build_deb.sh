#!/usr/bin/env bash
# Packages the Linux release bundle as a .deb.
# Usage: linux/packaging/build_deb.sh <version> <out-dir>
# Expects `flutter build linux --release` to have run.
set -euo pipefail
cd "$(dirname "$0")/../.."

version=${1:?version}
out=${2:?out dir}
bundle=build/linux/x64/release/bundle
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
chmod 755 "$root"

install -d "$root/DEBIAN" "$root/opt/rest-ui" "$root/usr/bin" \
  "$root/usr/share/applications" "$root/usr/share/icons/hicolor/256x256/apps"
cp -r "$bundle"/. "$root/opt/rest-ui/"
ln -s /opt/rest-ui/rest_ui "$root/usr/bin/rest-ui"
install -m 644 linux/packaging/rest-ui.png "$root/usr/share/icons/hicolor/256x256/apps/rest-ui.png"

cat > "$root/usr/share/applications/rest-ui.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Rest UI
Comment=A calm, always-on clock and weather display
Exec=/opt/rest-ui/rest_ui
Icon=rest-ui
Categories=Utility;Clock;
StartupWMClass=com.choicezero.rest_ui
DESKTOP

cat > "$root/DEBIAN/control" <<CONTROL
Package: rest-ui
Version: $version
Section: utils
Priority: optional
Architecture: amd64
Depends: libgtk-3-0, libgstreamer1.0-0, libgstreamer-plugins-base1.0-0
Recommends: gstreamer1.0-plugins-good, gstreamer1.0-libav, zenity
Maintainer: Rest UI <noreply@github.com>
Homepage: https://github.com/ChoiceZero/rest-ui
Description: Always-on StandBy-style clock and weather display
 Big clocks, weather and a calendar in Material or liquid glass style,
 with OLED burn-in protection.
CONTROL

mkdir -p "$out"
dpkg-deb --root-owner-group --build "$root" "$out/rest-ui-$version-linux-amd64.deb"
