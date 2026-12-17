# The TrackPoint on a ThinkPad T14 or P14s (AMD)

On a ThinkPad T14 or P14s Gen 1 or Gen 2 with an AMD processor, the TrackPoint
stutters under Linux. The TrackPoint is not wired to the computer itself. It
reports through the Synaptics touchpad, and the stock kernel leaves that
touchpad on PS/2, its slow fallback, where the TrackPoint gets through only
every 23 to 40 ms, about 30 times a second. The touchpad's fast connection,
RMI4 over SMBus, needs a feature that the kernel's driver for AMD's SMBus
controller does not have yet.

The two `-t14amd` images carry the patches that add it, as kernel modules built
for the image's kernel. This page says what they change, how to switch to them
with Secure Boot left on, how to check the result, and where the limits are.

| Image | On |
|---|---|
| `ghcr.io/derlocke-ng/phoenix-desktop-t14amd:stable` | `phoenix-base` |
| `ghcr.io/derlocke-ng/phoenix-desktop-dx-t14amd:stable` | `phoenix-base-dx` |

They are for these ThinkPads only. One has run them so far: in December 2026,
a ThinkPad P14s Gen 2 AMD with Secure Boot on. With the certificate enrolled,
the kernel loaded the modules, and the TrackPoint moved the pointer smoothly,
where it stuttered before.

## What the images change

Three kernel modules are built again from the source of the image's own kernel
version, each with one patch, and placed ahead of the kernel's own:

| Module | Patch | What it changes |
|---|---|---|
| `i2c-piix4` | SMBus Host Notify through the controller's ASF block, from [thinkpad-t14-amd-touchpad](https://github.com/orospakr/thinkpad-t14-amd-touchpad) | the touchpad can tell the computer that it has data, which RMI4 over SMBus needs |
| `rmi_smbus` | a pause of 300 ms after resume, from the same project | the touchpad is set up again only after it has settled; set up too early, it reports slower or with a jump at every touch until the next suspend |
| `rmi_core` | delivery of the TrackPoint's reports every 10 ms, from [smoother-trackpoint-fix](https://github.com/Paul-Eau/smoother-trackpoint-fix) | the TrackPoint sends a report every 10 ms, the touchpad hands them on every 7.5 ms; without the patch the gaps alternate between 7.5 and 15 ms, and the pointer's speed wavers |

Beside the modules:

| Part | What it does |
|---|---|
| the kernel argument `psmouse.synaptics_intertouch=1` | makes the kernel try SMBus for the touchpad; these ThinkPads are not on its list of touchpads that use it by themselves |
| `/usr/lib/modprobe.d/phoenix-t14amd.conf` | loads the touchpad's SMBus driver right after the SMBus controller's |
| `/usr/lib/pki/phoenix-desktop/module-signing.der` | the certificate the modules are signed with, for Secure Boot |

Reports to thinkpad-t14-amd-touchpad from a T14 Gen 1 AMD on Fedora measured
the TrackPoint every 23 to 40 ms before and every 7 to 8 ms after the first
patch. The third patch is there to even those gaps out.

## Switch to the image

On a computer that runs Bluefin or another phoenix-desktop image:

```bash
sudo bootc switch ghcr.io/derlocke-ng/phoenix-desktop-dx-t14amd:stable
systemctl reboot
```

Take `phoenix-desktop-t14amd` on a computer that runs `bluefin`. Use
`bootc switch`, not `rpm-ostree rebase`: bootc adds the kernel argument.

## Secure Boot: enrol the certificate

With Secure Boot on, the kernel only loads modules signed with a key it trusts.
The three modules are signed with this repository's module key, which the
computer does not know yet. You enrol its certificate once, as a *Machine Owner
Key*: a key that the computer's owner adds to the ones the firmware came with.
Secure Boot stays on.

```bash
mokutil --sb-state        # "SecureBoot enabled": the steps below are needed
sudo mokutil --import /usr/lib/pki/phoenix-desktop/module-signing.der
systemctl reboot
```

