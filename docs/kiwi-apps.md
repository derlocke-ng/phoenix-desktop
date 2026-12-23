# The Kiwi apps

A computer with this image comes with the apps that a computer in a [Kiwi Network](https://kiwi-network.eu) needs. They are set up by
themselves and update themselves from then on.

| App | What it is for |
|---|---|
| [Kiwi Apps](https://github.com/derlocke-ng/kiwi-updater) (`kiwi`) | installs and updates the others, and any other Kiwi app |
| [Kiwi Agent](https://github.com/derlocke-ng/kiwi-agent) | shows this computer's network, VPN, disk and updates, and joins it to a network with a code |
| [Kiwi Kill Switch](https://github.com/derlocke-ng/kiwi-killswitch) | keeps traffic from leaving beside the VPN. It is off until you or your network switch it on |
| [Fullscreen Avoider NG](https://github.com/derlocke-ng/fullscreen-avoider-ng) | moves the top bar to another monitor while one shows a fullscreen window |

## The Claude app

At your first login the [Claude app](https://github.com/patrickjaja/claude-desktop-extra) is fetched into `~/AppImages` as an AppImage, 250 MB, and
Gear Lever puts it among your apps. Gear Lever also shows its updates. Remove it there, and it stays removed.

## When they arrive

- **At the first start with Internet** the computer sets up the parts that need root.
- **At your first login** your own part follows, after a minute or two. GNOME shows new extensions from the next login on.

Without Internet both try again every two minutes. An app that you remove stays removed.

## Join a network

With install media made by your network, the computer is in it after its first start: nothing to do. Any other computer with this image joins
with a code. On the control page press **+**, choose **PC or laptop** and **Desktop**, and type the code it shows into **Kiwi Agent**, *Join a
Network…*.

## More apps, or fewer

The list is `/usr/share/kiwi/apps.d/50-kiwi.list`, one app a line, with `system` behind one that root installs a part of. Another list in
`/etc/kiwi/apps.d/` adds to it, before the first start. Afterwards use
**Kiwi Apps**.

To see what happened:

```bash
journalctl -u kiwi-setup.service
journalctl --user -u kiwi-setup.service
```
