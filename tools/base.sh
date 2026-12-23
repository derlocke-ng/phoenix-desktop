#!/usr/bin/bash
# Builds phoenix-desktop's own base: what ghcr.io/ublue-os/bluefin and bluefin-dx are, from Fedora itself. Four steps: Fedora's newest
# image with every package Fedora released since, Universal Blue's recipe (ublue-main/), Bluefin's (bluefin/), ours (base/).
#
#   tools/base.sh build [dx]      localhost/phoenix-base:stable, or phoenix-base-dx
#   tools/base.sh chunk [dx]      the same image cut into layers by package (tag chunked): an update then brings only the
#                                 layers whose packages changed, and not one of several GB. PREVIOUS=IMAGE keeps its cut
#   tools/base.sh compare [dx]    its packages next to those of the image Universal Blue publishes
#   tools/base.sh mirror          two images of theirs the recipe copies files from (wallpapers, brew), kept beside ours
#
# Without Universal Blue's servers (they do not answer, or UBLUE=gone for a drill) the recipes are changed by base/alone.py: Fedora's own
# kernel and updater, and everything else as before.
#
# The kernel is Fedora's, with Universal Blue's modules, and never signed here: Secure Boot and anti-cheat programs know
# their keys, not ours (docs/own-base.md).
set -euo pipefail
cd "$(dirname "$0")/.."
ublue=ghcr.io/ublue-os
mirror=${MIRROR:-ghcr.io/derlocke-ng/phoenix-mirror}
flavor=${2:-}
case "$flavor" in "" | dx) ;; *) echo "base.sh: nothing or dx, not $flavor" >&2; exit 2 ;; esac
name=phoenix-base${flavor:+-$flavor} theirs=bluefin${flavor:+-$flavor}

# cosign: the one here, or the project's own image at a fixed digest (the one bluefin/Containerfile uses)
if ! command -v cosign >/dev/null; then
    cosign() {
        podman run --rm -v "$PWD/bluefin/cosign.pub:/w/bluefin/cosign.pub:ro,z" -v "$PWD/base/keys:/w/base/keys:ro,z" -w /w \
            "$(sed -n 's/^FROM \(ghcr.io\/sigstore\/cosign\/cosign:[^ ]*\) AS cosign$/\1/p' bluefin/Containerfile)" \
            "$@"
    }
fi
try() { local n; for n in 1 2 3; do "$@" && return 0; sleep $((n * 5)); done; return 1; }
pinned() { # NAME: the digest bluefin/image-versions.yml pins
    awk -v n="$1" '$1 == "-" && $2 == "name:" {on = ($3 == n)} on && $1 == "digest:" {print $2; exit}' bluefin/image-versions.yml
}
signed() { # IMAGE: signed with Universal Blue's key, or nothing is built from it. DIGEST: the very one that was checked
    case $1 in
    *@*) DIGEST=${1##*@} ;;
    *) DIGEST=$(try skopeo inspect "docker://$1" | jq -r '.Digest // empty') || DIGEST="" ;;
    esac
    [[ $DIGEST == sha256:* ]] || { echo "base.sh: $1 does not answer" >&2; exit 1; }
    local image=${1%@*}
    try cosign verify --key bluefin/cosign.pub "${image%:*}@$DIGEST" >/dev/null || { echo "base.sh: $1 ($DIGEST) is not signed by Universal Blue" >&2; exit 1; }
    echo "signed by Universal Blue: $1 ($DIGEST)"
}
exactly() { # IMAGE: their recipe copies it by its tag, which may be another image by then; from here on the one just checked
    local f=$recipes/bluefin/build_files/base/03-install-kernel-akmods.sh n
    n=$(grep -cE "docker://ghcr\.io/ublue-os/$1:.* dir:" "$f")
    [ "$n" = 1 ] || { echo "base.sh: 03-install-kernel-akmods.sh takes $1 in $n places: it has another form now" >&2; exit 1; }
    sed -i -E "s#docker://ghcr\.io/ublue-os/$1:.* dir:#docker://ghcr.io/ublue-os/$1@$DIGEST dir:#" "$f"
}

