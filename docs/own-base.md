# A base of its own

phoenix-desktop is built on Universal Blue's Bluefin images. Since December 2026 Bluefin itself is a new system without Fedora, and the
Fedora one is called Bluefin Classic: it is still built every week, but gets no new features. So that phoenix-desktop does not end with
it, this repository builds the same system itself, from Fedora.

**Status: the base is built, compared, signed and published every week, as `ghcr.io/derlocke-ng/phoenix-base` and `phoenix-base-dx`. The
phoenix-desktop images you install are still built on Bluefin.**

## What it is made of

Every Wednesday four steps make a new image:

1. **Fedora**: its newest desktop image, checked against Fedora's key, and on top every package Fedora has released since. Security fixes
   come from here.
2. **Universal Blue's recipe** (`ublue-main/`): codecs, graphics drivers, Flathub.
3. **Bluefin's recipe** (`bluefin/`): the desktop as you know it, its extensions, its tools, and for `-dx` the developer's programs.
4. **Ours** (`base/`): the numbers of users and groups, and what makes it an image to install.

The result is Bluefin. It looks and works the same, and its packages are compared with theirs in every build.

## What happens when a project stops

| What stops | What happens |
|---|---|
| Bluefin Classic or Universal Blue makes no changes any more | nothing: the recipes are kept here as files. Fedora's updates go on as before |
| their newest recipe does not build here | the one kept here is built, on that day's Fedora, and the run warns |
| Universal Blue's servers are gone | the build notices it and goes on without them (`base/alone.py`): with Fedora's own kernel and updater. It then lacks the kernel modules for ZFS and virtual cameras, the drivers of their collection, and the rules for steering wheels (`oversteer-udev`) |
| a new Fedora comes out, once every six months | while Bluefin goes on, their recipe names it. After that the number in `base/fedora-release` does, and somebody has to see what the recipes need for it |

A build without any of Universal Blue's servers runs on the first of every month. It is not published. It fails while they are still there
if their recipes have changed so that it would not work.

New ideas from the Bluefin team come only as long as there is one.

## What is where

| Path | What it is |
|---|---|
| `bluefin/`, `ublue-main/` | the two recipes at one commit each: Containerfile, scripts and files, with the GNOME extensions Bluefin names. Never edited by hand |
| `UPSTREAM` in both | the commit of every part. The weekly build takes what their `main` held two days ago, by GitHub's clock, so that a bad change there can be noticed first, and keeps what it was built from |
| `base/` | ours: where Fedora's images are and their keys, the build without Universal Blue, the numbers of users and groups |
| `tools/bluefin.sh` | takes over newer recipes, or lists what is newer |
| `tools/base.sh` | builds the two images, compares them with Bluefin's, cuts them into layers |

What is ours does not go into the two recipes. It goes into `base/` or into phoenix-desktop's own `build/`, so it is never in the way of
theirs.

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

`tools/base.sh chunk dx`, as root, cuts the finished image into layers by package. An update then brings only the layers whose packages
changed.

`compare` lists the packages that only one of the two images has and those in another version. It fails when more than 2 % of Bluefin's
packages are missing. A few come and go, because Universal Blue changes the image below both between their build and ours.

## Take over newer recipes by hand

```bash
tools/bluefin.sh diff
tools/bluefin.sh update
```

The weekly build does this by itself. The first command lists the commits since the ones kept here. The second replaces `bluefin/` and
`ublue-main/`. Read the difference before you
commit it: it is code that runs when your system is built.

## The numbers of users and groups

Files know their owner by number only. Packages take the next free number when they are installed, so one package more or less could give
Docker's files in `/var` to another group after an update. `base/numbers/` therefore lists the number of every user and group, taken from
Universal Blue's `bluefin-dx:stable`, and `base/numbers.py` sets them at the end of each build, files included.

A new name that is in no list gets a number made from the name, the same one in every build, and the build prints the line to add. Never
change or reuse a number that is in the list.

## What comes next

1. The base is tried on a real computer. In a virtual machine it was installed on an empty and on an encrypted disk, a Tang server unlocked
   the disk at boot, and a person logged in to GNOME (16 December 2026).
2. phoenix-desktop is built on it, and its own build ends with the step for the numbers above, too. Computers keep their image address and
   notice nothing but the update.

## Licences

Bluefin Classic is under the Apache License 2.0 (`bluefin/LICENSE`, `bluefin/NOTICE.common`). The GNOME extensions keep their own licences, in
their folders. The name Bluefin and its artwork belong to that project: they are in the base because its build puts them there, and no image
is published under that name.
