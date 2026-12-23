#!/usr/bin/bash
# phoenix-updates against stand-ins of what it asks and calls: which night fetches what. No image needed.
#   tests/updates.sh
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/root/usr/share/phoenix-desktop" "$t/root/ostree/deploy/default/deploy/new.0/usr/share/phoenix-desktop"
fail=0
cat > "$t/bin/stub" <<'S'
#!/usr/bin/bash
case ${0##*/} in
    uupd) echo "uupd $*" >> "$T/calls"; exit "${UUPD_RC:-0}" ;;
    flatpak) case $1 in list) printf '%s\n' ${APPS:-org.gnome.Calculator org.mozilla.firefox} ;; *) echo "flatpak $*" >> "$T/calls" ;; esac ;;
    skopeo) echo "skopeo $*" >> "$T/asked"; [[ ${LABEL-} != away ]] || exit 1
        jq -n --arg l "${LABEL-}" '{Labels: {"io.github.derlocke-ng.phoenix-desktop.security-fixes": $l}}' ;;
    rpm-ostree) jq -n --arg s "${STAGED:-}" '{deployments: ([if $s != "" then {staged: true, osname: "default", checksum: "new", serial: 0} else empty end]
        + [{booted: true, osname: "default", checksum: "old", serial: 0, "container-image-reference": "ostree-image-signed:docker://ghcr.io/x/phoenix-desktop:stable"}])}' ;;
esac
S
chmod +x "$t/bin/stub"; for n in uupd flatpak skopeo rpm-ostree; do ln -s stub "$t/bin/$n"; done
night() { # WHAT, wanted calls ("" none); before: DAYS since the system, the apps and the browsers went (- never), CONF, LABEL, HERE, STAGED, WAITS
    local what=$1 want=$2 got k v i=0
    rm -rf "$t/state" "$t/calls" "$t/asked"; mkdir -p "$t/state"; : > "$t/calls"
    for k in system apps browsers; do
        i=$((i + 1)); v=$(cut -d' ' -f$i <<<"$DAYS")
        [[ $v == - ]] || touch -d "@$(awk -v n="$(date +%s)" -v d="$v" 'BEGIN {printf "%d", n - d * 86400}')" "$t/state/$k"
    done
    printf '%s\n' "${CONF:-}" > "$t/conf"
    tr ';' '\n' <<<"${HERE:-FEDORA-1 critical 2026-12-01}" > "$t/root/usr/share/phoenix-desktop/security-fixes"
    tr ';' '\n' <<<"${WAITS:-}" > "$t/root/ostree/deploy/default/deploy/new.0/usr/share/phoenix-desktop/security-fixes"
    T=$t LABEL="${LABEL-FEDORA-1 critical 2026-12-01}" STAGED=${STAGED:-} UUPD_RC=${UUPD_RC:-0} PATH="$t/bin:$PATH" PHOENIX_UPDATES_CONF="$t/conf" \
        PHOENIX_UPDATES_STATE="$t/state" PHOENIX_UPDATES_ROOT="$t/root" bash "$here/system_files/usr/libexec/phoenix-updates" > "$t/said" 2>&1; rc=$?
    got=$(sed 's/ --log-level=debug --json//' "$t/calls" | paste -sd '|' -)
    if [[ $got == "$want" ]]; then echo "ok    $what"; else echo "FAIL  $what: got '$got', want '$want'"; sed 's/^/      /' "$t/said"; fail=1; fi
}
SYS="uupd --disable-module-flatpak --disable-module-brew" FF="flatpak update --system -y --noninteractive org.mozilla.firefox"
DAYS="- - -" night "a new computer: everything" "uupd"
DAYS="3 3 3" night "three days later: nothing" ""
[[ $(cat "$t/asked") == "skopeo inspect --no-tags docker://ghcr.io/x/phoenix-desktop:stable" ]] || { echo "FAIL  it did not ask for the label"; fail=1; }
DAYS="8 8 8" night "after a week: the browsers" "$FF"
DAYS="8 8 8" APPS="org.gnome.Calculator" night "no browser from Flathub: nothing" ""
DAYS="14 14 6" night "after two weeks: everything, the browsers with it" "uupd"
DAYS="13.9 13.9 2" night "two weeks to the hour are not needed" "uupd"
DAYS="3 3 3" LABEL="FEDORA-1 critical 2026-12-01;FEDORA-2 critical 2026-12-20" night "a critical fix in between: the image alone" "$SYS"
DAYS="3 3 3" LABEL="FEDORA-2 exploited 2026-12-20" night "a hole used in attacks" "$SYS"
DAYS="3 3 3" LABEL="FEDORA-2 important 2026-12-20" night "an important one waits" ""
DAYS="3 3 3" CONF="SECURITY=important" LABEL="FEDORA-2 important 2026-12-20" night "unless the settings say so" "$SYS"
DAYS="3 3 3" CONF="SECURITY=off" LABEL="FEDORA-2 critical 2026-12-20" night "off: never in between" ""
DAYS="3 3 3" HERE="FEDORA-2 moderate 2026-12-20" LABEL="FEDORA-2 exploited 2026-12-20" night "one it has, called worse since: nothing to fetch" ""
DAYS="20 20 3" STAGED=1 night "an image waits for its restart: the Flatpaks only" "uupd --disable-module-system"
DAYS="20 3 3" STAGED=1 night "and no other image" ""
DAYS="3 3 3" STAGED=1 WAITS="FEDORA-2 critical 2026-12-20" LABEL="FEDORA-2 critical 2026-12-20" night "the one that waits has the fix" ""
DAYS="3 3 3" STAGED=1 WAITS="FEDORA-1 critical 2026-12-01" LABEL="FEDORA-3 exploited 2026-12-21" night "the one that waits lacks it: the newer one" "$SYS"
DAYS="3 3 3" LABEL=away night "the registry is away: nothing, and no failure" ""; [[ $rc == 0 ]] || { echo "FAIL  it failed ($rc)"; fail=1; }
DAYS="3 3 3" LABEL="" night "an image without the label" ""
DAYS="8 8 3" CONF="EVERY_DAYS=7" night "every week, by the settings" "uupd"
DAYS="15 15 3" CONF='EVERY_DAYS="30"  # a month' night "once a month" ""
DAYS="15 15 3" CONF="EVERY_DAYS=never;rm -rf /" night "nonsense in the settings: two weeks" "uupd"
DAYS="8 8 30" CONF="BROWSERS_DAYS=0" night "the browsers with the rest" ""
DAYS="14 14 3" UUPD_RC=1 night "it failed" "uupd"
[[ $rc != 0 && $(find "$t/state/system" -mtime -1 | wc -l) == 0 ]] || { echo "FAIL  a failed update counts as done"; fail=1; }
exit "$fail"
