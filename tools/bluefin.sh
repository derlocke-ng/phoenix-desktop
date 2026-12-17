#!/usr/bin/bash
# The two recipes between Fedora and phoenix-desktop's own base, kept in this repository as files: ublue-main/ (Universal Blue's:
# codecs, drivers, what makes silverblue-main out of Fedora's image) and bluefin/ (Bluefin Classic's, on top of it). With them the
# base is built from Fedora itself (base/, docs/own-base.md), also when neither project is there any more.
#
#   tools/bluefin.sh update [COMMIT [MAIN]]   takes over that commit of ublue-os/bluefin (default: its newest), with the GNOME
#                                      extensions its submodules name, as files, and of ublue-os/main; UPSTREAM in each says which
#   tools/bluefin.sh diff              what is newer there: the commits since ours that touch the build
#
# Nothing in the two folders is edited by hand: what is ours stands in base/ and is laid over it.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=https://github.com/ublue-os/bluefin
# what the build reads; their workflows, docs and ISO settings stay out
parts=(Containerfile build_files system_files image-versions.yml LICENSE NOTICE.common cosign.pub)
main=https://github.com/ublue-os/main
main_parts=(Containerfile build_files sys_files packages.json LICENSE cosign.pub)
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
    git clone -q "${MAIN_MIRROR:-$main}" "$work/main"
    mcommit=$(git -C "$work/main" rev-parse "${3:-HEAD}")
    git -C "$work/main" checkout -q "$mcommit"
    mkdir "$work/newmain"
    for p in "${main_parts[@]}"; do
        if [ -e "$work/main/$p" ]; then cp -a "$work/main/$p" "$work/newmain/"; else echo "bluefin.sh: $p is not there any more in ublue-os/main" >&2; exit 1; fi
    done
    printf '# taken over by tools/bluefin.sh; not edited by hand\n%s %s %s\n' "$main" "$mcommit" "$(git -C "$work/main" log -1 --format=%cs)" > "$work/newmain/UPSTREAM"
    rm -rf bluefin ublue-main; mv "$new" bluefin; mv "$work/newmain" ublue-main
    echo "bluefin/ is ublue-os/bluefin at ${commit:0:12}, ublue-main/ is ublue-os/main at ${mcommit:0:12}"
    ;;
diff)
    read -r _ ours _ < <(grep -v '^#' bluefin/UPSTREAM | head -1)
    git clone -q --filter=blob:none "$repo" "$work/src"
    git -C "$work/src" log --oneline "$ours..HEAD" -- "${parts[@]}"
    read -r _ ours _ < <(grep -v '^#' ublue-main/UPSTREAM | head -1)
    git clone -q --filter=blob:none "$main" "$work/main"
    git -C "$work/main" log --oneline "$ours..HEAD" -- "${main_parts[@]}"
    ;;
*) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
