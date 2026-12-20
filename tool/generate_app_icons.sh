#!/usr/bin/env bash
# Regenerates every platform launcher icon from assets/app_icon.svg, and the
# ones of 32 pixels or less from assets/app_icon_small.svg, drawn simpler.
# Requires: ImageMagick with the librsvg delegate.
set -euo pipefail
cd "$(dirname "$0")/.."

# render SIZE OUTFILE
render() {
  local svg=assets/app_icon.svg
  if (( $1 <= 32 )); then svg=assets/app_icon_small.svg; fi
  mkdir -p "$(dirname "$2")"
  magick -background none "$svg" -resize "$1x$1" "$2"
}

# --- Android (legacy PNG launcher icons) ---
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  render "${pair#*:}" "android/app/src/main/res/mipmap-${pair%%:*}/ic_launcher.png"
done

# --- Android launch screen ---
# The logo on the dark launch screen (see res/drawable/launch_background.xml
# and res/drawable/splash_icon.xml): 192 dp, the circle Android 12+ keeps of a
# splash icon without background.
for pair in mdpi:192 hdpi:288 xhdpi:384 xxhdpi:576 xxxhdpi:768; do
  render "${pair#*:}" "android/app/src/main/res/drawable-${pair%%:*}/launch_logo.png"
done

# --- iOS ---
IOS=ios/Runner/Assets.xcassets/AppIcon.appiconset
render 20   "$IOS/Icon-App-20x20@1x.png"
render 40   "$IOS/Icon-App-20x20@2x.png"
render 60   "$IOS/Icon-App-20x20@3x.png"
render 29   "$IOS/Icon-App-29x29@1x.png"
render 58   "$IOS/Icon-App-29x29@2x.png"
render 87   "$IOS/Icon-App-29x29@3x.png"
render 40   "$IOS/Icon-App-40x40@1x.png"
render 80   "$IOS/Icon-App-40x40@2x.png"
render 120  "$IOS/Icon-App-40x40@3x.png"
render 120  "$IOS/Icon-App-60x60@2x.png"
render 180  "$IOS/Icon-App-60x60@3x.png"
render 76   "$IOS/Icon-App-76x76@1x.png"
render 152  "$IOS/Icon-App-76x76@2x.png"
render 167  "$IOS/Icon-App-83.5x83.5@2x.png"
render 1024 "$IOS/Icon-App-1024x1024@1x.png"
# The logo on the dark launch screen (Base.lproj/LaunchScreen.storyboard): 192 pt.
LAUNCH=ios/Runner/Assets.xcassets/LaunchImage.imageset
render 192 "$LAUNCH/LaunchImage.png"
render 384 "$LAUNCH/LaunchImage@2x.png"
render 576 "$LAUNCH/LaunchImage@3x.png"

# --- macOS ---
MAC=macos/Runner/Assets.xcassets/AppIcon.appiconset
for s in 16 32 64 128 256 512 1024; do
  render "$s" "$MAC/app_icon_$s.png"
done

# --- Web ---
render 16  web/favicon.png
render 192 web/icons/Icon-192.png
render 512 web/icons/Icon-512.png
# Maskable icons: the SVG artwork is kept as-is; platforms crop it to their
# own shape, which is what the maskable slot is for.
cp web/icons/Icon-192.png web/icons/Icon-maskable-192.png
cp web/icons/Icon-512.png web/icons/Icon-maskable-512.png

# --- Windows ---
ICO=$(mktemp -d)
for s in 16 32 64 256; do render "$s" "$ICO/$s.png"; done
magick "$ICO"/16.png "$ICO"/32.png "$ICO"/64.png "$ICO"/256.png \
  windows/runner/resources/app_icon.ico
rm -r "$ICO"

# Linux has no icon slot in the Flutter runner; the window manager picks the
# icon from WM_CLASS, so there is nothing to generate here.

echo "done"