#!/usr/bin/bash
# Builds the boot image (initramfs) again, now with clevis and its tang and sss
# pins (system_files/usr/lib/dracut/dracut.conf.d/90-phoenix-clevis.conf). The
# tang pin brings the network into the boot image; the kernel arguments in
# system_files/usr/lib/bootc/kargs.d/ start it.
#
# The same call as Bluefin's own build step (build_files/base/19-initramfs.sh
# in ublue-os/bluefin): a generic boot image for any hardware, with ostree.
set -euo pipefail

kernels=(/usr/lib/modules/*/vmlinuz)
[ "${#kernels[@]}" -eq 1 ] || { echo "expected one kernel, found: ${kernels[*]}" >&2; exit 1; }
kver=$(basename "$(dirname "${kernels[0]}")")

# dracut reports an error for /root, a link to var/roothome, which exists only
# on a running system. Bluefin's own boot image has no /root either.
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "${kver}" --reproducible --add ostree \
    -f "/usr/lib/modules/${kver}/initramfs.img"
chmod 0600 "/usr/lib/modules/${kver}/initramfs.img"
