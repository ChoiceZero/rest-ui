#!/usr/bin/env bash
# Packages the Linux release bundle as an AppImage.
# Usage: linux/packaging/build_appimage.sh <version> <out-dir>
# Expects `flutter build linux --release` to have run. Like the .deb, it
# uses the host's GTK and GStreamer rather than bundling them.
set -euo pipefail
cd "$(dirname "$0")/../.."

version=${1:?version}
out=${2:?out dir}
bundle=build/linux/x64/release/bundle
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Pinned, checksummed tools; the type2 runtime is static, so the AppImage
# runs without libfuse2 on the host.
fetch() { # url sha256 dest
  curl -sSfL -o "$3" "$1"
  echo "$2  $3" | sha256sum -c --quiet -
}
fetch https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage \
  ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0 "$work/appimagetool"
fetch https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 \
  2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d "$work/runtime"
chmod +x "$work/appimagetool"

app="$work/RestUI.AppDir"
install -d "$app/opt/rest-ui"
cp -r "$bundle"/. "$app/opt/rest-ui/"
install -m 644 linux/packaging/rest-ui.png "$app/rest-ui.png"
ln -s rest-ui.png "$app/.DirIcon"

cat > "$app/AppRun" <<'APPRUN'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/opt/rest-ui/rest_ui" "$@"
APPRUN
chmod 755 "$app/AppRun"

cat > "$app/rest-ui.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Rest UI
Comment=A calm, always-on clock and weather display
Exec=rest_ui
Icon=rest-ui
Categories=Utility;Clock;
StartupWMClass=com.choicezero.rest_ui
X-AppImage-Version=$version
DESKTOP

mkdir -p "$out"
# Extract-and-run: CI runners have no FUSE to mount appimagetool itself.
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$work/appimagetool" --no-appstream \
  --runtime-file "$work/runtime" "$app" "$out/rest-ui-$version-linux-x86_64.AppImage"