case "${1:-}" in
build)
    fedora=$(sed -n 's/^ *- name: silverblue-main-\([0-9]*\)$/\1/p' bluefin/image-versions.yml | sort -n | tail -1)
    # (Bluefin names the Fedora release. When nobody does any more, base/fedora-release does: one number)
    [ ! -s base/fedora-release ] || fedora=$(cat base/fedora-release)
    wallpapers=$(pinned bluefin-wallpapers-gnome) brew=$(pinned brew)
    [ -n "$fedora" ] && [ -n "$wallpapers" ] && [ -n "$brew" ] || { echo "base.sh: image-versions.yml has another form now" >&2; exit 1; }
    from_wallpapers=$ublue/bluefin-wallpapers-gnome from_brew=$ublue/brew kernel="" without=""
    # (built from a copy of the recipes: theirs stay as they came)
    recipes=$(mktemp -d); trap 'rm -rf "$recipes"' EXIT
    cp -a bluefin ublue-main "$recipes/"
    python3 base/login.py "$recipes"
    if [ "${UBLUE:-}" != gone ]; then
        kernel=$(try skopeo inspect "docker://$ublue/akmods:coreos-stable-$fedora" | jq -r '.Labels["ostree.linux"]') || kernel=""
        mkernel=$(try skopeo inspect "docker://$ublue/akmods:main-$fedora" | jq -r '.Labels["ostree.linux"]') || mkernel=""
        [ -n "$kernel" ] && [ -n "$mkernel" ] || { echo "::warning::Universal Blue's kernel images do not answer: built with Fedora's kernel, without them"; UBLUE=gone; }
    fi
    if [ "${UBLUE:-}" = gone ]; then
        python3 base/alone.py "$recipes"
        from_wallpapers=${MIRROR_WALLPAPERS:-$mirror} from_brew=${MIRROR_BREW:-$mirror} without=", without Universal Blue's servers"
    fi
    # 1. Fedora, from Fedora: never the image Bluefin pins, which stands still when Bluefin does
    start=""
    while read -r image key; do
        digest=$(try skopeo inspect "docker://$image:$fedora" 2>/dev/null | jq -r .Digest) || continue
        if try cosign verify --new-bundle-format=false --key "$key" "$image@$digest" >/dev/null 2>&1; then start=$image@$digest; break; fi
        echo "base.sh: $image is not signed with $key: not taken" >&2
    done < <(grep -v '^#' base/fedora-images)
    [ -n "$start" ] || { echo "base.sh: no image of Fedora's answers with a signature that fits (base/fedora-images)" >&2; exit 1; }
    echo "signed by Fedora: $start"
    podman build --build-arg "FROM=$start" --tag "localhost/fedora:$fedora" --file base/Containerfile.fedora base
    # 2. Universal Blue's recipe, with the kernel its modules are made for
    if [ "${UBLUE:-}" = gone ]; then
        kernel=$(podman run --rm --network none --entrypoint rpm "localhost/fedora:$fedora" -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core); mkernel=$kernel
    else
        signed "$ublue/akmods:main-$fedora"; main_akmods=$DIGEST
    fi
    akmods=(); [ -z "${main_akmods:-}" ] || akmods=(--build-arg "AKMODS_DIGEST=$main_akmods")
    secret=(); [ -z "${GITHUB_TOKEN:-}" ] || secret=(--secret id=GITHUB_TOKEN,env=GITHUB_TOKEN)
    podman build --pull=missing --build-arg IMAGE_NAME=silverblue --build-arg BASE_IMAGE=localhost/fedora --build-arg "FEDORA_MAJOR_VERSION=$fedora" \
        --build-arg "KERNEL_VERSION=$mkernel" "${akmods[@]}" "${secret[@]}" --tag "localhost/fedora-main:$fedora" "$recipes/ublue-main"
    base=$(podman inspect "localhost/fedora-main:$fedora" --format '{{.Digest}}')
    # 3. Bluefin's
    if [ "${UBLUE:-}" != gone ]; then
        signed "$ublue/akmods:coreos-stable-$fedora-$kernel"; exactly akmods
        signed "$ublue/akmods-zfs:coreos-stable-$fedora-$kernel"; exactly akmods-zfs
        if [[ $flavor == *nvidia* ]]; then signed "$ublue/akmods-nvidia-open:coreos-stable-$fedora-$kernel"; exactly akmods-nvidia-open; fi
        signed "$ublue/bluefin-wallpapers-gnome:latest@$wallpapers"
    fi
    version=$fedora.$(date -u +%Y%m%d)
    from=$(grep -v '^#' bluefin/UPSTREAM | head -1 | cut -d' ' -f2)
    echo "$name $version: Fedora $fedora, kernel $kernel, Bluefin's recipe at ${from:0:12}$without"
    labels=(--label "org.opencontainers.image.title=$name" --label "org.opencontainers.image.version=$version"
        --label "org.opencontainers.image.description=The base of phoenix-desktop, built from the sources of Universal Blue's Bluefin Classic"
        --label org.opencontainers.image.source=https://github.com/derlocke-ng/phoenix-desktop
        --label org.opencontainers.image.vendor=derlocke-ng --label org.opencontainers.image.licenses=Apache-2.0
        --label "org.opencontainers.image.created=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        --label "ostree.linux=$kernel" --label containers.bootc=1)
    podman build --pull=missing \
        --build-arg "IMAGE_FLAVOR=$flavor" --build-arg AKMODS_FLAVOR=coreos-stable --build-arg BASE_IMAGE_NAME=silverblue \
        --build-arg BASE_IMAGE=localhost/fedora-main --build-arg "BASE_IMAGE_SHA=$base" --build-arg "WALLPAPERS_IMAGE_SHA=$wallpapers" --build-arg "BREW_IMAGE_SHA=$brew" \
        --build-arg "WALLPAPERS_IMAGE=$from_wallpapers" --build-arg "BREW_IMAGE=$from_brew" \
        --build-arg "FEDORA_MAJOR_VERSION=$fedora" --build-arg "IMAGE_NAME=$name" --build-arg IMAGE_VENDOR=derlocke-ng \
        --build-arg "KERNEL=$kernel" --build-arg "VERSION=$version" --build-arg UBLUE_IMAGE_TAG=stable \
        --build-arg "SHA_HEAD_SHORT=$(git rev-parse --short HEAD)" \
        "${secret[@]}" --tag "localhost/$name:built" --file "$recipes/bluefin/Containerfile" "$recipes/bluefin"
    podman build --build-arg "BUILT=localhost/$name:built" "${labels[@]}" --tag "localhost/$name:stable" --file base/Containerfile base
    ;;
mirror)
    # (the same digests as theirs: the recipe names them by digest, so it takes them from either place)
    for x in "bluefin-wallpapers-gnome wallpapers" "brew brew"; do
        read -r image tag <<< "$x"; d=$(pinned "$image")
        signed "$ublue/$image@$d"
        skopeo copy --preserve-digests --all "docker://$ublue/$image@$d" "docker://$mirror:$tag-${d:7:12}"
    done
    ;;
