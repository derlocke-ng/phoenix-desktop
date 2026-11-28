#!/usr/bin/bash
# Checks a built image: the packages, clevis and the network in its boot image,
# the kernel arguments, and the Kanidm client. Runs the checks inside the image,
# without network.
#
#   tests/check-image.sh localhost/phoenix-desktop:stable
set -euo pipefail

image=${1:?usage: $0 IMAGE}

# SYS_ADMIN only for phoenix-signed-updates' own mount namespace (unshare).
podman run --rm -i --network none --cap-add SYS_ADMIN --entrypoint /usr/bin/bash "${image}" -s <<'INSIDE'
set -uo pipefail
fail=0
ok()  { echo "ok    $*"; }
bad() { echo "FAIL  $*"; fail=1; }

for p in clevis clevis-luks clevis-dracut kanidm-unixd-clients; do
    v=$(rpm -q "$p") && ok "package $v" || bad "package $p is not installed"
done

kernels=(/usr/lib/modules/*/initramfs.img)
img=${kernels[0]}
[ "${#kernels[@]}" -eq 1 ] && [ -s "$img" ] || bad "expected one initramfs, found: ${kernels[*]}"

modules=$(lsinitrd -m "$img")
for m in clevis clevis-pin-tang clevis-pin-sss network network-manager crypt systemd-cryptsetup ostree; do
    grep -qx "$m" <<<"$modules" && ok "boot image has dracut module $m" || bad "boot image lacks dracut module $m"
done

files=$(lsinitrd "$img")
# Fedora moved /usr/sbin into /usr/bin; accept either place for programs.
for f in bin/clevis-decrypt-tang bin/clevis-decrypt-sss bin/jose bin/curl \
         bin/NetworkManager libexec/nm-initrd-generator; do
    grep -qE " usr/(s?)${f}\$" <<<"$files" && ok "boot image has /usr/$f" || bad "boot image lacks /usr/$f"
done
grep -q 'clevis-luks-askpass' <<<"$files" && ok "boot image has clevis-luks-askpass" || bad "boot image lacks clevis-luks-askpass"

kargs=$(cat /usr/lib/bootc/kargs.d/*.toml 2>/dev/null)
for a in rd.neednet=1 ip=dhcp; do
    grep -q "\"$a\"" <<<"$kargs" && ok "kernel argument $a" || bad "kernel argument $a missing"
done

for f in /usr/bin/kanidm_unixd /usr/bin/kanidm_unixd_tasks; do
    [ -x "$f" ] && ok "has $f" || bad "lacks $f"
done
ls /usr/lib64/libnss_kanidm.so.* >/dev/null 2>&1 && ok "has the Kanidm NSS module" || bad "lacks the Kanidm NSS module"
ls /usr/lib64/security/pam_kanidm.so >/dev/null 2>&1 && ok "has the Kanidm PAM module" || bad "lacks the Kanidm PAM module"

# `ujust toggle-devmode`, run for real with stand-ins for gum (yes to the
# first question, no to the rest) and pkexec (records the switch).
dev=$(mktemp -d)
printf '#!/usr/bin/bash\n[ -e %s/asked ] && exit 1; touch %s/asked\n' "$dev" "$dev" > "$dev/gum"
printf '#!/usr/bin/bash\necho "$*" > %s/switched\n' "$dev" > "$dev/pkexec"
chmod +x "$dev/gum" "$dev/pkexec"
for pair in phoenix-desktop:phoenix-desktop-dx phoenix-desktop-dx:phoenix-desktop \
            phoenix-desktop-nvidia-open:phoenix-desktop-dx-nvidia-open \
            phoenix-desktop-dx-nvidia-open:phoenix-desktop-nvidia-open; do
    from=${pair%%:*} to=${pair#*:}
    rm -f "$dev/asked" "$dev/switched"
    jq -n --arg n "$from" '{"image-name": $n, "image-ref": ("ostree-image-signed:docker://ghcr.io/derlocke-ng/" + $n), "image-tag": "stable"}' > "$dev/info.json"
    IMAGE_INFO_FILE="$dev/info.json" PATH="$dev:$PATH" \
        just -f /usr/share/ublue-os/just/system.just -d / toggle-devmode >/dev/null 2>&1
    got=$(cat "$dev/switched" 2>/dev/null)
    want="bootc switch --enforce-container-sigpolicy ghcr.io/derlocke-ng/$to:stable"
    [ "$got" = "$want" ] && ok "ujust toggle-devmode: $from -> $to" || bad "ujust toggle-devmode on $from: got '$got', want '$want'"
done
rm -rf "$dev"
name=$(jq -r '."image-name"' /usr/share/ublue-os/image-info.json)
ref=$(jq -r '."image-ref"' /usr/share/ublue-os/image-info.json)
[ "$ref" = "ostree-image-signed:docker://ghcr.io/derlocke-ng/$name" ] && ok "image-info.json: $name, $ref" || bad "image-info.json: $name, $ref"

grep -q '^PRETTY_NAME="Phoenix Desktop' /usr/lib/os-release && ok "$(grep ^PRETTY_NAME= /usr/lib/os-release)" || bad "os-release does not name Phoenix Desktop"

# The signature check: key, rules, where the signatures are, the boot-time switch.
key=/usr/lib/pki/containers/phoenix-desktop.pub
openssl pkey -pubin -in "$key" -noout 2>/dev/null && ok "signing key $key" || bad "no readable public key at $key"
policy=/etc/containers/policy.json
for n in phoenix-desktop phoenix-desktop-dx phoenix-desktop-nvidia-open phoenix-desktop-dx-nvidia-open; do
    r=ghcr.io/derlocke-ng/$n
    jq -e --arg r "$r" --arg k "$key" '.transports.docker[$r] == [{type: "sigstoreSigned", keyPaths: [$k], signedIdentity: {type: "matchRepository"}}]' "$policy" >/dev/null \
        && ok "policy.json requires a signature for $r" || bad "policy.json has no signature rule for $r"
    grep -A1 -F "  $r:" /etc/containers/registries.d/phoenix-desktop.yaml | grep -q 'use-sigstore-attachments: true' \
        && ok "registries.d: sigstore attachments for $r" || bad "registries.d: no sigstore attachments for $r"
done
jq -e '.default == [{type: "reject"}]' "$policy" >/dev/null && ok "policy.json default stays reject" || bad "policy.json default changed"
[ -L /etc/systemd/system/multi-user.target.wants/phoenix-signed-updates.service ] \
    && ok "phoenix-signed-updates.service is enabled" || bad "phoenix-signed-updates.service is not enabled"

# phoenix-signed-updates against a stand-in for bootc: it switches only an
# unchecked phoenix-desktop image, in place, with the signature policy.
stub=$(mktemp -d)
cat > "$stub/bootc" <<'STUB'
#!/usr/bin/bash
if [ "$1" = status ]; then printf '%s\n' "$STUB_STATUS"; else echo "$*" >> "$STUB_CALLS"; fi
STUB
chmod +x "$stub/bootc"
signed_case() {  # image, signature ("" for none), expected bootc call ("" for none)
    local sig="" got
    [ -n "$2" ] && sig=",\"signature\":\"$2\""
    : > "$stub/calls"
    STUB_STATUS="{\"spec\":{\"image\":{\"image\":\"$1\",\"transport\":\"registry\"$sig}}}" STUB_CALLS="$stub/calls" \
        PATH="$stub:$PATH" /usr/libexec/phoenix-signed-updates >/dev/null 2>&1 || { bad "phoenix-signed-updates failed for $1 ${2:-unsigned}"; return; }
    got=$(cat "$stub/calls")
    [ "$got" = "$3" ] && ok "phoenix-signed-updates, $1 ${2:-without signature}: ${3:-no change}" \
        || bad "phoenix-signed-updates, $1 ${2:-without signature}: got '${got}', want '$3'"
}
signed_case ghcr.io/derlocke-ng/phoenix-desktop:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop-dx:stable insecure \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop-dx:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop-dx-nvidia-open:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop-dx-nvidia-open:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop:stable containerPolicy ""
signed_case ghcr.io/derlocke-ng/phoenix-desktop-other:stable "" ""
signed_case ghcr.io/ublue-os/bluefin:stable "" ""
# On a running system /sysroot is mounted read-only, and bootc writes the
# origin under it: the switch must still write there, and /sysroot must stay
# read-only for the rest of the system.
mkdir -p /sysroot && mount -t tmpfs -o ro tmpfs /sysroot
printf '#!/usr/bin/bash\nif [ "$1" = status ]; then printf "%%s\\n" "$STUB_STATUS"; else touch /sysroot/origin && echo "$*" >> "$STUB_CALLS"; fi\n' > "$stub/bootc"
signed_case ghcr.io/derlocke-ng/phoenix-desktop:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop:stable"
findmnt -n -o OPTIONS /sysroot | tr ',' '\n' | grep -qx ro && ok "phoenix-signed-updates leaves /sysroot read-only for the rest of the system" \
    || bad "phoenix-signed-updates left /sysroot writable for the rest of the system"
umount /sysroot
rm -rf "$stub"

exit "$fail"
INSIDE
