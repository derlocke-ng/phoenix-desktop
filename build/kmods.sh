#!/usr/bin/bash
# Builds the kernel modules of the -t14amd images. The Containerfile runs it in
# a build stage of its own (kmods); 25-t14amd.sh copies the result into the
# image. For the other images it leaves /out empty.
#
# On a ThinkPad T14 or P14s Gen 1 or 2 with an AMD processor, the TrackPoint
# reports through the Synaptics touchpad. The stock kernel leaves that touchpad
# on PS/2, where the TrackPoint reports about 30 times a second and the pointer
# stutters. Three modules are built again from the kernel's own source, with
# patches that are not in the kernel yet:
#
#   i2c-piix4  SMBus Host Notify on AMD's SMBus controller; without it the
#              touchpad cannot leave PS/2
#   rmi_smbus  a pause after resume, before the touchpad is set up again
#   rmi_core   hands the TrackPoint's reports on every 10 ms, instead of in
#              the uneven rhythm the touchpad's interrupts give them
#
# The first two patches are from orospakr/thinkpad-t14-amd-touchpad, the third
# is from Paul-Eau/smoother-trackpoint-fix; each is taken at a fixed commit. The
# source is that of the image's own kernel version, from kernel.org.
#
# With the signing key (the build secret kmod_signing_key) the modules are
# signed with it, which a computer with Secure Boot needs. Without the key they
# are built unsigned; tests/check-image.sh says which it was.
set -euo pipefail

: "${IMAGE_NAME:?}"
out=${KMODS_OUT:-/out}
cert=${KMODS_CERT:-/ctx/module-signing.pem}
key=${KMODS_KEY:-/run/secrets/kmod_signing_key}

mkdir -p "${out}"
if [[ "${IMAGE_NAME}" != *-t14amd ]]; then
    echo "${IMAGE_NAME} has no kernel modules of its own"
    exit 0
fi

touchpad_repo=https://github.com/orospakr/thinkpad-t14-amd-touchpad
touchpad_commit=3bb314ccb96cfb37df7b27a15434bc5198b8d6da # v0.2.4
smoother_repo=https://github.com/Paul-Eau/smoother-trackpoint-fix
smoother_commit=db24710d8316f42acf063d5c2768d681849414f6
patches=(
    touchpad/patches/0001-i2c-piix4-add-SMBus-Host-Notify-through-the-ASF-target-block-on-SMB0001-platforms.patch
    touchpad/patches/0002-Input-synaptics-rmi4-let-the-device-settle-after-the-PS2-reset-on-SMBus-resume.patch
    smoother/patches/kernel/0002-input-rmi4-f03-rx-pacing.patch
)
modules=(
    drivers/i2c/busses/i2c-piix4
    drivers/input/rmi4/rmi_core
    drivers/input/rmi4/rmi_smbus
)

kernels=(/usr/lib/modules/*/vmlinuz)
[ "${#kernels[@]}" -eq 1 ] || { echo "expected one kernel, found: ${kernels[*]}" >&2; exit 1; }
kver=$(basename "$(dirname "${kernels[0]}")")
kbuild=/usr/lib/modules/${kver}/build

# The -dx images carry the kernel's headers and a compiler; the others get them
# here, in this stage only.
declare -A package=(
    [gcc]=gcc [make]=make [patch]=patch [git]=git-core [xz]=xz
    [openssl]=openssl [strip]=binutils [curl]=curl [tar]=tar
)
missing=()
[ -e "${kbuild}/Makefile" ] || missing+=("kernel-devel-${kver}")
for tool in "${!package[@]}"; do
    command -v "${tool}" >/dev/null || missing+=("${package[${tool}]}")
done
if [ "${#missing[@]}" -gt 0 ]; then
    dnf5 install -y --setopt=install_weak_deps=False "${missing[@]}"
fi
[ -e "${kbuild}/Makefile" ] || { echo "no kernel headers for ${kver} at ${kbuild}" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
cd "${work}"

# Takes one commit of a repository; git checks the content against the commit's
# hash.
fetch() {
    local repo=$1 commit=$2 dir=$3
    git init -q "${dir}"
    git -C "${dir}" fetch -q --depth 1 "${repo}" "${commit}"
    git -C "${dir}" -c advice.detachedHead=false checkout -q FETCH_HEAD
    [ "$(git -C "${dir}" rev-parse HEAD)" = "${commit}" ]
}
fetch "${touchpad_repo}" "${touchpad_commit}" touchpad
fetch "${smoother_repo}" "${smoother_commit}" smoother

# The kernel's source for these three modules. Fedora's 7.2.11-300.fc45.x86_64
# is kernel.org's 7.2.11, and its 7.3.0 is kernel.org's 7.3.
upstream=${kver%%-*}
tarball=linux-${upstream%.0}.tar.xz
site=https://cdn.kernel.org/pub/linux/kernel/v${upstream%%.*}.x
curl -fsSL --retry 5 --retry-all-errors -o "${tarball}" "${site}/${tarball}"
curl -fsSL --retry 5 --retry-all-errors "${site}/sha256sums.asc" | grep " ${tarball}\$" > sha256sums
sha256sum -c sha256sums
mkdir src
tar -xJf "${tarball}" -C src --strip-components=1 --wildcards \
    'linux-*/drivers/input/rmi4/*' 'linux-*/drivers/i2c/busses/i2c-piix4.[ch]'
rm "${tarball}"

# drivers/input/rmi4 keeps the kernel's own Makefile, so rmi_core is put
# together as the kernel's configuration says.
echo 'obj-m += drivers/i2c/busses/ drivers/input/rmi4/' > src/Makefile
echo 'obj-m := i2c-piix4.o' > src/drivers/i2c/busses/Makefile

# A patch that no longer fits the kernel's source stops the build here.
for p in "${patches[@]}"; do
    echo "patch ${p##*/}"
    patch -d src -p1 -F0 --no-backup-if-mismatch -i "${work}/${p}"
done

make -C "${kbuild}" M="${work}/src" -j"$(nproc)" modules

sign=no
if [ -s "${key}" ]; then
    if [ "$(openssl pkey -in "${key}" -pubout | sha256sum)" != "$(openssl x509 -in "${cert}" -pubkey -noout | sha256sum)" ]; then
        echo "the signing key does not belong to ${cert##*/}" >&2
        exit 1
    fi
    sign=yes
else
    echo "::warning::no signing key: the modules of ${IMAGE_NAME} are unsigned, and a computer with Secure Boot will not load them"
fi

# Stripped, signed and compressed the way the kernel's own build installs its
# modules (scripts/Makefile.modinst). updates/ comes before the kernel's own
# modules when depmod picks one.
dest=${out}/usr/lib/modules/${kver}/updates/phoenix-t14amd
mkdir -p "${dest}"
for m in "${modules[@]}"; do
    ko=src/${m}.ko
    modinfo -F vermagic "${ko}" | grep -q "^${kver} " || { echo "${ko} is not built for ${kver}" >&2; exit 1; }
    strip --strip-debug "${ko}"
    if [ "${sign}" = yes ]; then
        "${kbuild}/scripts/sign-file" sha512 "${key}" "${cert}" "${ko}"
    fi
    xz --check=crc32 --lzma2=dict=1MiB -f "${ko}"
    install -m 0644 "${ko}.xz" "${dest}/"
done
ls -l "${dest}"
