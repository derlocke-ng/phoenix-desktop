#!/usr/bin/bash
# Signs the kernel modules that kmods.sh built (the -t14amd images) and leaves
# them in /out, compressed as the kernel's own build installs them. It runs
# without a network, in a fresh copy of the base image, and runs nothing that
# the stage before it made: openssl writes the signature that the kernel's
# scripts/sign-file writes (CMS, then twelve bytes about it, then the mark).
#
# Without the key (the build secret kmod_signing_key) they stay unsigned, and a
# computer with Secure Boot does not load them; tests/check-image.sh says so.
set -euo pipefail

: "${IMAGE_NAME:?}"
built=${KMODS_BUILT:-/built}
out=${KMODS_OUT:-/out}
cert=${KMODS_CERT:-/ctx/module-signing.pem}
key=${KMODS_KEY:-/run/secrets/kmod_signing_key}

mkdir -p "${out}"
if [[ "${IMAGE_NAME}" != *-t14amd ]]; then
    echo "${IMAGE_NAME} has no kernel modules of its own"
    exit 0
fi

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

kernels=("${built}"/*/)
[ "${#kernels[@]}" -eq 1 ] && [ -d "${kernels[0]}" ] || { echo "expected modules for one kernel in ${built}: ${kernels[*]}" >&2; exit 1; }
kver=$(basename "${kernels[0]}")
# updates/ comes before the kernel's own modules when depmod picks one
dest=${out}/usr/lib/modules/${kver}/updates/phoenix-t14amd
mkdir -p "${dest}"
work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
for built_ko in "${kernels[0]}"*.ko; do
    ko=${work}/${built_ko##*/}
    cp "${built_ko}" "${ko}"
    if [ "${sign}" = yes ]; then
        openssl cms -sign -binary -noattr -nocerts -nosmimecap -md sha512 -signer "${cert}" -inkey "${key}" \
            -outform DER -in "${ko}" -out "${work}/signature"
        n=$(stat -c %s "${work}/signature")
        # struct module_signature: nothing but its kind (2, PKCS#7) and the signature's length, highest byte first
        {
            cat "${work}/signature"
            printf '\0\0\2\0\0\0\0\0'
            # shellcheck disable=SC2059 # the length is the format: four bytes
            printf "$(printf '\\x%02x\\x%02x\\x%02x\\x%02x' $((n >> 24 & 255)) $((n >> 16 & 255)) $((n >> 8 & 255)) $((n & 255)))"
            printf '~Module signature appended~\n'
        } >> "${ko}"
    fi
    xz --check=crc32 --lzma2=dict=1MiB -f "${ko}"
    install -m 0644 "${ko}.xz" "${dest}/"
done
ls -l "${dest}"