chunk)
    # rpm-ostree's own tool, the one in the image itself. It needs the containers' storage and room for one more copy
    root=$(podman info --format '{{.Store.GraphRoot}}')
    previous=(); [ -z "${PREVIOUS:-}" ] || previous=(--previous-build "docker://$PREVIOUS")
    podman run --rm --privileged --security-opt label=disable -v "$root:/var/lib/containers/storage" -v /var/tmp:/var/tmp \
        --entrypoint rpm-ostree "localhost/$name:stable" compose build-chunked-oci --bootc --format-version=2 --max-layers 96 \
        "${previous[@]}" --from "localhost/$name:stable" --output "containers-storage:localhost/$name:chunked"
    podman inspect "localhost/$name:chunked" --format '{{len .RootFS.Layers}} layers'
    # nothing may be lost on the way: the same packages, the same numbers, and an image bootc takes
    list() { podman run --rm --network none --entrypoint bash "localhost/$name:$1" -c 'rpm -qa | sort; cat /usr/lib/passwd /usr/lib/group'; }
    cmp <(list stable) <(list chunked) || { echo "base.sh: the cut image is not the same system" >&2; exit 1; }
    podman run --rm --network none --entrypoint bootc "localhost/$name:chunked" container lint
    ;;
compare)
    work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
    podman run --rm --network none --entrypoint rpm "localhost/$name:stable" -qa --qf '%{NAME} %{VERSION}-%{RELEASE}\n' | sort -u > "$work/ours"
    # (their image carries its package list in a label: nothing of it has to be pulled)
    try skopeo inspect "docker://$ublue/$theirs:stable" > "$work/theirs.json"
    python3 - "$work" "$theirs" <<'PY'
import json, sys
work, theirs = sys.argv[1:]
d = json.load(open(work + "/theirs.json"))
info = json.loads(d["Labels"]["dev.hhd.rechunk.info"])
t = {k: v for k, v in info["packages"].items()}
o = {}
for line in open(work + "/ours"):
    n, v = line.split(" ", 1); o.setdefault(n, v.strip())
missing, more = sorted(set(t) - set(o)), sorted(set(o) - set(t) - {"gpg-pubkey"})
other = sorted(n for n in set(t) & set(o) if t[n].split(":")[-1] != o[n])
print("%s %s has %d packages, ours %d" % (theirs, info.get("uniq"), len(t), len(o)))
print("only in theirs (%d): %s" % (len(missing), " ".join(missing) or "none"))
print("only in ours (%d): %s" % (len(more), " ".join(more) or "none"))
print("another version (%d):" % len(other))
for n in other[:60]: print("  %s: theirs %s, ours %s" % (n, t[n], o[n]))
# a few come and go between their build and ours, when Universal Blue changes what lies below both (15 December 2026: 12 wallpaper,
# font and KDE packages). Many missing ones mean that a step of the build did nothing: that fails
if len(missing) > len(t) * 0.02:
    sys.exit("more than 2 %% of %s's packages are missing: this is not the same system" % theirs)
PY
    ;;
*) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
