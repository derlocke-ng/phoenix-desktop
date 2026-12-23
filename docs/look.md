# The look and feel

A new user of this image finds a desktop that is set up: dark, with the dock on the left, windows that snap into a layout, and a file
manager that shows lists. This page says what is set, and how to change it.

Everything here is a default. Change any of it in *Settings*, in the app itself or in *Extensions*, and your choice stays, also after an
update of the image. A user who had other settings before the image came keeps them too.

## What is set

| Where | Default |
|---|---|
| Style | dark, also for older apps (`adw-gtk3-dark`); accent colour blue; Papirus-Dark icons |
| Top bar | the clock shows seconds, the calendar week numbers |
| Dock | on the left and always shown, icons of 38 px, on every monitor, with the trash |
| Windows | new windows open in the middle; a double click on the title bar maximises, a middle click minimises |
| Tiling | [Tiling Shell](https://github.com/domferr/tilingshell) is on: drag a window and choose a place in the layout. Five layouts come with the image: four quarters, which every monitor starts with, two halves, a half and two quarters, two rows, three rows. GNOME's own snapping to the screen's edges is off, so the two do not fight |
| Top bar, extensions | [Weather O'Clock](https://github.com/CleoMenezesJr/weather-oclock) shows GNOME Weather's temperature beside the clock, once *Weather* has a place. [IP Finder](https://gitlab.com/LinxGem33/IP-Finder) shows the address that the Internet sees and its country. [Simple Timer](https://github.com/MajortomVR/simple-timer-extension) is a timer. Caffeine keeps the screen on when you ask for it |
| Mouse and keys | Num Lock is on; no pointer acceleration; the hot corner is on; a middle click pastes the selection |
| Apps | 28 apps from Flathub at the first start with Internet, among them Firefox, Thunderbird, Mission Center, a text editor, viewers for documents, pictures and videos, Extension Manager and Gear Lever for AppImages. The dock has Mission Center, Settings, Bazaar (the app store), Files, Firefox, Thunderbird, the terminal and the text editor |
| Files | list view, newest change first, with size, type, owner, group and permissions; folders show how many items they hold. The dialogs that open and save a file show hidden files too |
| Power | the screen goes dark after 15 minutes. The computer never sleeps: no suspend and no hibernation, from any menu, key or timer. Closing the lid locks the screen; with a second screen attached it does nothing |
| Notifications | no banners: they wait in the list under the clock. *Settings*, *Notifications* turns the banners on |
| Privacy | no problem reports are sent |

Bluefin's own extensions stay in the image. Of them, *Blur my Shell*, *GSConnect* and the *Logo menu* are off by default; switch them on in
*Extensions*.

IP Finder asks `ipinfo.io` for the address each time the connection changes, and `openstreetmap.org` for the map in its menu. Neither
gets more than any website does: your address. Switch the extension off in *Extensions* if you do not want that.

## A laptop does not sleep either

A laptop with the lid closed keeps running and uses its battery. Shut it down before it goes into a bag. To have sleep back, create
`/etc/systemd/sleep.conf.d/60-sleep.conf` and restart:

```ini
[Sleep]
AllowSuspend=yes
AllowHibernation=yes
AllowSuspendThenHibernate=yes
AllowHybridSleep=yes
```

What the lid does is in `/usr/lib/systemd/logind.conf.d/50-kiwi-lid.conf`; a file of the same name in `/etc/systemd/logind.conf.d/`
replaces it.

## What is not set

The keyboard layout, the language and the wallpaper: this image sets none of them. The wallpaper is Bluefin's, a new one each month.

## Where it is in the image

| File | Holds |
|---|---|
| `/usr/share/glib-2.0/schemas/zz1-kiwi-look.gschema.override` | the style, windows, keys, Files and power |
| `/usr/share/flatpak/preinstall.d/kiwi.preinstall` | the apps. One that you remove stays removed |
| `/etc/dconf/db/distro.d/50-kiwi-look` | the dock and the extensions, with Tiling Shell's layouts |
| `/usr/lib/systemd/sleep.conf.d/50-kiwi-no-sleep.conf`, `/usr/lib/systemd/logind.conf.d/50-kiwi-lid.conf` | no sleep, and what the lid does |
| `/usr/share/gnome-shell/extensions/` | the extensions. Four of them lie in this repository, at the versions `tools/extensions.sh` names |

To see a default, and to go back to it:

```bash
gsettings get org.gnome.desktop.interface color-scheme
gsettings reset org.gnome.desktop.interface color-scheme
```
