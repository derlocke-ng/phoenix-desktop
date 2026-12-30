# Fixes for the desktop

The image corrects a few things that made a desktop slow or broke apps. Each was found by measuring the problem.

| Fix | What it does | File |
|---|---|---|
| Document portal | Apps from Flathub no longer fail to open with `bwrap: Can't find source path /run/user/…/doc/by-app/…`: when the portal's folder disappears while its service still runs, the service is started again | `/usr/bin/doc-portal-guard` |
| Games before containers | While a game from Steam runs, your own containers get at most two processor threads, otherwise at most eight | `/usr/bin/game-cpu-guard` |
| Apps before containers | Your own containers get a fifth of the processor and disk share of your apps. They still use what is free | `/usr/lib/systemd/user/user.slice.d/60-fixes-containers-low-priority.conf` |
| Nextcloud client | Its full scan uses at most four cores, at low priority | `/usr/lib/systemd/user/app-gnome-Nextcloud-.scope.d/60-fixes-cap.conf` |
| Compressed swap | Half of the memory, with zstd, which packs tighter than Fedora's default | `/usr/lib/systemd/zram-generator.conf.d/60-fixes-zstd.conf`, `/usr/lib/sysctl.d/60-fixes-zram.conf` |

To switch one of the two services off for yourself:

```bash
systemctl --user mask --now game-cpu-guard.service
```

A file in `/etc` with the same name and folder replaces one of the others.
