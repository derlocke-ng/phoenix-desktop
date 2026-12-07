#!/usr/bin/bash
# Says which image this is: in Bluefin's image-info.json, which Bluefin's own
# tools read (ujust, the login message), and in os-release, whose PRETTY_NAME
# kiwi-server's client agent reports. ID and VERSION_ID stay Fedora's.
set -euo pipefail

info=/usr/share/ublue-os/image-info.json
base_name=$(jq -r '."image-name"' "${info}")
base_version=$(sed -n "s/^OSTREE_VERSION=[\"']\{0,1\}\([^\"']*\).*/\1/p" /usr/lib/os-release)
base_version=${base_version:-$(sed -n 's/^VERSION_ID=//p' /usr/lib/os-release)}

# A computer pulls its updates from the address it was installed from or
# switched to, not from this file; Bluefin's tools only show it or build their
# switch commands from it, and expect Bluefin's prefix. The signature is checked
# by the rules 40-signature-policy.sh adds.
jq --arg name "${IMAGE_NAME}" --arg vendor "${IMAGE_VENDOR}" \
   --arg ref "ostree-image-signed:docker://ghcr.io/${IMAGE_VENDOR}/${IMAGE_NAME}" \
   --arg base "${base_name}" \
   '."image-name" = $name | ."image-vendor" = $vendor | ."image-ref" = $ref
    | ."base-image-name" = $base' "${info}" > "${info}.new"
mv "${info}.new" "${info}"

sed -i \
    -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"Phoenix Desktop ${base_version} (${base_name})\"|" \
    -e "s|^IMAGE_ID=.*|IMAGE_ID=\"${IMAGE_NAME}\"|" \
    -e "s|^HOME_URL=.*|HOME_URL=\"https://github.com/${IMAGE_VENDOR}/phoenix-desktop\"|" \
    -e "s|^BUG_REPORT_URL=.*|BUG_REPORT_URL=\"https://github.com/${IMAGE_VENDOR}/phoenix-desktop/issues\"|" \
    /usr/lib/os-release
grep -q '^IMAGE_ID=' /usr/lib/os-release || echo "IMAGE_ID=\"${IMAGE_NAME}\"" >> /usr/lib/os-release

# `ujust toggle-devmode` switches between an image and its -dx variant. Bluefin's
# recipe takes the part of the name before the first hyphen as the base name,
# which turns phoenix-desktop into phoenix-dx-desktop, and it only knows a -dx
# image by the name ending in dx, which misses the -dx-nvidia-open and
# -dx-t14amd images. Give it the base name and all three endings.
# tests/check-image.sh runs the recipe for all six images and fails if Bluefin
# changes these lines.
just=/usr/share/ublue-os/just/system.just
python3 - "${just}" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
for old, new in [
    ('IMAGE_BASE_NAME="$(cut -f1 -d\\- <<< "${IMAGE_NAME}")"', 'IMAGE_BASE_NAME="phoenix-desktop"'),
    ('grep -q -E -e "dx$" <<< "${IMAGE_NAME}"', 'grep -q -E -e "-dx(-nvidia-open|-t14amd)?$" <<< "${IMAGE_NAME}"'),
]:
    if old in text:
        text = text.replace(old, new)
    else:
        print(f"not found in {path}: {old}")
open(path, "w").write(text)
PY

cat "${info}"
grep -E '^(PRETTY_NAME|IMAGE_ID|ID|VERSION_ID)=' /usr/lib/os-release
grep -nE 'IMAGE_BASE_NAME=|-e "-dx' "${just}"