`mokutil` asks for a password. Make one up; it is used once. At the restart, a
blue screen (Perform MOK management) appears before the system starts. Choose
Enroll MOK, Continue, Yes, and type the password. That screen has a US keyboard
layout. Then choose Reboot.

Until the certificate is enrolled, the kernel refuses the three modules. The
TrackPoint and the touchpad then work as on stock Bluefin, over PS/2. The
kernel's own copies of the modules are not used in their place, so the SMBus
controller has no driver until then.

To make sure the certificate is this repository's, compare its fingerprint
before you enrol it:

```bash
openssl x509 -inform DER -in /usr/lib/pki/phoenix-desktop/module-signing.der -noout -fingerprint -sha256
```

```
2E:D0:A7:A6:98:8C:14:35:EC:A4:09:9B:7A:DA:CE:DF:FA:3A:59:00:28:AC:8E:38:01:6E:EC:3D:D4:CA:FF:00
```

The certificate is marked for kernel modules only (the extended key usage
`1.3.6.1.4.1.2312.16.1.2`). shim, the first program Secure Boot starts, does
not accept such a certificate for a boot loader or a kernel, so the key cannot
be used to start another system on the computer.

## Check a computer

```bash
mokutil --test-key /usr/lib/pki/phoenix-desktop/module-signing.der
modinfo -n i2c_piix4 rmi_core rmi_smbus
sudo dmesg | grep -E 'piix4_smbus|rmi4|trackpoint|Key was rejected'
grep -B1 -A4 TrackPoint /proc/bus/input/devices
```

- `mokutil` says the key is already enrolled.
- `modinfo` shows the three modules under `updates/phoenix-t14amd/`.
- The kernel log has `SMBus Host Notify enabled via ASF` and
  `RMI4 PS/2 pass-through port at rmi4-00.fn03`, and no `Key was rejected`.
- The TrackPoint's `Sysfs` line has `rmi4-00` in it. On PS/2 it has `i8042`.

To measure the TrackPoint, run `sudo libinput debug-events`, push the
TrackPoint steadily and compare the times of its events. About 0.010 s from
one to the next is the aim; 0.023 to 0.040 s is the PS/2 fallback.

The touchpad gets a new name with the new connection: `Synaptics TM3471-030`
(Gen 2) or `Synaptics TM3471-020` (Gen 1) instead of
`SynPS/2 Synaptics TouchPad`. A setting that names the touchpad has to follow.

## Known gaps

- One ThinkPad has run these images, a P14s Gen 2 AMD. The test was by feel:
  the time between the TrackPoint's reports was not measured, and how the
  TrackPoint does after suspend, or over weeks, is not known yet. No T14 and
  no Gen 1 model has run the images; thinkpad-t14-amd-touchpad tested its
  patches on T14 Gen 2 AMD (types 20XK and 20XL) and T14 Gen 1 AMD.
- The patch for `rmi_core` was tested by its author on one computer, a P14s
  Gen 1. The `-t14amd` images are the first to combine it with the SMBus
  patches, and the P14s Gen 2 AMD above is the only computer that has run the
  two together.
- thinkpad-t14-amd-touchpad knows two faults. The TrackPoint has stopped
  answering during use a few times on a T14 Gen 2 AMD; suspend and resume
  brings it back. On a T14 Gen 1 AMD, a burst of fast three-finger swipes
  stopped the touchpad and the TrackPoint until the touchpad was bound again.
- The second patch of smoother-trackpoint-fix, which asks the TrackPoint for
  200 reports a second, is not in the images. It changes `psmouse`, which is
  part of Fedora's kernel itself and cannot be replaced by a module.
- On another computer, the images are a risk and no gain. With Secure Boot on
  and the certificate not enrolled, the three modules do not load, and a
  touchpad that already uses RMI4, as on many Intel ThinkPads, can stop
  working.
- None of the patches is in the kernel yet. When a new kernel no longer fits
  one of them, the build of the two images fails and computers keep the last
  image that was built. When the kernel carries the changes itself, the
  `-t14amd` images are no longer needed.
