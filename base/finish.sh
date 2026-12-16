#!/usr/bin/bash
# The last step of phoenix-desktop's own base, after Bluefin's build. Universal Blue does this while it repacks its images for
# publishing; without it bootc's checks refuse the image.
set -euo pipefail

# the groups and users that packages made during the build belong to the image (/usr/lib), not to the computer's own /etc: there
# an update would never change them again. root and wheel stay
for f in group passwd; do
    while IFS= read -r line; do
        name=${line%%:*}
        case "$name" in root | wheel | "") continue ;; esac
        grep -q "^$name:" "/usr/lib/$f" || echo "$line" >> "/usr/lib/$f"
        sed -i "/^$name:/d" "/etc/$f"
        [ "$f" = passwd ] && shadow=/etc/shadow || shadow=/etc/gshadow
        [ ! -f "$shadow" ] || sed -i "/^$name:/d" "$shadow"
        echo "$f: $name is the image's now"
    done < <(cat "/etc/$f")
done
rm -f /etc/group- /etc/passwd- /etc/shadow- /etc/gshadow-

# and they have the same numbers in every build: files in a computer's /var know their owner by number only
python3 /ctx/numbers.py /ctx/numbers

# /run and /tmp are made anew at every start: what the build left there is never seen (podman's own mounts stay)
find /run /tmp -mindepth 1 -maxdepth 1 ! -name secrets ! -name .containerenv -exec rm -rf {} + 2>/dev/null || true
