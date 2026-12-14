#!/usr/bin/env bash
# Packs the Windows release bundle as an MSI installer, see
# windows/packaging/edna.wxs. Runs on Windows (Git Bash) only: WiX needs
# the Windows Installer.
#
#   tool/package_windows.sh
#
# Environment (all optional):
#   BUNDLE   the bundle of `flutter build windows --release`
#            (default build/windows/x64/runner/Release)
#   VERSION  the version (default: the one of pubspec.yaml)
#   NAME     the file name of the installer, without extension
#            (default edna-windows-x64-$VERSION)
#   OUT      where the installer goes (default dist)
#
# Requires WiX Toolset 5: dotnet tool install --global wix --version 5.0.2
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE=${BUNDLE:-build/windows/x64/runner/Release}
VERSION=${VERSION:-$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' pubspec.yaml)}
NAME=${NAME:-edna-windows-x64-$VERSION}
OUT=${OUT:-dist}

if [ ! -f "$BUNDLE/edna.exe" ]; then
  echo "No bundle at $BUNDLE: run 'flutter build windows --release' first." >&2
  exit 1
fi

# An MSI knows versions of three numbers alone: 0.34.0-beta.1 is 0.34.0.
MSI_VERSION=${VERSION%%[-+]*}

# Absolute, as Windows writes it: WiX looks for a relative path beside
# edna.wxs, and harvests nothing if it is not there.
SOURCE_DIR=$(cd "$BUNDLE" && pwd -W)

mkdir -p "$OUT"
# Warnings are errors: a folder WiX cannot harvest is only a warning to it.
wix build windows/packaging/edna.wxs -arch x64 -wx \
  -d "Version=$MSI_VERSION" \
  -d "SourceDir=$SOURCE_DIR" \
  -o "$OUT/$NAME.msi"

# The bundle is far larger than 10 MB, even compressed: an installer below
# that lacks most of it.
SIZE=$(stat -c %s "$OUT/$NAME.msi")
if [ "$SIZE" -lt 10000000 ]; then
  echo "$OUT/$NAME.msi has only $SIZE bytes: the bundle is missing." >&2
  exit 1
fi
echo "Built $OUT/$NAME.msi ($SIZE bytes)"
