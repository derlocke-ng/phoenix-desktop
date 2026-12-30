#!/usr/bin/bash
# The packages this image adds to Bluefin.
#
#   clevis, clevis-luks  bind a LUKS disk to Tang servers, with the tang and sss
#                        pins (sss combines several Tang servers into one rule)
#   clevis-dracut        the same in the boot image, so the disk opens before
#                        the system starts (see 30-initramfs.sh)
#   kanidm-unixd-clients logins with the accounts of a Kanidm server
#   fapolicyd            which programs a person may run: installed, not turned on;
#                        Kiwi's machine agent turns it on for a managed desktop's
#                        roles (people, tech, admins)
#
# And for the desktop:
#
#   gparted              a partition editor
#   btop                 shows what the computer is busy with, in a terminal
#   veracrypt            opens and creates VeraCrypt's encrypted volumes
#   nextcloud-client     keeps folders in step with a Nextcloud server; brings
#                        its extension for the Files app with it
#   papirus-icon-theme-dark
#                        the Papirus icon themes; installed, not turned on
#   ntsync-autoload      loads the kernel's ntsync module at every start, which
#                        Wine and Proton use to run Windows programs faster
set -euo pipefail

dnf5 install -y clevis clevis-luks clevis-dracut
dnf5 install -y fapolicyd fapolicyd-selinux
systemctl disable fapolicyd.service
dnf5 install -y gparted btop nextcloud-client papirus-icon-theme-dark ntsync-autoload
# Files asks every cloud client over D-Bus for its folders, and that started the Nextcloud client: a new user who opened
# Files got its login window, and an autostart entry with it. Without this file only a client that runs is asked, and one
# that is set up runs from the login on.
rm /usr/share/dbus-1/services/com.nextcloudgmbh.Nextcloud.service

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

# Fedora has no VeraCrypt package either. VeraCrypt publishes packages for
# Fedora with its releases on GitHub, and for a new Fedora release only some
# time after it comes out. So take the newest release, in its build for this
# Fedora release or for one of the two before. The package must carry a good
# signature of VeraCrypt's key, veracrypt.asc in this folder, which is known by
# the fingerprint on veracrypt.io's download page.
veracrypt_fingerprint=5069A233D55A0EEB174A5FC3821ACD02680D16DE
releases=https://github.com/veracrypt/VeraCrypt/releases
work=$(mktemp -d)
tag=$(curl -fsSLI --retry 3 -o /dev/null -w '%{url_effective}' "${releases}/latest")
tag=${tag##*/}
version=${tag#VeraCrypt_}
[[ "${version}" =~ ^[0-9]+(\.[0-9]+)+$ ]] || { echo "VeraCrypt's newest release has an unexpected name: ${tag}" >&2; exit 1; }
package=
for v in "${fedora}" "$((fedora - 1))" "$((fedora - 2))"; do
    name=veracrypt-${version}-Fedora-${v}-x86_64.rpm
    if curl -fsSL --retry 3 -o "${work}/${name}" "${releases}/download/${tag}/${name}"; then
        echo "VeraCrypt ${version}, built for Fedora ${v}"
        package=${work}/${name}
        break
    fi
    echo "VeraCrypt ${version} has no build for Fedora ${v}"
done
[ -n "${package}" ] || { echo "VeraCrypt ${version} has no build for Fedora ${fedora} or the two before" >&2; exit 1; }
curl -fsSL --retry 3 -o "${package}.sig" "${releases}/download/${tag}/${package##*/}.sig"
export GNUPGHOME=${work}/gnupg
install -d -m 0700 "${GNUPGHOME}"
gpg --batch --quiet --import /ctx/build/veracrypt.asc
[ "$(gpg --batch --with-colons --list-keys | awk -F: '$1 == "fpr" { print $10; exit }')" = "${veracrypt_fingerprint}" ] \
    || { echo "build/veracrypt.asc is not VeraCrypt's key" >&2; exit 1; }
gpg --batch --verify "${package}.sig" "${package}"
dnf5 install -y --setopt=install_weak_deps=False "${package}"
gpgconf --kill all 2>/dev/null || true
unset GNUPGHOME
rm -rf "${work}"

# The parts the boot image and the logins need must be present.
for f in clevis-decrypt-tang clevis-decrypt-sss clevis-luks-bind kanidm_unixd kanidm_unixd_tasks; do
    command -v "${f}" >/dev/null || { echo "missing after install: ${f}" >&2; exit 1; }
done
kanidm_unixd --version
veracrypt --text --version
