#!/usr/bin/bash
# Lets the computer check this image's signature: the public key, a rule per
# image in /etc/containers/policy.json, and where to find the signatures. The
# rules name the six phoenix-desktop images only; other images from
# ghcr.io/derlocke-ng keep Bluefin's default. phoenix-signed-updates.service then makes the computer use
# these rules for its updates.
set -euo pipefail

key=/usr/lib/pki/containers/phoenix-desktop.pub
install -D -m 0644 /ctx/cosign.pub "${key}"

repos=()
for name in phoenix-desktop phoenix-desktop-dx phoenix-desktop-nvidia-open phoenix-desktop-dx-nvidia-open \
            phoenix-desktop-t14amd phoenix-desktop-dx-t14amd; do
    repos+=("ghcr.io/derlocke-ng/${name}")
done

policy=/etc/containers/policy.json
rule=$(jq -n --arg key "${key}" \
    '[{type: "sigstoreSigned", keyPaths: [$key], signedIdentity: {type: "matchRepository"}}]')
jq --argjson rule "${rule}" '.transports.docker += ($ARGS.positional | map({(.): $rule}) | add)' \
   "${policy}" --args "${repos[@]}" > "${policy}.new"
mv "${policy}.new" "${policy}"

# cosign stores the signatures beside the image in the registry (sigstore
# attachments); containers/image only looks there when told to.
{
    echo "docker:"
    for r in "${repos[@]}"; do
        printf '  %s:\n    use-sigstore-attachments: true\n' "${r}"
    done
} > /etc/containers/registries.d/phoenix-desktop.yaml

systemctl enable phoenix-signed-updates.service

jq -c '.transports.docker | with_entries(select(.key | startswith("ghcr.io/derlocke-ng")))' "${policy}"
