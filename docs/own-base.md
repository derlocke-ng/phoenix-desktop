# A base of its own

phoenix-desktop is built on Universal Blue's Bluefin images. Since December 2026 Bluefin itself is a new system without Fedora, and the
Fedora one is called Bluefin Classic: it is still built every week, but gets no new features. So that phoenix-desktop does not depend on
it, this repository holds everything that makes Bluefin Classic, and builds the same base from it.

**Status: the base is built and compared every week. The images you install are still built on Bluefin, and the base is not published.**

## What is where

| Path | What it is |
|---|---|
| `bluefin/` | Bluefin Classic's build at one commit: its Containerfile, scripts and files, with the GNOME extensions its submodules name. Never edited by hand |
| `bluefin/UPSTREAM` | the commit of every part |
| `base/` | the last step, ours: the users and groups that packages made go from `/etc` to the image's own lists, and what the build left in `/run` goes, as Universal Blue does it while it publishes |
| `tools/bluefin.sh` | takes over a newer commit, or lists what is newer |
| `tools/base.sh` | builds `phoenix-base` and `phoenix-base-dx`, and compares their packages with Bluefin's |

The base still starts from Universal Blue's `silverblue-main` (Fedora Silverblue with drivers and codecs) and takes the kernel and its
modules from their `akmods` images. Both are checked against their signing key before anything is built from them.

## The kernel stays theirs

The kernel is the one Fedora signed, with the modules Universal Blue signed. The base never signs a kernel of its own: Secure Boot asks for
a signature the computer knows, and Easy Anti-Cheat for Linux starts a game only with keys on Epic's list, which names Fedora and Universal
Blue. The `-t14amd` images are the exception: their TrackPoint modules are signed with this project's key
([ThinkPad with AMD](thinkpad-amd.md)), so a game with that program does not start on a computer where the key is enrolled.

## Build it

This needs podman, skopeo, cosign, jq and about 40 GB of free space:

```bash
tools/base.sh build dx
tools/base.sh compare dx
```

`compare` lists the packages that only one of the two images has and those in another version. It fails when more than 2 % of Bluefin's
packages are missing. A few come and go, because Universal Blue changes the image below both between their build and ours.

## Take over a newer Bluefin Classic

```bash
tools/bluefin.sh diff
tools/bluefin.sh update
```

The first command lists the commits since the one in `bluefin/UPSTREAM`. The second replaces `bluefin/`. Read the difference before you
commit it: it is code that runs when your system is built.

## What comes next

1. The base is published as `ghcr.io/derlocke-ng/phoenix-base` and `phoenix-base-dx`, signed as the other images are.
2. An image on that base is started in a virtual machine.
3. The numbers of users and groups are taken from the image before, so that a package that comes or goes does not change who owns the files
   in `/var`. Universal Blue's publishing step does that for Bluefin.
4. phoenix-desktop is built on it. Computers keep their image address and notice nothing but the update.
5. Universal Blue's `silverblue-main` is replaced by Fedora's own image, if it ends one day.

## Licences

Bluefin Classic is under the Apache License 2.0 (`bluefin/LICENSE`, `bluefin/NOTICE.common`). The GNOME extensions keep their own licences, in
their folders. The name Bluefin and its artwork belong to that project: they are in the base because its build puts them there, and no image
is published under that name.
