#!/usr/bin/bash
# kiwi-updater in the image (docs/kiwi-apps.md): a copy of its newest signed release, which /usr/libexec/kiwi-setup starts from at
# the first start and at a person's first login. Only the release whose tag is signed with kiwi-updater's key is taken.
set -euo pipefail

src=/usr/share/kiwi/kiwi-updater
key='derlocke-ng namespaces="git" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOgQc/J6GUopStnNbqhY0QM/k5krVteKyWj4e6qyZX+r'

work=$(mktemp -d)
git clone -q https://github.com/derlocke-ng/kiwi-updater.git "${work}/k"
tag=$(git -C "${work}/k" tag -l | grep -E '^v[0-9]+(\.[0-9]+){2}$' | sort -V | tail -n 1)
echo "${key}" > "${work}/signers"
git -C "${work}/k" -c gpg.format=ssh -c gpg.ssh.allowedSignersFile="${work}/signers" verify-tag "${tag}"
# a signed tag counts only as the release its own header names
[ "$(git -C "${work}/k" cat-file tag "${tag}" | sed -n 's/^tag //p' | head -n 1)" = "${tag}" ]
mkdir -p "${src}"
git -C "${work}/k" archive "${tag}" install.sh get-kiwi.sh LICENSE | tar -x -C "${src}"
echo "${tag}" > "${src}/RELEASE"
rm -rf "${work}"
grep -qF "${key#* }" "${src}/get-kiwi.sh"   # the key it checks newer releases with is this one
echo "kiwi-updater ${tag}, for the first start"
