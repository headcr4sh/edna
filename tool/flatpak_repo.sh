#!/usr/bin/env bash
# Builds the Flatpak repository of the website from the Flatpak bundle of a
# release (see tool/package_linux.sh), signed with GPG:
#
#   tool/flatpak_repo.sh BUNDLE OUT SITE_URL KEY_ID
#
#   BUNDLE    the .flatpak of the release
#   OUT       the repository to create, served at SITE_URL/repo/
#             (website/repo); whatever is there is replaced
#   SITE_URL  where the website is, e.g. https://headcr4sh.github.io/edna
#   KEY_ID    the GPG key to sign with, from $GNUPGHOME
#
# Besides the OSTree repository, OUT gets edna.flatpakrepo (to add the
# repository) and edna.flatpakref (to install E.D.N.A. from it, with the
# runtime from Flathub). Only the newest release is in it: the website is
# published as a whole, and an update needs nothing older.
#
# Requires flatpak, ostree and gpg.
set -euo pipefail

if [ $# -ne 4 ]; then
  sed -n '2,/^set /p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
  exit 1
fi
bundle=$1
out=$2
site=${3%/}
key_id=$4

APP_ID=com.cathive.edna
BRANCH=master
url=$site/repo/
sign=(--gpg-sign="$key_id")
[ -n "${GNUPGHOME:-}" ] && sign+=(--gpg-homedir="$GNUPGHOME")

rm -rf "$out"
mkdir -p "$out"
ostree init --mode=archive-z2 --repo="$out"
flatpak build-import-bundle "${sign[@]}" "$out" "$bundle"
# What the software centres show: the same words as the summary and the
# description of linux/packaging/com.cathive.edna.metainfo.xml, which also
# lists the screenshots.
comment="Second-screen companion for Elite Dangerous"
description="E.D.N.A., the Elite Dangerous Navigation Assistant, reads the \
journal of the game and shows ship, cargo, missions, exploration, mining and \
earnings on a second screen. Phones and browsers on the same network can \
follow a running instance."
flatpak build-update-repo "${sign[@]}" --prune \
  --title="E.D.N.A." \
  --comment="$comment" \
  --description="$description" \
  --homepage="$site/" \
  --icon="$site/assets/favicon.png" \
  --default-branch="$BRANCH" \
  "$out"

key=$(gpg --export "$key_id" | base64 -w0)
cat > "$out/edna.flatpakrepo" <<EOF
[Flatpak Repo]
Title=E.D.N.A.
Comment=$comment
Description=$description
Url=$url
Homepage=$site/
Icon=$site/assets/favicon.png
DefaultBranch=$BRANCH
GPGKey=$key
EOF
cat > "$out/edna.flatpakref" <<EOF
[Flatpak Ref]
Title=E.D.N.A.
Comment=$comment
Description=$description
Name=$APP_ID
Branch=$BRANCH
Url=$url
SuggestRemoteName=edna
Homepage=$site/
Icon=$site/assets/favicon.png
RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo
IsRuntime=false
GPGKey=$key
EOF
# Working files of OSTree, nothing to serve.
rm -rf "$out/tmp" "$out/.lock"
ostree refs --repo="$out"
