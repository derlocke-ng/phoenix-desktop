#!/usr/bin/bash
# Writes which of Fedora's security fixes are in this image, for phoenix-updates: a computer compares its own list with
# the one on the newest image's label (Justfile, build) and fetches an image between its regular updates only when it
# brings a fix that counts. A line each: ADVISORY SEVERITY DAY, the last 180 days', newest first. SEVERITY is Fedora's
# (critical, important, moderate, low), or `exploited` when one of its CVEs is on CISA's list of holes used in attacks.
set -euo pipefail

out=/usr/share/phoenix-desktop/security-fixes
kev=https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json
mkdir -p "${out%/*}"

all=$(dnf5 -q advisory list --security --installed --json)
cves=$(curl -fsSL --retry 3 --max-time 60 "$kev" | jq -r '.vulnerabilities[].cveID' | paste -sd, -) || cves=''
used='[]'
if [[ -n $cves ]]; then
    used=$(dnf5 -q advisory list --security --installed --json --cves="$cves")
else
    echo "CISA's list did not come: which holes are used in attacks is not known for this image" >&2
fi
jq -rn --argjson all "${all:-[]}" --argjson used "${used:-[]}" --argjson since "$(($(date +%s) - 180 * 86400))" '
    ($used | map({key: .name, value: true}) | from_entries) as $bad
    | $all | map(select(.buildtime >= $since)) | group_by(.name) | map(max_by(.buildtime)) | sort_by(-.buildtime, .name)[]
    | "\(.name) \(if $bad[.name] then "exploited" else (.severity | ascii_downcase | if . == "" or . == "none" then "low" else . end) end) \(.buildtime | strftime("%Y-%m-%d"))"
' > "$out"
echo "security fixes in this image: $(wc -l < "$out"), of them critical or used in attacks: $(grep -cE ' (critical|exploited) ' "$out" || true)"
