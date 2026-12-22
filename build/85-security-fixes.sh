#!/usr/bin/bash
# Writes which of Fedora's security fixes are in this image, for phoenix-updates: a computer compares its own list with
# the one on the newest image's label (Justfile, build) and fetches an image between its regular updates only when it
# brings a fix that counts. A line each: ADVISORY SEVERITY DAY, the last 180 days', newest first. SEVERITY is Fedora's
# (critical, important, moderate, low), or `exploited` when one of its CVEs is on CISA's list of holes used in attacks.
set -euo pipefail

out=${1:-/usr/share/phoenix-desktop/security-fixes}
kev=https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json
mkdir -p "${out%/*}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Which CVEs an advisory fixes is in the titles of its bugs and in its text: Fedora files them nowhere else, so dnf5's own
# --cves finds none of them (and beside --security it is ignored: every advisory matches. Tried on 22 Dec 2026, dnf5 5.4)
dnf5 -q advisory list --security --installed --json > "$tmp/list"
dnf5 -q advisory info --security --installed --json > "$tmp/info"
if ! curl -fsSL --retry 3 --max-time 60 "$kev" -o "$tmp/kev" || ! jq -e '.vulnerabilities | length > 0' "$tmp/kev" > /dev/null; then
    echo '{"vulnerabilities": []}' > "$tmp/kev"
    echo "CISA's list did not come: which holes are used in attacks is not known for this image" >&2
fi
jq -rn --slurpfile list "$tmp/list" --slurpfile info "$tmp/info" --slurpfile kev "$tmp/kev" --argjson since "$(($(date +%s) - 180 * 86400))" '
    ($kev[0].vulnerabilities | map({key: .cveID, value: true}) | from_entries) as $used
    | ([$info[0][]? | {key: .Name, value: ([.Title, .Description, (.references[]? | .Title)] | map(tostring | scan("CVE-[0-9]{4}-[0-9]+")) | any($used[.] // false))}]
       | from_entries) as $bad
    | [$list[0][]?] | map(select(.buildtime >= $since)) | group_by(.name) | map(max_by(.buildtime)) | sort_by(-.buildtime, .name)[]
    | "\(.name) \(if $bad[.name] then "exploited" else (.severity | ascii_downcase | if . == "" or . == "none" then "low" else . end) end) \(.buildtime | strftime("%Y-%m-%d"))"
' > "$out"
echo "security fixes in this image: $(wc -l < "$out"), of them critical or used in attacks: $(grep -cE ' (critical|exploited) ' "$out" || true)"
