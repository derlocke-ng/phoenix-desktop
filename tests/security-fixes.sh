#!/usr/bin/bash
# build/85-security-fixes.sh with stand-ins for dnf5 and CISA's list: what counts as critical or used in attacks.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir "$t/bin"; bad=0
now=$(date +%s); new=$((now - 3 * 86400)); day=$(date -u -d "@$new" +%F)
cat > "$t/list" <<J
[{"name": "FEDORA-2026-aaaa111122", "nevra": "a-1", "severity": "Moderate", "buildtime": $new},
 {"name": "FEDORA-2026-aaaa111122", "nevra": "a-libs-1", "severity": "Moderate", "buildtime": $new},
 {"name": "FEDORA-2026-bbbb111122", "nevra": "b-1", "severity": "Critical", "buildtime": $((new - 86400))},
 {"name": "FEDORA-2026-cccc111122", "nevra": "c-1", "severity": "Low", "buildtime": $((new - 2 * 86400))},
 {"name": "FEDORA-2026-dddd111122", "nevra": "d-1", "severity": "None", "buildtime": $((new - 3 * 86400))},
 {"name": "FEDORA-2026-eeee111122", "nevra": "e-1", "severity": "Critical", "buildtime": $((now - 200 * 86400))}]
J
cat > "$t/info" <<'J'
[{"Name": "FEDORA-2026-aaaa111122", "Title": "a-1", "Description": "", "references": [{"Id": "1", "Type": "bugzilla", "Title": "CVE-2026-1000 a: hole [fedora-all]"}]},
 {"Name": "FEDORA-2026-bbbb111122", "Title": "b-1", "Description": "Fixes CVE-2026-2000", "references": []},
 {"Name": "FEDORA-2026-cccc111122", "Title": "c-1", "Description": "Security fix for CVE-2026-3000", "references": []},
 {"Name": "FEDORA-2026-dddd111122", "Title": "d-1", "Description": null, "references": [{"Id": "2", "Type": "bugzilla", "Title": "CVE-2026-10001 d: hole"}]}]
J
# shellcheck disable=SC2016
printf '#!/usr/bin/bash\ncase "$*" in *"advisory list"*) cat "$T/list" ;; *"advisory info"*) cat "$T/info" ;; esac\n' > "$t/bin/dnf5"
# shellcheck disable=SC2016
printf '#!/usr/bin/bash\n[ -s "$T/kev" ] || exit 22\nwhile [ $# -gt 1 ]; do [ "$1" = -o ] && cp "$T/kev" "$2"; shift; done\n' > "$t/bin/curl"
chmod +x "$t/bin/"*
run() { T=$t PATH="$t/bin:$PATH" bash "$here/build/85-security-fixes.sh" "$t/out/fixes" > "$t/said" 2>&1; }
is() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1"; diff <(echo "$3") <(echo "$2"); bad=1; fi; }
d() { date -u -d "@$((new - $1 * 86400))" +%F; }
echo '{"vulnerabilities": [{"cveID": "CVE-2026-1000"}, {"cveID": "CVE-2026-3000"}, {"cveID": "CVE-2020-9"}]}' > "$t/kev"
run; is "used in attacks by the CVE in a bug's title or the text, the others by Fedora's word, nothing older than 180 days" "$(cat "$t/out/fixes")" \
"FEDORA-2026-aaaa111122 exploited $day
FEDORA-2026-bbbb111122 critical $(d 1)
FEDORA-2026-cccc111122 exploited $(d 2)
FEDORA-2026-dddd111122 low $(d 3)"
echo '{"vulnerabilities": [{"cveID": "CVE-1999-1"}]}' > "$t/kev"
run; is "none used in attacks: only Fedora's critical one counts" "$(grep -cE ' (critical|exploited) ' "$t/out/fixes")" 1
: > "$t/kev"
run; is "CISA's list did not come: the image is built all the same" "$? $(grep -c . "$t/out/fixes") $(grep -c "did not come" "$t/said")" "0 4 1"
exit $bad
