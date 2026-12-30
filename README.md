# phoenix-desktop

phoenix-desktop is the system image for desktops and laptops in a Kiwi Network.
It is Universal Blue's [Bluefin](https://projectbluefin.io) with two additions.
The first is clevis in the system and in the boot image, so that the network's
Tang servers can open the computer's encrypted disk while it starts. A *Tang
server* is a small server that helps unlock a disk without the passphrase, but
only for a computer that can reach it. The second is the Kanidm client, for
logging in with the network's accounts. The third is fapolicyd, installed but off: on a managed desktop Kiwi's
machine agent turns it on, so that its people run only the system's programs and Flatpaks. The image is part of the
Kiwi desktop.

- Images, each on a Bluefin image:

  | Image | On | For |
  |---|---|---|
  | `ghcr.io/derlocke-ng/phoenix-desktop:stable` | `bluefin` | AMD and Intel graphics |
  | `ghcr.io/derlocke-ng/phoenix-desktop-dx:stable` | `bluefin-dx`, Bluefin's edition for developers | AMD and Intel graphics |
  | `ghcr.io/derlocke-ng/phoenix-desktop-nvidia-open:stable` | `bluefin-nvidia-open` | NVIDIA graphics, with NVIDIA's open kernel driver |
  | `ghcr.io/derlocke-ng/phoenix-desktop-dx-nvidia-open:stable` | `bluefin-dx-nvidia-open` | both |
  | `ghcr.io/derlocke-ng/phoenix-desktop-t14amd:stable` | `bluefin` | ThinkPad T14 and P14s Gen 1 and 2 with an AMD processor: kernel modules that stop the TrackPoint's stutter |
  | `ghcr.io/derlocke-ng/phoenix-desktop-dx-t14amd:stable` | `bluefin-dx` | the same, on Bluefin's edition for developers |

- Built: on every change to `main`, and every Wednesday after Bluefin's weekly
  stable build
- Status: experimental. The images build and pass their checks.
  kiwi-server's install drill has installed `phoenix-desktop` in a VM. One
  real computer runs an image: a ThinkPad P14s Gen 2 AMD, on a `-t14amd`
  image.
- License: Apache-2.0

## Install

kiwi-server's install media for computers (`kiwi-server client iso`) are to
install this image on an encrypted disk; that is not released yet. On a
computer that already runs Bluefin, you can switch to the image and restart:

```bash
sudo bootc switch ghcr.io/derlocke-ng/phoenix-desktop:stable
systemctl reboot
```

Take the image with the same ending as the Bluefin the computer runs, for
example `phoenix-desktop-dx-nvidia-open` on `bluefin-dx-nvidia-open`. Your
files, settings and Flatpak apps stay as they are; only the system image
changes. To go back, switch to the Bluefin image the same way.

The two `-t14amd` images are for one family of ThinkPads only, and with Secure
Boot they need one more step.
[The TrackPoint on a ThinkPad T14 or P14s (AMD)](docs/thinkpad-amd.md) has both.

## What the image adds

| Part | What it does |
|---|---|
| `clevis`, `clevis-luks` | bind a LUKS disk to Tang servers, with the `tang` pin and the `sss` pin, which combines several Tang servers into one rule |
| `clevis-dracut` and a rebuilt boot image | the same before the system starts, so the disk opens without the passphrase while the Tang servers answer |
| kernel arguments `rd.neednet=1 ip=dhcp` | start the wired network in the boot image, so clevis can reach the Tang servers |
| `kanidm-unixd-clients` | the Kanidm client for logins with the network's accounts, from the openSUSE repository that Kanidm's guide names for Fedora; it is installed, not set up |
| `gparted`, `btop`, `nextcloud-client`, `papirus-icon-theme-dark`, `ntsync-autoload` | for the desktop: a partition editor, a monitor for the terminal, the Nextcloud client with its extension for the Files app, the Papirus icon themes, and the kernel's ntsync module loaded at every start, which Wine and Proton use |
| the look and feel | a new user's desktop is set up: dark, the dock on the left, Tiling Shell for the windows, Files as a list. All of it defaults that a user can change: [The look and feel](docs/look.md) |
| the Kiwi apps | kiwi-updater, Kiwi Agent, the kill switch and Fullscreen Avoider NG, set up at the first start: [The Kiwi apps](docs/kiwi-apps.md) |
| `veracrypt` | VeraCrypt, for its encrypted volumes; the newest release from VeraCrypt's own packages for Fedora, checked against VeraCrypt's signing key |
| less that is open | Bluefin lets every account read and write every HID device, start a setup as root at its login, and has GSConnect on; here keyboards, boards and steering wheels are open to who sits at the computer only (raw access to keyboards: Keychron alone), the setup is for administrators, and GSConnect is off until you turn it on |
| fewer updates | the image and the Flatpaks every two weeks, in between only for critical security fixes, and no new image while one waits for its restart; [Automatic updates](docs/automatic-updates.md) has the settings |
| the image's name | `PRETTY_NAME` in `/usr/lib/os-release` says Phoenix Desktop, so kiwi-server's client agent reports it by that name |
| the signing key and its rules | updates are only taken when they carry this repository's signature (see [Signing](#signing)) |

The passphrase keeps working beside the Tang servers. How the boot image opens
the disk, and its limits, are on
[Opening the disk at boot](docs/unlock-at-boot.md).

## Build it yourself

You need podman and just. Each command takes `dx`, `nvidia`, `dx-nvidia`,
`t14amd` or `dx-t14amd` for the other images:

```bash
just build        # localhost/phoenix-desktop:stable
just check        # packages, boot image, kernel arguments, Kanidm
just size         # the image's size next to Bluefin's
```

## Signing

The workflow signs every image it pushes with cosign, using two repository
secrets, `COSIGN_PRIVATE_KEY` and `COSIGN_PASSWORD`.
[Development](docs/development.md#signing-key) says how to create both without
the private key touching a disk. Computers running the image check that
signature on every update; [Development](docs/development.md#how-computers-check-the-signature)
says how. To check an image's signature yourself:

```bash
cosign verify --key cosign.pub ghcr.io/derlocke-ng/phoenix-desktop:stable
```

The kernel modules in the two `-t14amd` images carry a signature of their own,
for Secure Boot, made with the repository secret `KMOD_SIGNING_KEY`;
`module-signing.pem` is its certificate
([Development](docs/development.md#module-signing-key)).

## Documentation

| Page | What it covers |
|---|---|
| [Opening the disk at boot](docs/unlock-at-boot.md) | what the boot image carries, how a disk is bound, how to check it, limits |
| [The TrackPoint on a ThinkPad T14 or P14s (AMD)](docs/thinkpad-amd.md) | the two `-t14amd` images: what they change, Secure Boot, how to check it, limits |
| [A base of its own](docs/own-base.md) | Bluefin Classic's build in this repository, and the base built from it |
| [Development](docs/development.md) | the build steps, the checks, CI, the signing keys, publishing |

The same pages are on [kiwi-network.eu](https://kiwi-network.eu/docs/).

## License

Apache-2.0; see [LICENSE](LICENSE). The build follows Universal Blue's
[image-template](https://github.com/ublue-os/image-template). The kernel
modules in the `-t14amd` images are built from the Linux kernel's source and
from patches to it, which the build downloads and this repository does not
contain; like the kernel, they are under the GPL, version 2.
