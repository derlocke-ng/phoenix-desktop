#!/usr/bin/bash
# Lets the computer check this image's signature: the public key, a rule per
# image in /etc/containers/policy.json, and where to find the signatures. The
# rules name the two images only; other images from ghcr.io/derlocke-ng keep
# Bluefin's default. phoenix-signed-updates.service then makes the computer use
# these rules for its updates.
set -euo pipefail

key=/usr/lib/pki/containers/phoenix-desktop.pub
install -D -m 0644 /ctx/cosign.pub "${key}"

policy=/etc/containers/policy.json
rule=$(jq -n --arg key "${key}" \
    '[{type: "sigstoreSigned", keyPaths: [$key], signedIdentity: {type: "matchRepository"}}]')
jq --argjson rule "${rule}" \
   '.transports.docker["ghcr.io/derlocke-ng/phoenix-desktop"] = $rule
    | .transports.docker["ghcr.io/derlocke-ng/phoenix-desktop-dx"] = $rule' \
   "${policy}" > "${policy}.new"
mv "${policy}.new" "${policy}"

# cosign stores the signatures beside the image in the registry (sigstore
# attachments); containers/image only looks there when told to.
cat > /etc/containers/registries.d/phoenix-desktop.yaml <<'YAML'
docker:
  ghcr.io/derlocke-ng/phoenix-desktop:
    use-sigstore-attachments: true
  ghcr.io/derlocke-ng/phoenix-desktop-dx:
    use-sigstore-attachments: true
YAML

systemctl enable phoenix-signed-updates.service

jq -c '.transports.docker | with_entries(select(.key | startswith("ghcr.io/derlocke-ng")))' "${policy}"
