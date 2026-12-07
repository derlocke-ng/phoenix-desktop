#!/usr/bin/bash
# Only in the -t14amd images: what the TrackPoint of a ThinkPad T14 or P14s
# Gen 1 or 2 (AMD) needs to report smoothly.
#
#   the three kernel modules that kmods.sh built, placed ahead of the kernel's
#   own; this step runs before 30-initramfs.sh, so the boot image takes them too
#   system_files_t14amd/: the kernel argument that lets the touchpad leave PS/2
#   for SMBus, and the order in which the modules load
#   the certificate the modules are signed with, for enrolling on a computer
#   with Secure Boot (docs/thinkpad-amd.md)
set -euo pipefail

if [[ "${IMAGE_NAME}" != *-t14amd ]]; then
    echo "${IMAGE_NAME} is not a -t14amd image: nothing to do"
    exit 0
fi

cp -avf /ctx/system_files_t14amd/. /

kernels=(/usr/lib/modules/*/vmlinuz)
[ "${#kernels[@]}" -eq 1 ] || { echo "expected one kernel, found: ${kernels[*]}" >&2; exit 1; }
kver=$(basename "$(dirname "${kernels[0]}")")

built=/kmods/usr/lib/modules/${kver}/updates/phoenix-t14amd
dest=/usr/lib/modules/${kver}/updates/phoenix-t14amd
[ -d "${built}" ] || { echo "kmods.sh built no modules for ${kver}" >&2; exit 1; }
install -d "${dest}"
install -m 0644 "${built}"/*.ko.xz "${dest}/"
depmod -a "${kver}"

for m in i2c_piix4 rmi_core rmi_smbus; do
    f=$(modinfo -k "${kver}" -n "${m}")
    [[ "${f}" == */updates/phoenix-t14amd/* ]] || { echo "${m} still comes from ${f}" >&2; exit 1; }
    echo "${m}: ${f}, signed by: $(modinfo -k "${kver}" -F signer "${m}")"
done

# mokutil takes the certificate in DER form.
install -d /usr/lib/pki/phoenix-desktop
openssl x509 -in /ctx/module-signing.pem -outform DER -out /usr/lib/pki/phoenix-desktop/module-signing.der
