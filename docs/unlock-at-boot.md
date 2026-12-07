# Opening the disk at boot

A computer in a Kiwi Network can have its encrypted disk opened by the
network's Tang servers, so that it starts without anyone typing the passphrase,
as long as it can reach them. A *Tang server* gives out no keys and stores none:
the computer and the server work out the disk's key together, and only while
they can talk to each other. The network combines several Tang servers into
*rings*: a rule that a set number of them must answer. clevis is the program on
the computer that does this. This page says what phoenix-desktop carries for
it, how a disk gets bound, and where the limits are.

## What the boot image carries

The boot image (the initramfs) is the small system that starts first and opens
the disk. Stock Bluefin has no clevis in it. phoenix-desktop builds it again
with these parts:

| Part | Where it comes from |
|---|---|
| the dracut modules `clevis`, `clevis-pin-tang` and `clevis-pin-sss` | `/usr/lib/dracut/dracut.conf.d/90-phoenix-clevis.conf` |
| the dracut modules `network` and `network-manager`, which start the network | pulled in by `clevis-pin-tang` |
| `clevis-luks-askpass`, which answers the disk's password request with the key from the Tang servers | the `clevis` module |
| the kernel arguments `rd.neednet=1 ip=dhcp`, which tell the boot image to start the wired network with DHCP | `/usr/lib/bootc/kargs.d/10-phoenix-network.toml` |

The passphrase prompt stays open while clevis waits for the Tang servers, so
typing the passphrase always works.

bootc adds the kernel arguments when a computer switches to the image or
updates to it. The Fedora installer's `ostreecontainer` command adds them at
install too: tested in a VM with Fedora 45's installer, in kiwi-server's
install drill.

The same drill tested the whole chain on 28 November 2026. It installed the
image in a VM with a wired network (DHCP) and bound the disk with
`clevis luks bind` to one Tang ring on the LAN, with nothing layered and no
boot image built on the computer. It then started the VM with nobody at the
prompt. The ring opened the disk, and the VM was reachable over SSH 30 seconds
after power-on. Over Wi-Fi alone the ring cannot be reached at boot; see the
known gaps.

## Bind a disk

Binding adds a second key slot to the disk, beside the passphrase: one that
opens with the network's rings. kiwi-server's client agent does it, once, as
root on the computer:

```bash
sudo kiwi-client-agent bind
```

It asks for the disk's passphrase. On stock Bluefin, the agent first has to
add clevis to the system and asks for a restart. On phoenix-desktop, clevis is
already there, so the agent binds the disk at once. Binding at install time,
from kiwi-server's install media, is planned.

## Check a computer

These commands show whether the running system's boot image has clevis and the
network, and whether the kernel arguments are set:

```bash
sudo lsinitrd -m | grep -E '^(clevis|network)'
cat /proc/cmdline
sudo clevis luks list -d /dev/nvme0n1p3
```

The last command lists the disk's clevis bindings. Use your disk's LUKS
partition in place of `/dev/nvme0n1p3`; `lsblk -f` shows which one has
`crypto_LUKS`.

## Known gaps

- The boot image has no Wi-Fi. A computer that is not on a cable cannot reach
  the Tang servers at boot, so it opens with its passphrase.
- Waiting for the wired network did not visibly delay the start of a computer
  without a cable: a ThinkPad P14s Gen 2 AMD, in December 2026, with no cable
  in its network port and Wi-Fi not connected while it started. The time was
  not measured, and it is one computer.
- kiwi-server's client agent still turns on rpm-ostree's local rebuild of the
  boot image when it binds, which this image does not need: from then on, the
  computer builds its boot image itself at every update.
