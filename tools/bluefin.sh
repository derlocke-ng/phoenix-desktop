#!/usr/bin/bash
# Bluefin Classic's build, kept in this repository under bluefin/: everything that makes ghcr.io/ublue-os/bluefin and
# bluefin-dx out of Universal Blue's silverblue-main. With it phoenix-desktop can be built on a base of its own (base/,
# docs/own-base.md), also when Bluefin Classic is no longer built.
#
#   tools/bluefin.sh update [COMMIT]   takes over that commit of ublue-os/bluefin (default: its newest), with the GNOME
#                                      extensions its submodules name, as files; bluefin/UPSTREAM says which
#   tools/bluefin.sh diff              what is newer there: the commits since ours that touch the build
#
# Nothing in bluefin/ is edited by hand: what is ours stands in base/ and is laid over it.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=https://github.com/ublue-os/bluefin
# what the build reads; their workflows, docs and ISO settings stay out
parts=(Containerfile build_files system_files image-versions.yml LICENSE NOTICE.common cosign.pub)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

case "${1:-}" in
update)
    git clone -q "${BLUEFIN_MIRROR:-$repo}" "$work/src"
    commit=$(git -C "$work/src" rev-parse "${2:-HEAD}")
    git -C "$work/src" checkout -q "$commit"
    new="$work/new"; mkdir "$new"
    for p in "${parts[@]}"; do
        if [ -e "$work/src/$p" ]; then cp -a "$work/src/$p" "$new/"; else echo "bluefin.sh: $p is not there any more" >&2; exit 1; fi
    done
    {
        echo "# taken over by tools/bluefin.sh; not edited by hand"
        echo "$repo $commit $(git -C "$work/src" log -1 --format=%cs)"
        git -C "$work/src" ls-tree -r "$commit" | awk '$2 == "commit" {print $3, $4}' | while read -r sha path; do
            name=$(git -C "$work/src" config -f .gitmodules --get-regexp '\.path$' | awk -v p="$path" '$2 == p {sub(/\.path$/, "", $1); print $1}')
            echo "$(git -C "$work/src" config -f .gitmodules --get "$name.url") $sha $path"
        done
    } > "$new/UPSTREAM"
    grep -v '^#' "$new/UPSTREAM" | tail -n +2 | while read -r url sha path; do
        git init -q "$work/sub"; git -C "$work/sub" fetch -q --depth 1 "$url" "$sha"
        rm -rf "${new:?}/$path"; mkdir -p "$new/$path"
        git -C "$work/sub" archive FETCH_HEAD | tar -x -C "$new/$path"
        rm -rf "$work/sub"
    done
    rm -rf bluefin; mv "$new" bluefin
    echo "bluefin/ is ublue-os/bluefin at ${commit:0:12}"
    ;;
diff)
    read -r _ ours _ < <(grep -v '^#' bluefin/UPSTREAM | head -1)
    git clone -q --filter=blob:none "$repo" "$work/src"
    git -C "$work/src" log --oneline "$ours..HEAD" -- "${parts[@]}"
    ;;
*) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
