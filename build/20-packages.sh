#!/usr/bin/bash
# The packages this image adds to Bluefin.
#
#   clevis, clevis-luks  bind a LUKS disk to Tang servers, with the tang and sss
#                        pins (sss combines several Tang servers into one rule)
#   clevis-dracut        the same in the boot image, so the disk opens before
#                        the system starts (see 30-initramfs.sh)
#   kanidm-unixd-clients logins with the accounts of a Kanidm server
#
# And for the desktop:
#
#   gparted              a partition editor
#   nextcloud-client     keeps folders in step with a Nextcloud server; brings
#                        its extension for the Files app with it
#   papirus-icon-theme-dark
#                        the Papirus icon themes; installed, not turned on
#   ntsync-autoload      loads the kernel's ntsync module at every start, which
#                        Wine and Proton use to run Windows programs faster
set -euo pipefail

dnf5 install -y clevis clevis-luks clevis-dracut
dnf5 install -y gparted nextcloud-client papirus-icon-theme-dark ntsync-autoload

# Fedora has no Kanidm package. Kanidm's own guide (installing_client_tools)
# points Fedora to the openSUSE Build Service project network:idm; dnf checks
# the packages against that project's signing key. The project builds
# for a Fedora release some time after it comes out, so take this release's
# repository, or the one before. The repository is only used here: the file is
# removed again, and the computer gets newer Kanidm packages with the image.
fedora=$(rpm -E %fedora)
repo=/etc/yum.repos.d/network:idm.repo
for v in "${fedora}" "$((fedora - 1))"; do
    if curl -fsL --retry 3 -o "${repo}" \
        "https://download.opensuse.org/repositories/network:/idm/Fedora_${v}/network:idm.repo"; then
        echo "Kanidm from network:idm, Fedora_${v}"
        break
    fi
    echo "network:idm has no Fedora_${v} repository"
    rm -f "${repo}"
done
[ -f "${repo}" ] || { echo "network:idm has no repository for Fedora ${fedora} or $((fedora - 1))" >&2; exit 1; }
dnf5 install -y --setopt=install_weak_deps=False kanidm-unixd-clients
rm -f "${repo}"

# The parts the boot image and the logins need must be present.
for f in clevis-decrypt-tang clevis-decrypt-sss clevis-luks-bind kanidm_unixd kanidm_unixd_tasks; do
    command -v "${f}" >/dev/null || { echo "missing after install: ${f}" >&2; exit 1; }
done
kanidm_unixd --version
