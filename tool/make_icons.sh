#!/usr/bin/env bash
# Regenerates every launcher/web icon from assets/icon.svg.
# Needs rsvg-convert (librsvg) and ImageMagick (`magick`, for the .ico). Run from the repo root: tool/make_icons.sh
set -euo pipefail
cd "$(dirname "$0")/.."

src=assets/icon.svg
res=android/app/src/main/res
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Pull colour and label out of the master icon so this stays in sync with it.
bg=$(grep -o 'rect[^>]*fill="#[0-9a-fA-F]*"' "$src" | grep -o '#[0-9a-fA-F]*')
label=$(sed -n 's:.*<text[^>]*>\([^<]*\)</text>.*:\1:p' "$src")
font='ui-sans-serif, system-ui, -apple-system, sans-serif'

# Adaptive-icon layers use a 108-unit canvas; only the centre ~72 units are
# guaranteed visible, so scale the 64-unit master by 72/64.
text_layer() { # $1 = fill colour, $2 = full-bleed background colour or "none"
  cat <<SVG
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">
  $( [ "$2" != none ] && echo "<rect width=\"108\" height=\"108\" fill=\"$2\"/>" )
  <text x="54" y="54" dy="0.35em" text-anchor="middle" font-family="$font"
        font-size="29.25" font-weight="600" fill="$1">$label</text>
</svg>
SVG
}
text_layer '#ffffff' none > "$tmp/foreground.svg"
text_layer '#000000' none > "$tmp/monochrome.svg"
text_layer '#ffffff' "$bg" > "$tmp/maskable.svg"

render() { rsvg-convert -w "$2" -h "$2" "$1" -o "$3"; }

# Android: legacy square icons + adaptive layers.
for pair in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  dpi=${pair%%:*}; scale=${pair##*:}
  dir="$res/mipmap-$dpi"
  mkdir -p "$dir"
  legacy=$(awk "BEGIN{print int(48*$scale)}")
  layer=$(awk "BEGIN{print int(108*$scale)}")
  render "$src" "$legacy" "$dir/ic_launcher.png"
  render "$tmp/foreground.svg" "$layer" "$dir/ic_launcher_foreground.png"
  render "$tmp/monochrome.svg" "$layer" "$dir/ic_launcher_monochrome.png"
done

mkdir -p "$res/mipmap-anydpi-v26" "$res/values"
cat > "$res/mipmap-anydpi-v26/ic_launcher.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
XML
cat > "$res/values/ic_launcher_background.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">$bg</color>
</resources>
XML

# Web: favicon, PWA icons, and full-bleed maskable icons.
render "$src" 32 web/favicon.png
render "$src" 192 web/icons/Icon-192.png
render "$src" 512 web/icons/Icon-512.png
render "$tmp/maskable.svg" 192 web/icons/Icon-maskable-192.png
render "$tmp/maskable.svg" 512 web/icons/Icon-maskable-512.png

# Windows: multi-resolution .ico.
for size in 16 24 32 48 64 128 256; do render "$src" "$size" "$tmp/win-$size.png"; done
magick "$tmp"/win-{16,24,32,48,64,128,256}.png windows/runner/resources/app_icon.ico

# macOS: Apple's grid insets the artwork (824 of 1024 units).
cat > "$tmp/mac.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
  <g transform="translate(100 100) scale(12.875)">$(sed -n '/<svg/,/<\/svg>/{/<svg/d;/<\/svg>/d;p}' "$src")</g>
</svg>
SVG
for size in 16 32 64 128 256 512 1024; do
  render "$tmp/mac.svg" "$size" "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png"
done

# Linux: used by the .deb / .desktop entry.
mkdir -p linux/packaging
render "$src" 256 linux/packaging/rest-ui.png

echo "Icons regenerated from $src ($label on $bg)."
