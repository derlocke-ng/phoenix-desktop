# phoenix-desktop documentation

phoenix-desktop is the system image for desktops and laptops in a Kiwi Network:
Universal Blue's Bluefin with clevis in its boot image, so the network's Tang
servers can open the encrypted disk at boot, and with the Kanidm client for the
network's accounts. A *Tang server* helps unlock a disk without its passphrase,
but only for a computer that can reach it.

| Page | For | What it covers |
|---|---|---|
| [Opening the disk at boot](unlock-at-boot.md) | everyone | what the boot image carries, how a disk is bound, how to check it, limits |
| [The look and feel](look.md) | everyone | what a new user's desktop is set to, and how to change it |
| [Fixes for the desktop](fixes.md) | everyone | what the image corrects so that games, apps and containers do not get in each other's way |
| [The Kiwi apps](kiwi-apps.md) | everyone | the apps that come with the image, and joining a network |
| ["bootloader-update.service failed"](bootloader-update.md) | everyone who sees this line | why it is harmless, and the firmware update that ends it |
| [Automatic updates](automatic-updates.md) | everyone | what is fetched when, which security fixes come in between, how to change it |
| [The TrackPoint on a ThinkPad T14 or P14s (AMD)](thinkpad-amd.md) | owners of these ThinkPads | the two `-t14amd` images: what they change, Secure Boot, how to check it, limits |
| [A base of its own](own-base.md) | maintainers | Bluefin Classic's build in this repository, and the base built from it |
| [Development](development.md) | maintainers | the build steps, the checks, CI, the signing keys, publishing |

These pages are also on [kiwi-network.eu](https://kiwi-network.eu/docs/),
where they are pulled from this folder at every release.
