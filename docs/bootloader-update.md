# "bootloader-update.service failed"

On some computers a service fails at every start, with this line in its journal:

```
Secure Boot is enabled but the Microsoft UEFI CA 2023 certificate was not found in the firmware's signature database
```

**Nothing is broken.** The computer starts, and the system keeps updating. Only the small program that starts first (the *shim*) stays at its
version.

## Why

With Secure Boot on, the firmware starts only programs signed by a key on its list. Microsoft signs the shim of every Linux distribution, and
does so with a new certificate from 2023. A computer whose firmware does not have that certificate yet could not start the newer shim, so the
service leaves the old one in place.

## What to do

See whether the maker or Microsoft offers the certificate as a firmware update:

```bash
fwupdmgr refresh
```

```bash
fwupdmgr get-updates
```

If *UEFI CA* is on the list, install it with `fwupdmgr update` and restart. If your disk is unlocked by the computer's TPM, it asks for its
password once afterwards, because the firmware changed. A disk that your network's Tang servers unlock is not affected.

If nothing is offered, leave it. Turning Secure Boot off is not needed.

Seen on 16 December 2026 on a PC and in a virtual machine, both with Fedora 45. The update itself has not been tried here yet.
