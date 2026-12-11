#!/bin/sh
# Scales the screenshots test/ui/screenshots_test.dart renders into
# build/screenshots/ down and writes them as WebP to website/screenshots/,
# keeping the folders of the devices. Needs ImageMagick with WebP support.
#
#   flutter test --run-skipped --update-goldens test/ui/screenshots_test.dart
#   tool/website_screenshots.sh
set -eu

cd "$(dirname "$0")/.."
SRC=build/screenshots
DST=website/screenshots
# The longest side, in pixels: sharp on a 1080p screen, small to download.
SIZE=1280
QUALITY=82

if command -v magick >/dev/null 2>&1; then IM=magick; else IM=convert; fi

[ -d "$SRC" ] || { echo "No $SRC: render the screenshots first." >&2; exit 1; }
rm -rf "$DST"
find "$SRC" -name '*.png' | while read -r png; do
  rel=${png#"$SRC"/}
  out="$DST/${rel%.png}.webp"
  mkdir -p "$(dirname "$out")"
  "$IM" "$png" -resize "${SIZE}x${SIZE}>" -quality "$QUALITY" \
    -define webp:method=6 "$out"
done
du -sh "$DST"
