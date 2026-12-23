# Development

This page is for whoever maintains the image: how it is built, how it is
checked, how CI publishes and signs it, and what the repository needs for that.

## The build steps

The build follows Universal Blue's
[image-template](https://github.com/ublue-os/image-template). The `Containerfile`
starts from a Bluefin image and runs `build/build.sh` in one step, so the image
adds one layer on top of Bluefin's layers. Before that, two build stages of their
own run `build/kmods.sh`, which builds kernel modules for the two `-t14amd`
images, and `build/kmods-sign.sh`, which signs them; both do nothing for the others ([below](#the-kernel-modules-of-the-thinkpad-images)).
`build.sh` runs the numbered scripts in `build/` in order:

| Script | What it does |
|---|---|
| `00-files.sh` | copies `system_files/` over the image's root: the dracut file, the kernel arguments and the defaults of the look |
| `10-image-info.sh` | names the image in `/usr/share/ublue-os/image-info.json` and in `/usr/lib/os-release`, and makes `ujust toggle-devmode` switch between an image and its `-dx` image, with or without `-nvidia-open` |
| `20-packages.sh` | installs clevis, fapolicyd (off) and the desktop's packages (GParted, btop, the Nextcloud client, the Papirus icon themes, `ntsync-autoload`) from Fedora, the Kanidm client from the openSUSE project `network:idm`, and VeraCrypt from its own releases |
| `21-kanidm-selinux.sh` | adds the SELinux rule with which the login screen reaches the Kanidm client |
| `22-look.sh` | compiles the settings of the extensions in `system_files/`, refuses one that does not run on the image's GNOME, and compiles the defaults of [the look](look.md). `tools/extensions.sh` brings a newer version of an extension into the repository |
| `24-kiwi.sh` | puts a copy of kiwi-updater's newest signed release into the image, which `/usr/libexec/kiwi-setup` starts from at the first start and login |
| `25-t14amd.sh` | in the `-t14amd` images only: takes the modules from `kmods-sign.sh`, the files in `system_files_t14amd/` and the modules' certificate |
| `30-initramfs.sh` | builds the boot image again, with the same `dracut` call as Bluefin's own build |
| `35-narrower.sh` | closes what Bluefin leaves open to every account of a computer: every HID device, the setup that runs as root at a login (with the step that hands out Tailscale), and GSConnect, which is installed and off for new users |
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

Fedora has no VeraCrypt package either. VeraCrypt publishes packages for Fedora
with each release on GitHub. `20-packages.sh` takes the newest release, so a
weekly build picks up a new VeraCrypt by itself. VeraCrypt builds for a new
Fedora release some time after it comes out, so the script takes the build for
the image's Fedora release, or for one of the two before; the build for
Fedora 44 runs on Fedora 45. The package must carry a good signature of
VeraCrypt's key before it is installed. The key is `build/veracrypt.asc`, and
the script checks it against the fingerprint on VeraCrypt's
[download page](https://veracrypt.io/en/Downloads.html).

For `phoenix-desktop`, the layer the build adds is about 775 MB, or about
415 MB compressed for the download. The largest parts are the desktop's
packages (about 315 MB, most of it the Papirus icons, which compress well) and
the rebuilt boot image (about 275 MB, 27 MB more than Bluefin's), then the
Kanidm client (about 80 MB) and the RPM database, which is stored again because
it changed. On the NVIDIA images the layer is about 85 MB larger, because their
boot image carries the NVIDIA driver (about 350 MB, 27 MB more than Bluefin's).
Since the build runs every week, a computer downloads this layer again with
every weekly update.

## Build and check locally

You need podman and just. Each command takes the variant: nothing, `dx`,
`nvidia`, `dx-nvidia`, `t14amd` or `dx-t14amd`.

```bash
just build dx-nvidia
just check dx-nvidia
just size dx-nvidia
```

`just build` tags the result with the image's name, for example
`localhost/phoenix-desktop-dx-nvidia-open:stable`. `just check` runs
`tests/check-image.sh` inside the image without network. It fails when a
package, a dracut module, a file in the boot image, a kernel argument, the
image's name or a part of the signature check is missing. In a `-t14amd` image
it also checks that the three kernel modules are this build's, are built for
the image's kernel and carry a signature that the certificate in the image
confirms, and in every other image that nothing of them is there.
`just check-signature` checks the published image's signature with the rules of
the local image, and that a key which did not sign it is refused; it needs
network. `just size` needs the Bluefin base image locally, which
`just build` pulls.

Then `tests/upgrade.sh` makes the upgrade a computer makes, in a virtual machine: it installs the
published image on an empty disk with Secure Boot on, adds a person with files, groups and a
container volume, updates to the new image with `bootc upgrade`, and goes back with `bootc
rollback`. After each start the desktop has to be up with all its extensions, no service may fail
that worked before, and everything the person and the system's users own has to be as it was. An
image that fails is not published. A move to the next Fedora is the same update, so this is its
test too. By hand, as root, with KVM and qemu:

```bash
sudo tests/upgrade.sh ghcr.io/derlocke-ng/phoenix-desktop:stable localhost/phoenix-desktop:stable
```

## CI

`.github/workflows/build.yml` builds the six images side by side:

| Event | What happens |
|---|---|
| pull request against `main` | build and check; nothing is pushed |
| push to `main` | build, check, push to `ghcr.io/derlocke-ng`, sign, check the signature, move `stable` |
| Wednesdays 06:30 UTC | the same as a push, on Bluefin's newest weekly stable build |

Each published image gets the tags `stable`, `stable-YYYYMMDD` and `YYYYMMDD`,
so a computer can go back to an earlier week with `bootc switch`.

## The kernel modules of the ThinkPad images

[The TrackPoint on a ThinkPad T14 or P14s (AMD)](thinkpad-amd.md) says what the
modules are for. `build/kmods.sh` builds them in a stage of the `Containerfile`
that starts from the same Bluefin image as the image itself, so they are built
for exactly its kernel, and neither the compiler nor the signing key reaches
the image. It takes:

| What | From | Fixed by |
|---|---|---|
| the source of `i2c-piix4`, `rmi_smbus` and `rmi_core` | kernel.org's release of the image's kernel version, for example `linux-7.2.11.tar.xz` for Fedora's `7.2.11-300.fc45` | the kernel in the Bluefin image, and the signature of Linus Torvalds or Greg Kroah-Hartman on the archive (`build/kernel-keys.asc`) |
| the patches for `i2c-piix4` and `rmi_smbus` | `orospakr/thinkpad-t14-amd-touchpad` | a commit in `kmods.sh` |
| the patch for `rmi_core` | `Paul-Eau/smoother-trackpoint-fix` | a commit in `kmods.sh` |

The patches must fit the source exactly. When a new kernel changes one of
these files so that a patch no longer fits, the build of the two `-t14amd`
images stops there, and the other four images are still published. Look for a
newer commit of the project the patch is from, read what changed, and put the
commit into `kmods.sh`. The modules run in the kernel with all its rights, so
read a patch before you take a new version of it.

The `-dx` image has the kernel's headers and a compiler. For
`phoenix-desktop-t14amd`, `kmods.sh` installs them in the build stage, from
Fedora's repositories. Bluefin has Fedora's archive of earlier updates turned
on, so the headers are there for a kernel that is no longer Fedora's newest.

`25-t14amd.sh` puts the modules under `updates/` in the kernel's module folder,
which `depmod` prefers to the kernel's own modules of the same name. It runs
before `30-initramfs.sh`, so the boot image has these modules too and not the
kernel's own.

## Module signing key

A computer with Secure Boot only loads kernel modules that are signed with a
key it trusts. `kmods-sign.sh` signs the three modules with the repository secret
`KMOD_SIGNING_KEY`, which the workflow hands to the build as the build secret
`kmod_signing_key`. That is a stage of its own, without a network, which runs nothing
of what `kmods.sh` downloaded and built: it writes the signature with `openssl`, the
same bytes as the kernel's `scripts/sign-file`. Its certificate is `module-signing.pem` in this
repository. The build puts it into the `-t14amd` images, and each computer
enrols it once ([how](thinkpad-amd.md#secure-boot-enrol-the-certificate)).

The key was made like this, in a folder that is kept in memory, so the private
key was never written to a disk:

```bash
cd "$(mktemp -d -p "$XDG_RUNTIME_DIR")"
cat > x509.cnf <<'EOF'
[ req ]
distinguished_name = dn
x509_extensions = ext
prompt = no
[ dn ]
O = derlocke-ng
CN = phoenix-desktop kernel modules
[ ext ]
basicConstraints = critical, CA:FALSE
keyUsage = digitalSignature
extendedKeyUsage = codeSigning, 1.3.6.1.4.1.2312.16.1.2
subjectKeyIdentifier = hash
EOF
openssl req -new -x509 -newkey rsa:4096 -nodes -sha256 -days 3650 \
    -config x509.cnf -keyout key.pem -out module-signing.pem
gh secret set KMOD_SIGNING_KEY --repo derlocke-ng/phoenix-desktop < key.pem
```

Commit `module-signing.pem` and delete the folder. The certificate is the same
kind as the one Universal Blue signs its own modules with (an RSA key of 4096
bits, not a certificate authority), with one addition: the extended key usage
`1.3.6.1.4.1.2312.16.1.2` limits it to kernel modules. The private key is
nowhere but in the secret. If it is lost, or a new one is made for another
reason, every computer has to enrol the new certificate, and until it does,
it does not load the modules of a newer image.

No pull request gets the secret, since its own code runs in the build. Its
`-t14amd` images are built with unsigned modules, which the check
reports as a warning. A run that publishes sets `REQUIRE_SIGNED_MODULES=1` for
the check, so an image with unsigned modules, or with modules that the
certificate does not confirm, is never pushed. To sign a local build, put the
private key into the environment variable `KMOD_SIGNING_KEY` for `just build`.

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
and adds one rule for each of the six images to `/etc/containers/policy.json`:
an update from `ghcr.io/derlocke-ng/phoenix-desktop`, or from one of its `-dx`,
`-nvidia-open` and `-t14amd` images, must carry a signature made with that key. `/etc/containers/registries.d/phoenix-desktop.yaml` says where cosign
stores the signatures in the registry. Other images from `ghcr.io/derlocke-ng`
keep Bluefin's rules.

A computer only applies these rules when the address it updates from asks for
it. `phoenix-signed-updates.service` sees to that at every start. If the
computer runs one of the six images and pulls its updates unchecked, because it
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
do, and `bootc upgrade --check` went through the signature check. The `-dx`,
`-nvidia-open` and `-t14amd` images are not tested in a VM yet.

The workflow pushes an image under its dated tag first, signs it, and checks
the signature with the new image's own rules (`tests/check-signature.sh`). Only
then does it move the `stable` tag to the image. If signing fails, `stable`
stays on the last signed image and computers keep it.

## Publishing

Each image is a package on `ghcr.io/derlocke-ng`, created by the workflow's
first push of that image. The packages came out public, like the repository, so
computers and installers pull them without signing in. If a package is ever
private, change it in the package settings on GitHub.
