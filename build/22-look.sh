#!/usr/bin/bash
# The look and feel of the image (docs/look.md): one GNOME extension that Bluefin
# does not bring, and the defaults that 00-files.sh has copied:
#
#   /usr/share/glib-2.0/schemas/zz1-kiwi-look.gschema.override   style, windows, Files
#   /etc/dconf/db/distro.d/50-kiwi-look                           the dock, Tiling Shell
#
#   Tiling Shell   windows snap into a layout; from its project's release, checked
#                  against the sum GitHub publishes for the file
#
# It must say that it runs on this image's GNOME: the shell switches off an
# extension that does not, and the build fails here and not on someone's desktop.
# (Kiwi's own extensions are apps of kiwi-updater and come with it, not from here.)
set -euo pipefail

ext=/usr/share/gnome-shell/extensions
tiling=18.0
tiling_sum=eb0540c0ca2f4b2d724b60db8a9d35a7712610c8fee6f2d38fe5b30810f93493

work=$(mktemp -d)
curl -fsSL --retry 3 -o "${work}/tilingshell.zip" \
    "https://github.com/domferr/tilingshell/releases/download/${tiling}/tilingshell@ferrarodomenico.com.zip"
echo "${tiling_sum}  ${work}/tilingshell.zip" | sha256sum -c -
mkdir -p "${ext}/tilingshell@ferrarodomenico.com"
unzip -q -o "${work}/tilingshell.zip" -d "${ext}/tilingshell@ferrarodomenico.com"

rm -rf "${work}"

shell=$(rpm -q --qf '%{VERSION}' gnome-shell | cut -d. -f1)
for e in tilingshell@ferrarodomenico.com; do
    chmod -R u=rwX,go=rX "${ext}/${e}"
    glib-compile-schemas --strict "${ext}/${e}/schemas"
    python3 - "${ext}/${e}/metadata.json" "${shell}" <<'PY' || { echo "${e} does not say that it runs on GNOME ${shell}" >&2; exit 1; }
import json, sys
sys.exit(0 if sys.argv[2] in json.load(open(sys.argv[1]))["shell-version"] else 1)
PY
done

# every default must name a key that exists, with a value it takes; then the one file all programs read
glib-compile-schemas --strict --dry-run /usr/share/glib-2.0/schemas
rm -f /usr/share/glib-2.0/schemas/gschemas.compiled
glib-compile-schemas /usr/share/glib-2.0/schemas
# (Bluefin's dconf-update.service writes /etc/dconf/db/distro at every start; this only proves that the file reads)
dconf compile "$(mktemp -u)" /etc/dconf/db/distro.d
