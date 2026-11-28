# Development

This page is for whoever maintains the image: how it is built, how it is
checked, how CI publishes and signs it, and what the repository needs for that.

## The build steps

The build follows Universal Blue's
[image-template](https://github.com/ublue-os/image-template). The `Containerfile`
starts from a Bluefin image and runs `build/build.sh` in one step, so the image
adds one layer on top of Bluefin's layers. `build.sh` runs the numbered scripts
in `build/` in order:

| Script | What it does |
|---|---|
| `00-files.sh` | copies `system_files/` over the image's root: the dracut file and the kernel arguments |
| `10-image-info.sh` | names the image in `/usr/share/ublue-os/image-info.json` and in `/usr/lib/os-release`, and makes `ujust toggle-devmode` switch between `phoenix-desktop` and `phoenix-desktop-dx` |
| `20-packages.sh` | installs clevis from Fedora, and the Kanidm client from the openSUSE project `network:idm` |
| `30-initramfs.sh` | builds the boot image again, with the same `dracut` call as Bluefin's own build |
| `90-cleanup.sh` | removes dnf's caches and state |

The last step of the `Containerfile` runs `bootc container lint --fatal-warnings`.

Fedora has no Kanidm package. Kanidm's
[guide](https://kanidm.github.io/kanidm/stable/installing_client_tools.html)
points Fedora to the openSUSE Build Service project `network:idm`.
`20-packages.sh` takes the repository for the image's Fedora release, or for
the release before when that one is not built yet, and removes the repository
again after the install. dnf checks the packages against the project's signing
key.

The layer the build adds is about 465 MB, or about 340 MB compressed for the
download. Most of it is the rebuilt boot image (about 275 MB, 27 MB more than
Bluefin's), then the Kanidm client (about 80 MB) and the RPM database, which is
stored again because it changed. Since the build runs every week, a computer
downloads this layer again with every weekly update.

## Build and check locally

You need podman and just. `dx` picks the Bluefin-DX variant:

```bash
just build dx
just check dx
just size dx
```

`just build` tags the result `localhost/phoenix-desktop:stable` (or
`localhost/phoenix-desktop-dx:stable`). `just check` runs
`tests/check-image.sh` inside the image without network. It fails when a
package, a dracut module, a file in the boot image, a kernel argument or the
image's name is missing. `just size` needs the Bluefin base image locally, which
`just build` pulls.

## CI

`.github/workflows/build.yml` builds both variants side by side:

| Event | What happens |
|---|---|
| pull request against `main` | build and check; nothing is pushed |
| push to `main` | build, check, push to `ghcr.io/derlocke-ng`, sign |
| Wednesdays 06:30 UTC | the same as a push, on Bluefin's newest weekly stable build |

Each published image gets the tags `stable`, `stable-YYYYMMDD` and `YYYYMMDD`,
so a computer can go back to an earlier week with `bootc switch`.

## Signing key

The workflow signs each pushed image with cosign, using the repository secrets
`COSIGN_PRIVATE_KEY` and `COSIGN_PASSWORD`. cosign can create the key pair
straight into those secrets, so the private key is never written to a disk:

```bash
GITHUB_TOKEN=$(gh auth token) cosign generate-key-pair github://derlocke-ng/phoenix-desktop
```

cosign asks for a password for the key, stores the private key, its password
and the public key as repository secrets, and writes the public key to
`cosign.pub`. Commit `cosign.pub`: it is what others check the signature with.
The token needs the right to change the repository's secrets.

The computers do not check the signature yet: Bluefin's
`/etc/containers/policy.json` accepts any image from `ghcr.io/derlocke-ng`.

## Publishing

The workflow's first push to `main` created both packages,
`phoenix-desktop` and `phoenix-desktop-dx`, on `ghcr.io/derlocke-ng`. They came
out public, like the repository, so computers and installers pull them without
signing in. If a package is ever private, change it in the package settings on
GitHub.
