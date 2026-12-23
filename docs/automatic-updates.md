# Automatic updates

A phoenix-desktop computer looks for updates every night at four, or when it is
next switched on. It does not fetch everything there is: an image is about
2.5 GB, and one that waited for its restart used to be thrown away for the next.

## What is fetched when

| What | When |
|---|---|
| The system image | every 14 days; in between only for a security fix that counts (below) |
| Flatpaks and Homebrew | every 14 days |
| Browsers and mail programs from Flathub | every 7 days, because Flathub does not say which update closes a security hole |

While an image waits for its restart, no other image is fetched. The one
exception is a newer image with a security fix that counts and that the waiting
one does not have.

After a week the desktop says once that an update waits, with a button to restart.
If the waiting image closes a serious security hole, it says so on the first day.

## Which security fixes count

Each image lists the Fedora security updates it contains, in
`/usr/share/phoenix-desktop/security-fixes`. The ones that matter are also on
the image's label at the registry, so asking costs a few kilobytes. By default
two kinds bring an image in between:

- fixes that Fedora calls *critical*
- fixes for holes that are used in attacks already, by the
  [catalogue of CISA](https://www.cisa.gov/known-exploited-vulnerabilities-catalog),
  the cyber security agency of the USA

## Change it

The settings are in `/etc/phoenix-desktop/updates.conf`:

| Setting | Default | What it does |
|---|---|---|
| `EVERY_DAYS` | `14` | days between two regular updates: `7` for every week, `30` for every month |
| `SECURITY` | `critical` | `important` also takes the fixes Fedora calls important, which come in most weeks; `off` fetches nothing in between |
| `BROWSERS_DAYS` | `7` | days between two updates of the browsers; `0` updates them with the other Flatpaks |
| `RESTART_NOTICE_DAYS` | `7` | days until the desktop says that a restart is waiting, and between two such notices; `0` never says it |

They count from the next night on.

## Update now

*System Update* and `ujust update` always fetch everything at once, whatever
the settings say. `journalctl -u uupd.service` shows what the last nights did.
