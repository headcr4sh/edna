#!/usr/bin/env bash
# Packs the Linux release bundle as .deb, .rpm and/or Flatpak.
#
#   tool/package_linux.sh [deb] [rpm] [flatpak]     (all three if none given)
#
# Environment (all optional):
#   FLATPAK_GPG_KEY_ID  the key of the Flatpak repository, to sign the
#            bundle with (see flatpak_package below)
#   BUNDLE   the bundle of `flutter build linux --release`
#            (default build/linux/x64/release/bundle)
#   VERSION  the package version (default: the one of pubspec.yaml)
#   RELEASE  the package release / build number (default 1)
#   NAME     the file name of the packages, without extension
#            (default edna-linux-x64-$VERSION)
#   OUT      where the packages go (default dist)
#
# Requires nfpm (https://nfpm.goreleaser.com) for deb and rpm, and
# flatpak-builder with org.freedesktop.Sdk//26.08 and
# org.freedesktop.Platform//26.08 installed for the Flatpak.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_ID=com.cathive.edna
PKG=linux/packaging
FLATPAK_REPO=https://headcr4sh.github.io/edna/repo/
BUNDLE=${BUNDLE:-build/linux/x64/release/bundle}
VERSION=${VERSION:-$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' pubspec.yaml)}
RELEASE=${RELEASE:-1}
NAME=${NAME:-edna-linux-x64-$VERSION}
OUT=${OUT:-dist}
WORK=build/packaging
STAGE=$WORK/stage

formats=("$@")
[ ${#formats[@]} -eq 0 ] && formats=(deb rpm flatpak)

if [ ! -x "$BUNDLE/edna" ]; then
  echo "No bundle at $BUNDLE: run 'flutter build linux --release' first." >&2
  exit 1
fi

# --- Stage the file system tree shared by all formats ---
rm -rf "$STAGE"
mkdir -p "$STAGE/opt" "$OUT"
cp -a "$BUNDLE" "$STAGE/opt/edna"
install -Dm644 "$PKG/$APP_ID.desktop" "$STAGE/usr/share/applications/$APP_ID.desktop"
# The release in the metadata, for software centres.
sed "s|</component>|  <releases>\n    <release version=\"$VERSION\" date=\"$(date -u +%F)\"/>\n  </releases>\n</component>|" \
  "$PKG/$APP_ID.metainfo.xml" > "$WORK/$APP_ID.metainfo.xml"
install -Dm644 "$WORK/$APP_ID.metainfo.xml" "$STAGE/usr/share/metainfo/$APP_ID.metainfo.xml"
# The icons rendered from assets/app_icon.svg for macOS (see
# tool/generate_app_icons.sh); the SVG itself needs a font to render.
ICON_SIZES=(16 32 64 128 256 512)
for s in "${ICON_SIZES[@]}"; do
  install -Dm644 "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$s.png" \
    "$STAGE/usr/share/icons/hicolor/${s}x${s}/apps/$APP_ID.png"
done

# --- deb and rpm ---
nfpm_package() {
  local packager=$1 config=$WORK/nfpm.yaml
  {
    cat <<YAML
name: edna
arch: amd64
platform: linux
version: "$VERSION"
release: "$RELEASE"
section: games
priority: optional
maintainer: Benjamin P. Jung
vendor: Benjamin P. Jung
homepage: https://github.com/headcr4sh/edna
license: MIT
description: |-
  Elite Dangerous Navigation Assistant.
  A second-screen companion for Elite Dangerous: reads the journal of the
  game and shows ship, cargo, missions, exploration and earnings.
overrides:
  deb:
    depends: ["libgtk-3-0t64 | libgtk-3-0"]
    recommends: [avahi-daemon]
  rpm:
    depends: [gtk3]
    recommends: [avahi]
scripts:
  postinstall: $PKG/postinstall.sh
contents:
  - src: $STAGE/opt/edna
    dst: /opt/edna
    type: tree
  - src: /opt/edna/edna
    dst: /usr/bin/edna
    type: symlink
  - src: $STAGE/usr/share/applications/$APP_ID.desktop
    dst: /usr/share/applications/$APP_ID.desktop
  - src: $STAGE/usr/share/metainfo/$APP_ID.metainfo.xml
    dst: /usr/share/metainfo/$APP_ID.metainfo.xml
  - src: $PKG/60-edna-uinput.rules
    dst: /usr/lib/udev/rules.d/60-edna-uinput.rules
  - src: $PKG/60-edna-x52.rules
    dst: /usr/lib/udev/rules.d/60-edna-x52.rules
  - src: $PKG/edna-uinput.conf
    dst: /usr/lib/modules-load.d/edna-uinput.conf
YAML
    # One by one: a tree would claim /usr/share/icons and its directories,
    # which belong to the system.
    for s in "${ICON_SIZES[@]}"; do
      cat <<YAML
  - src: $STAGE/usr/share/icons/hicolor/${s}x${s}/apps/$APP_ID.png
    dst: /usr/share/icons/hicolor/${s}x${s}/apps/$APP_ID.png
YAML
    done
  } > "$config"
  nfpm package --config "$config" --packager "$packager" \
    --target "$OUT/$NAME.$packager"
}

# --- Flatpak ---
flatpak_package() {
  cp "$PKG/$APP_ID.yml" "$WORK/$APP_ID.yml"
  flatpak-builder --force-clean --disable-rofiles-fuse \
    --state-dir="$WORK/flatpak-state" \
    --repo="$WORK/flatpak-repo" "$WORK/flatpak-build" "$WORK/$APP_ID.yml"
  # Installed from the bundle, E.D.N.A. is updated from the repository of
  # the website (see tool/flatpak_repo.sh). That needs the bundle signed
  # with the key of the repository (FLATPAK_GPG_KEY_ID, from $GNUPGHOME):
  # with its key, Flatpak installs no unsigned bundle. Without the key, the
  # bundle stands alone.
  local origin=()
  if [ -n "${FLATPAK_GPG_KEY_ID:-}" ]; then
    local sign=(--gpg-sign="$FLATPAK_GPG_KEY_ID")
    [ -n "${GNUPGHOME:-}" ] && sign+=(--gpg-homedir="$GNUPGHOME")
    flatpak build-sign "${sign[@]}" "$WORK/flatpak-repo" "$APP_ID" master
    origin=(--repo-url="$FLATPAK_REPO" --gpg-keys="$PKG/$APP_ID.gpg")
  fi
  flatpak build-bundle "$WORK/flatpak-repo" "$OUT/$NAME.flatpak" "$APP_ID" \
    --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
    "${origin[@]}"
}

for f in "${formats[@]}"; do
  case "$f" in
    deb | rpm) nfpm_package "$f" ;;
    flatpak) flatpak_package ;;
    *) echo "Unknown format: $f (deb, rpm, flatpak)" >&2; exit 1 ;;
  esac
done
ls -l "$OUT"
