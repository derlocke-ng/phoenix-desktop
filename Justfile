# Build and check the image locally, with the same commands CI runs.
#
#   just build              phoenix-desktop on phoenix-base:stable
#   just build dx           phoenix-desktop-dx on phoenix-base-dx:stable
#   just build nvidia       phoenix-desktop-nvidia-open on bluefin-nvidia-open:stable
#   just build dx-nvidia    phoenix-desktop-dx-nvidia-open on bluefin-dx-nvidia-open:stable
#   just build t14amd       phoenix-desktop-t14amd on phoenix-base:stable
#   just build dx-t14amd    phoenix-desktop-dx-t14amd on phoenix-base-dx:stable
#   just check [variant]    the checks in tests/check-image.sh
#   just check-signature [variant] [ref]
#                           the published image's signature, with the image's rules
#   just size [variant]     the image's size next to its base
#
# The -t14amd images carry kernel modules of their own. `just build` signs them
# when KMOD_SIGNING_KEY holds the private key (PEM) that belongs to
# module-signing.pem, as it does in CI; without it they are built unsigned.

vendor := "derlocke-ng"
tag := "stable"

[private]
default:
    @just --list

# The image name and its base for a variant: our own (docs/own-base.md), and Bluefin's for NVIDIA, which ours has not ("", dx, nvidia, dx-nvidia, t14amd, dx-t14amd).
[private]
names variant="":
    #!/usr/bin/bash
    set -euo pipefail
    case "{{ variant }}" in
        "") echo "phoenix-desktop ghcr.io/{{ vendor }}/phoenix-base:{{ tag }}" ;;
        dx) echo "phoenix-desktop-dx ghcr.io/{{ vendor }}/phoenix-base-dx:{{ tag }}" ;;
        nvidia) echo "phoenix-desktop-nvidia-open ghcr.io/ublue-os/bluefin-nvidia-open:{{ tag }}" ;;
        dx-nvidia) echo "phoenix-desktop-dx-nvidia-open ghcr.io/ublue-os/bluefin-dx-nvidia-open:{{ tag }}" ;;
        t14amd) echo "phoenix-desktop-t14amd ghcr.io/{{ vendor }}/phoenix-base:{{ tag }}" ;;
        dx-t14amd) echo "phoenix-desktop-dx-t14amd ghcr.io/{{ vendor }}/phoenix-base-dx:{{ tag }}" ;;
        *) echo "unknown variant: {{ variant }} (use nothing, dx, nvidia, dx-nvidia, t14amd or dx-t14amd)" >&2; exit 1 ;;
    esac

# Build the image as localhost/<name>:stable.
build variant="":
    #!/usr/bin/bash
    set -euo pipefail
    read -r name base < <(just names "{{ variant }}")
    labels=(
        --label "org.opencontainers.image.title=${name}"
        --label "org.opencontainers.image.description=Bluefin with clevis in its boot image and the Kanidm client, for computers in a Kiwi Network"
        --label "org.opencontainers.image.source=https://github.com/{{ vendor }}/phoenix-desktop"
        --label "org.opencontainers.image.url=https://github.com/{{ vendor }}/phoenix-desktop"
        --label "org.opencontainers.image.vendor={{ vendor }}"
        --label "org.opencontainers.image.licenses=Apache-2.0"
        --label "org.opencontainers.image.created=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        --label "org.opencontainers.image.version={{ tag }}.$(date -u +%Y%m%d)"
    )
    if [ -z "$(git status --porcelain)" ]; then
        labels+=(--label "org.opencontainers.image.revision=$(git rev-parse HEAD)")
    fi
    secret=()
    if [[ "${name}" == *-t14amd ]] && [ -n "${KMOD_SIGNING_KEY:-}" ]; then
        secret=(--secret id=kmod_signing_key,env=KMOD_SIGNING_KEY)
    fi
    podman build --pull=newer \
        --build-arg "BASE_IMAGE=${base}" \
        --build-arg "IMAGE_NAME=${name}" \
        --build-arg "IMAGE_VENDOR={{ vendor }}" \
        "${secret[@]}" \
        "${labels[@]}" \
        --tag "localhost/${name}:{{ tag }}" \
        --file Containerfile .

# Run the image checks (packages, boot image, kernel arguments, Kanidm, the -t14amd modules).
check variant="":
    #!/usr/bin/bash
    set -euo pipefail
    read -r name base < <(just names "{{ variant }}")
    tests/check-image.sh "localhost/${name}:{{ tag }}"

# Check a published image's signature with the local image's rules (needs network).
check-signature variant="" ref="":
    #!/usr/bin/bash
    set -euo pipefail
    read -r name base < <(just names "{{ variant }}")
    ref="{{ ref }}"
    tests/check-signature.sh "localhost/${name}:{{ tag }}" "${ref:-ghcr.io/{{ vendor }}/${name}:{{ tag }}}"

# Show the image's size next to its base (both must be local).
size variant="":
    #!/usr/bin/bash
    set -euo pipefail
    read -r name base < <(just names "{{ variant }}")
    for i in "${base}" "localhost/${name}:{{ tag }}"; do
        podman image inspect --format "{{{{.Size}}}} ${i}" "${i}" |
            awk '{ printf "%8.2f GB  %s\n", $1 / 1e9, $2 }'
    done
