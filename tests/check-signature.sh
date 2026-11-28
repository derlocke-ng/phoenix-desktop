#!/usr/bin/bash
# Checks a published image's signature with the rules inside an image, the way a
# computer running that image checks its updates. Needs network.
#
#   tests/check-signature.sh localhost/phoenix-desktop:stable ghcr.io/derlocke-ng/phoenix-desktop@sha256:...
#
# It starts a copy of the published image with the image's own policy.json and
# stops it as soon as the first layer starts to download: the policy is checked
# before any layer is read. A second copy, with a key that did not sign the
# image, must be refused, so a passing check cannot come from a rule that
# accepts anything.
set -euo pipefail

image=${1:?usage: $0 LOCAL-IMAGE PUBLISHED-REFERENCE}
ref=${2:?usage: $0 LOCAL-IMAGE PUBLISHED-REFERENCE}

podman run --rm -i -e REF="${ref}" --entrypoint /usr/bin/bash "${image}" -s <<'INSIDE'
set -uo pipefail
work=$(mktemp -d)

# Copies REF with POLICY; prints "allowed" once a layer starts, else skopeo's error.
try() {
    local policy=$1 log="$work/log" pid
    rm -rf "$work/dest" && mkdir "$work/dest"
    skopeo copy --policy "$policy" "docker://${REF}" "dir:$work/dest" >"$log" 2>&1 &
    pid=$!
    for _ in $(seq 1 600); do
        if grep -q '^Copying blob' "$log"; then kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; echo allowed; return; fi
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.1
    done
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    tail -n 3 "$log"
}

fail=0
out=$(try /etc/containers/policy.json)
if [ "$out" = allowed ]; then echo "ok    ${REF}: signature accepted by the image's policy"
else echo "FAIL  ${REF}: not accepted by the image's policy: $out"; fail=1; fi

openssl ecparam -name prime256v1 -genkey -noout 2>/dev/null | openssl ec -pubout -out "$work/other.pub" 2>/dev/null
repo=${REF%%@*}; repo=${repo%:*}
jq --arg r "$repo" --arg k "$work/other.pub" '.transports.docker[$r][0].keyPaths = [$k]' \
    /etc/containers/policy.json > "$work/other.json"
out=$(try "$work/other.json")
if [ "$out" != allowed ] && grep -q -i 'signature' <<<"$out"; then echo "ok    ${REF}: refused with a key that did not sign it"
else echo "FAIL  ${REF}: a key that did not sign it: $out"; fail=1; fi

rm -rf "$work"
exit "$fail"
INSIDE
