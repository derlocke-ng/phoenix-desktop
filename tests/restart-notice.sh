#!/usr/bin/bash
# phoenix-restart-notice against stand-ins: on which day it says that an image waits for its restart. No image needed.
#   tests/restart-notice.sh
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
F=usr/share/phoenix-desktop/security-fixes; fail=0
mkdir -p "$t/bin" "$t/root/usr/share/phoenix-desktop" "$t/root/ostree/deploy/default/deploy/new.0/usr/share/phoenix-desktop" "$t/state"
echo "FEDORA-1 critical 2026-12-01" > "$t/root/$F"
cat > "$t/bin/stub" <<'S'
#!/usr/bin/bash
case ${0##*/} in
    notify-send) echo "said: ${*: -1}" >> "$T/calls"; echo "${CLICK:-}" ;;
    gnome-session-quit) echo "quit $*" >> "$T/calls" ;;
    rpm-ostree) jq -n --arg s "${STAGED:-}" '{deployments: ([if $s != "" then {staged: true, osname: "default", checksum: $s, serial: 0} else empty end] + [{booted: true, osname: "default", checksum: "old", serial: 0}])}' ;;
esac
S
chmod +x "$t/bin/stub"; for n in notify-send gnome-session-quit rpm-ostree; do ln -s stub "$t/bin/$n"; done
day() { # WHAT, wanted calls; before: WAITS (the image waits so many days, - not seen yet), SAID (days ago, - never), HAS (its fixes), CONF, STAGED, CLICK
    local n ago got since=0 said=0; n=$(date +%s); ago() { awk -v n="$n" -v d="$1" 'BEGIN {printf "%d", n - d * 86400}'; }
    rm -f "$t/calls" "$t/state/phoenix-restart-notice"; : > "$t/calls"
    if [[ ${WAITS:--} != - ]]; then
        since=$(ago "$WAITS"); [[ ${SAID:--} == - ]] || said=$(ago "$SAID")
        echo "${WAS:-new} $since $said" > "$t/state/phoenix-restart-notice"
    fi
    tr ';' '\n' <<<"${HAS:-FEDORA-1 critical 2026-12-01}" > "$t/root/ostree/deploy/default/deploy/new.0/$F"
    printf '%s\n' "${CONF:-}" > "$t/conf"
    LC_ALL=C T=$t STAGED=${STAGED-new} CLICK=${CLICK:-} PATH="$t/bin:$PATH" PHOENIX_UPDATES_CONF="$t/conf" PHOENIX_UPDATES_ROOT="$t/root" \
        XDG_STATE_HOME="$t/state" bash "$here/system_files/usr/libexec/phoenix-restart-notice" > "$t/out" 2>&1; rc=$?
    got=$(paste -sd '|' "$t/calls")
    if [[ $got == "$2" && $rc == 0 ]]; then echo "ok    $1"; else echo "FAIL  $1: got '$got' ($rc), want '$2'"; sed 's/^/      /' "$t/out"; fail=1; fi
}
OLD="said: It has been waiting since $(LC_ALL=C date -d '-7 days' '+%-d %B')." HOLE="said: It closes a serious security hole."
STAGED="" WAITS=9 day "nothing waits" ""
[[ ! -e $t/state/phoenix-restart-notice ]] || { echo "FAIL  what it kept of an image that is running now is still there"; fail=1; }
day "an image came today: quiet" ""
grep -q "^new [0-9]* 0$" "$t/state/phoenix-restart-notice" || { echo "FAIL  it did not note since when it waits"; fail=1; }
WAITS=6 day "after six days: quiet" ""
WAITS=7 day "after a week" "$OLD"
WAITS=6.98 day "a week, the timer half an hour early" "said: It has been waiting since $(LC_ALL=C date -d '-6.98 days' '+%-d %B' 2>/dev/null || LC_ALL=C date -d "@$(( $(date +%s) - 603072 ))" '+%-d %B')."
WAITS=9 SAID=2 day "said two days ago: quiet" ""
WAITS=9 WAS=older day "another image since: counted anew" ""
HAS="FEDORA-2 critical 2026-12-20" day "a serious fix: the first day" "$HOLE"
HAS="FEDORA-2 exploited 2026-12-20" WAITS=4 SAID=3 day "and every three days" "$HOLE"
HAS="FEDORA-2 exploited 2026-12-20" WAITS=4 SAID=1 day "not each day" ""
HAS="FEDORA-2 important 2026-12-20" day "an important one is no hurry" ""
WAITS=7 CLICK=restart day "Restart… is clicked: GNOME asks" "$OLD|quit --reboot"
WAITS=30 CONF="RESTART_NOTICE_DAYS=0" HAS="FEDORA-2 critical 2026-12-20" day "0: never" ""
WAITS=7 CONF='RESTART_NOTICE_DAYS="14"  # two weeks' day "two weeks, by the settings" ""
WAITS=7 CONF="RESTART_NOTICE_DAYS=soon" day "nonsense in the settings: a week" "$OLD"
exit "$fail"
