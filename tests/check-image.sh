#!/usr/bin/bash
# Checks a built image: the packages, clevis and the network in its boot image,
# the kernel arguments, and the Kanidm client. Runs the checks inside the image,
# without network.
#
#   tests/check-image.sh localhost/phoenix-desktop:stable
set -euo pipefail

image=${1:?usage: $0 IMAGE}

podman run --rm -i --network none --entrypoint /usr/bin/bash "${image}" -s <<'INSIDE'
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

grep -qF 'IMAGE_BASE_NAME="${IMAGE_NAME%-dx}"' /usr/share/ublue-os/just/system.just \
    && ok "ujust toggle-devmode takes the image name without -dx" \
    || bad "ujust toggle-devmode: Bluefin changed the line build/10-image-info.sh replaces"
name=$(jq -r '."image-name"' /usr/share/ublue-os/image-info.json)
ref=$(jq -r '."image-ref"' /usr/share/ublue-os/image-info.json)
[ "$ref" = "ostree-image-signed:docker://ghcr.io/derlocke-ng/$name" ] && ok "image-info.json: $name, $ref" || bad "image-info.json: $name, $ref"

grep -q '^PRETTY_NAME="Phoenix Desktop' /usr/lib/os-release && ok "$(grep ^PRETTY_NAME= /usr/lib/os-release)" || bad "os-release does not name Phoenix Desktop"

exit "$fail"
INSIDE
