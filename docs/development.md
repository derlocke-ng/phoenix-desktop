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
| `10-image-info.sh` | names the image in `/usr/share/ublue-os/image-info.json` and in `/usr/lib/os-release`, and makes `ujust toggle-devmode` switch between an image and its `-dx` image, with or without `-nvidia-open` |
| `20-packages.sh` | installs clevis from Fedora, and the Kanidm client from the openSUSE project `network:idm` |
| `30-initramfs.sh` | builds the boot image again, with the same `dracut` call as Bluefin's own build |
| `40-signature-policy.sh` | adds the signing key and the rules that make computers check it ([below](#how-computers-check-the-signature)) |
| `90-cleanup.sh` | removes dnf's caches and state |

The last step of the `Containerfile` runs `bootc container lint --fatal-warnings`.

Fedora has no Kanidm package. Kanidm's
[guide](https://kanidm.github.io/kanidm/stable/installing_client_tools.html)
points Fedora to the openSUSE Build Service project `network:idm`.
`20-packages.sh` takes the repository for the image's Fedora release, or for
the release before when that one is not built yet, and removes the repository
again after the install. dnf checks the packages against the project's signing
key.

For `phoenix-desktop`, the layer the build adds is about 465 MB, or about
340 MB compressed for the download. Most of it is the rebuilt boot image (about
275 MB, 27 MB more than Bluefin's), then the Kanidm client (about 80 MB) and the
RPM database, which is stored again because it changed. On the NVIDIA images
the layer is about 550 MB, because their boot image carries the NVIDIA driver
(about 350 MB, 27 MB more than Bluefin's). Since the build runs every week, a computer
downloads this layer again with every weekly update.

## Build and check locally

You need podman and just. Each command takes the variant: nothing, `dx`,
`nvidia` or `dx-nvidia`.

```bash
just build dx-nvidia
just check dx-nvidia
just size dx-nvidia
```

`just build` tags the result with the image's name, for example
`localhost/phoenix-desktop-dx-nvidia-open:stable`. `just check` runs
`tests/check-image.sh` inside the image without network. It fails when a
package, a dracut module, a file in the boot image, a kernel argument, the
image's name or a part of the signature check is missing.
`just check-signature` checks the published image's signature with the rules of
the local image, and that a key which did not sign it is refused; it needs
network. `just size` needs the Bluefin base image locally, which
`just build` pulls.

## CI

`.github/workflows/build.yml` builds the four images side by side:

| Event | What happens |
|---|---|
| pull request against `main` | build and check; nothing is pushed |
| push to `main` | build, check, push to `ghcr.io/derlocke-ng`, sign, check the signature, move `stable` |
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
`cosign.pub`. Commit `cosign.pub`: the build puts it into the image, and it is
what others check the signature with. The token needs the right to change the
repository's secrets. A new key pair means that computers on an older image
refuse the next update, because they only know the old key.

## How computers check the signature

The image carries the public key as `/usr/lib/pki/containers/phoenix-desktop.pub`
and adds one rule for each of the four images to `/etc/containers/policy.json`:
an update from `ghcr.io/derlocke-ng/phoenix-desktop`, or from one of its `-dx`
and `-nvidia-open` images, must carry a signature made with that key. `/etc/containers/registries.d/phoenix-desktop.yaml` says where cosign
stores the signatures in the registry. Other images from `ghcr.io/derlocke-ng`
keep Bluefin's rules.

A computer only applies these rules when the address it updates from asks for
it. `phoenix-signed-updates.service` sees to that at every start. If the
computer runs one of the four images and pulls its updates unchecked, because it
was switched without `--enforce-container-sigpolicy` or installed with
signature checks turned off, the service changes the address to the same image
with the signature checked (`bootc switch --mutate-in-place
--enforce-container-sigpolicy`). It downloads nothing and restarts nothing.
bootc writes that address under `/sysroot`, which a running system mounts
read-only, so the service makes `/sysroot` writable in a mount namespace of its
own, as ostree does for its own changes; for the rest of the system it stays
read-only. The
first image a computer gets this way is not checked, because the system it
came from does not know the key; every later update is. The service is tested
against a stand-in for `bootc` in `tests/check-image.sh`, with a read-only
`/sysroot` as on a running system. kiwi-server's install drill also tested it in
a VM on 28 November 2026, with `phoenix-desktop` installed with signature checks
turned off. At the first start, the service switched the computer to checked
updates, and `/sysroot` stayed read-only. At the next start it found nothing to
do, and `bootc upgrade --check` went through the signature check. The `-dx` and
`-nvidia-open` images are not tested in a VM yet.

The workflow pushes an image under its dated tag first, signs it, and checks
the signature with the new image's own rules (`tests/check-signature.sh`). Only
then does it move the `stable` tag to the image. If signing fails, `stable`
stays on the last signed image and computers keep it.

## Publishing

Each image is a package on `ghcr.io/derlocke-ng`, created by the workflow's
first push of that image. The packages came out public, like the repository, so
computers and installers pull them without signing in. If a package is ever
private, change it in the package settings on GitHub.
