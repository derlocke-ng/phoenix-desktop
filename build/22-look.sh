#!/usr/bin/bash
# The look and feel of the image (docs/look.md): the defaults and the GNOME extensions that 00-files.sh has copied
#
#   /usr/share/glib-2.0/schemas/zz1-kiwi-look.gschema.override   style, windows, Files
#   /etc/dconf/db/distro.d/50-kiwi-look                           the dock and the extensions
#   /usr/share/gnome-shell/extensions/                            four extensions that Bluefin does not bring; they lie in
#                                                                 this repository (tools/extensions.sh)
#
# Each must say that it runs on this image's GNOME: the shell switches off an extension that does not, and the build fails here and
# not on someone's desktop. (Kiwi's own extensions are apps of kiwi-updater and come with it, not from here.)
set -euo pipefail

ext=/usr/share/gnome-shell/extensions
shell=$(rpm -q --qf '%{VERSION}' gnome-shell | cut -d. -f1)
for e in tilingshell@ferrarodomenico.com IP-Finder@linxgem33.com weatheroclock@CleoMenezesJr.github.io simple-timer@majortomvr.github.com; do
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
