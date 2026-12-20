#!/usr/bin/bash
# What Bluefin switches on or opens, and Phoenix Desktop does not (found by the
# security scan of 20 December 2026):
#
#   every HID device open to every user: only Keychron keyboards, only for who
#   sits at the computer (70-phoenix-keychron.rules)
#   the setup at the login that any account may start as root: administrators
#   only (10-phoenix-user-setup.rules), and no longer the step that makes the
#   first one to come the operator of Tailscale
#   GSConnect on for everybody: another device in the network could take over a
#   pairing under way, and then type and click here. It stays installed; who
#   wants it turns it on under Extensions
#
# A file Bluefin has moved or renamed stops the build: then this needs a look.
set -euo pipefail

gone() { [ -e "$1" ] || { echo "${0##*/}: $1 is not there any more" >&2; exit 1; }; rm "$1"; }
gone /usr/lib/udev/rules.d/92-viia.rules
gone /usr/share/ublue-os/privileged-setup.hooks.d/10-tailscale.sh

policy=/usr/share/polkit-1/actions/org.ublue.privileged.user.setup.policy
sed -i -E 's#(<allow_(any|inactive|active)>)yes<#\1no<#' "${policy}"
[ "$(grep -cE '<allow_(any|inactive|active)>no<' "${policy}")" -eq 3 ] || { echo "${0##*/}: ${policy} has another form now" >&2; exit 1; }

# the extensions that are on for a new user: Bluefin's own list, without this one
schemas=/usr/share/glib-2.0/schemas
list=$(sed -n 's/^enabled-extensions *= *//p' "${schemas}/zz0-bluefin-modifications.gschema.override")
[[ "${list}" == *"'gsconnect@andyholmes.github.io'"* ]] || { echo "${0##*/}: GSConnect is not in Bluefin's list any more: ${list}" >&2; exit 1; }
list=$(sed "s/'gsconnect@andyholmes.github.io', //; s/, 'gsconnect@andyholmes.github.io'//" <<<"${list}")
printf '[org.gnome.shell]\nenabled-extensions = %s\n' "${list}" > "${schemas}/zz1-phoenix.gschema.override"
glib-compile-schemas --strict "${schemas}"
