#!/usr/bin/env bash
# The GNOME extensions that this image adds to Bluefin's, as they lie in system_files/usr/share/gnome-shell/extensions/. They come from
# their own projects at the versions named here. Changed in them is only what tools/patches/ holds.
#
#   tools/extensions.sh            fetch them again and replace what is in the repository (after a new version here)
#   tools/extensions.sh --check    fetch them and report every difference
#
# A new version: read what changed in it, put its commit (Tiling Shell: its release and the sum GitHub publishes) here, run this, and
# look at the difference. build/22-look.sh refuses one that does not say that it runs on the image's GNOME.
set -euo pipefail
cd "$(dirname "$0")/.."
into=system_files/usr/share/gnome-shell/extensions
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

fetch() { # NAME REPOSITORY COMMIT
    git init -q "$work/$1"
    git -C "$work/$1" fetch -q --depth 1 "$2" "$3"
    git -C "$work/$1" checkout -q FETCH_HEAD
    [ "$(git -C "$work/$1" rev-parse HEAD)" = "$3" ]
}

# IP Finder 27: the address the Internet sees, in the top bar
u=$work/out/IP-Finder@linxgem33.com
fetch ip-finder https://gitlab.com/LinxGem33/IP-Finder.git 33161105ab5fa12c89932d1b94fa553b4b4005e5
mkdir -p "$u/schemas"
(cd "$work/ip-finder" && cp -r icons LICENSE metadata.json README.md RELEASENOTES.md src/* "$u/" && cp schemas/*.xml "$u/schemas/"
 for po in po/*.po; do l=$(basename "$po" .po); mkdir -p "$u/locale/$l/LC_MESSAGES"; msgfmt -c "$po" -o "$u/locale/$l/LC_MESSAGES/ip-finder.mo"; done)
# (it writes its map picture into its own folder, which nobody can in an image: into the user's cache instead)
patch -s -d "$u" -p1 < tools/patches/ip-finder-map-in-cache.patch

# Weather O'Clock 51.0: GNOME Weather's temperature beside the clock
u=$work/out/weatheroclock@CleoMenezesJr.github.io
fetch weather https://github.com/CleoMenezesJr/weather-oclock.git 942a8326dbdd6eaee10512bcfb9fba8c82d27b6a
cp -r "$work/weather/$(basename "$u")" "$u"; cp "$work/weather/LICENSE" "$u/"

# Simple Timer 23: a timer in the top bar
u=$work/out/simple-timer@majortomvr.github.com
fetch timer https://github.com/MajortomVR/simple-timer-extension.git b021f8e92454d4612279b2ce95cc4e6a2c38b943
mkdir -p "$u/schemas"
(cd "$work/timer" && cp -r LICENSE metadata.json stylesheet.css ./*.js src sfx "$u/" && cp schemas/*.xml "$u/schemas/")

# Tiling Shell 18.0: windows snap into a layout. Its project's release, as it is written in TypeScript and built there
u=$work/out/tilingshell@ferrarodomenico.com
curl -fsSL --retry 3 -o "$work/t.zip" "https://github.com/domferr/tilingshell/releases/download/18.0/tilingshell@ferrarodomenico.com.zip"
echo "eb0540c0ca2f4b2d724b60db8a9d35a7712610c8fee6f2d38fe5b30810f93493  $work/t.zip" | sha256sum -c --quiet -
mkdir -p "$u"; unzip -q "$work/t.zip" -d "$u"

# (the compiled settings are made in the image: build/22-look.sh)
find "$work/out" -name gschemas.compiled -delete
find "$work/out" -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
bad=0
for u in "$work"/out/*; do
    if [ "${1:-}" = --check ]; then diff -r "$u" "$into/$(basename "$u")" || bad=1
    else rm -rf "${into:?}/$(basename "$u")"; mkdir -p "$into"; cp -r "$u" "$into/"; fi
done
exit $bad
