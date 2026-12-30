#!/usr/bin/bash
# The upgrade a computer makes, in a virtual machine, before an image is published:
#
#   sudo tests/upgrade.sh OLD NEW
#   sudo tests/upgrade.sh ghcr.io/derlocke-ng/phoenix-desktop:stable localhost/phoenix-desktop:stable
#
#   1. OLD is installed on an empty disk and started. A person is added, with
#      files, groups and a changed file in /etc, and their desktop starts.
#   2. The computer updates to NEW with `bootc upgrade` and restarts.
#   3. It goes back with `bootc rollback` and restarts.
#
# After each start the system has to be up with its desktop, run the image it
# should, have everything the person had, and no service may have failed that
# worked before the update. An update to the next Fedora is the same thing, so
# this is also the test for that.
#
# Needs root, podman, KVM, and qemu with the UEFI firmware (Ubuntu:
# qemu-system-x86 ovmf), or QEMU, OVMF_CODE and OVMF_VARS that name them. With
# firmware that carries Microsoft's keys, Secure Boot is on, as on a real PC.
# About 45 GB in WORK (/var/tmp/phoenix-upgrade). KEEP=1 leaves the machine
# running at the end, with WORK/key for a login: ssh -p 2299 root@127.0.0.1.
set -euo pipefail

old=${1:?usage: $0 OLD NEW}
new=${2:?usage: $0 OLD NEW}
work=${WORK:-/var/tmp/phoenix-upgrade}
port=${SSH_PORT:-2299} rport=${REGISTRY_PORT:-5099}
qemu=${QEMU:-qemu-system-x86_64}
registry=quay.io/libpod/registry:2.8.2
target=10.0.2.2:${rport}/os/image:stable    # the host, as the machine sees it
person=person

[ "$(id -u)" = 0 ] || { echo "upgrade.sh: run it as root" >&2; exit 2; }
[ -w /dev/kvm ] || { echo "upgrade.sh: no /dev/kvm here" >&2; exit 2; }
firmware() { local f; for f in "$@"; do [ -s "$f" ] && { echo "$f"; return; }; done
    echo "upgrade.sh: no UEFI firmware at $*: name it with OVMF_CODE and OVMF_VARS" >&2; return 2; }
code=${OVMF_CODE:-$(firmware /usr/share/OVMF/OVMF_CODE_4M.ms.fd /usr/share/OVMF/OVMF_CODE_4M.secboot.fd /usr/share/OVMF/OVMF_CODE_4M.fd)}
vars=${OVMF_VARS:-$(firmware /usr/share/OVMF/OVMF_VARS_4M.ms.fd /usr/share/OVMF/OVMF_VARS_4M.fd)}

fail=0
say()  { echo; echo "== $* ($(date +%T))"; }
ok()   { echo "ok    $*"; }
bad()  { echo "FAIL  $*"; fail=1; }
stop() {
    echo "FAIL  $*"
    echo "--- here:"; df -h "${work}" | tail -n 1
    echo "--- in the machine:"; on 'df -h /sysroot /var | tail -n 2; journalctl -b -k -p err --no-pager | tail -n 15' 2>/dev/null | cut -c1-200
    echo "--- the end of its serial console:"; tail -n 15 "${work}/serial.log" 2>/dev/null | tr -d '\033' | cut -c1-200
    exit 1
}

cleanup() {
    [ "${KEEP:-}" != 1 ] || { echo "KEEP=1: the machine, its registry and ${work} stay"; return; }
    [ -s "${work}/qemu.pid" ] && kill "$(cat "${work}/qemu.pid")" 2>/dev/null
    podman rm -f phoenix-upgrade-registry >/dev/null 2>&1
    rm -rf "${work}"
}
trap cleanup EXIT
podman rm -f phoenix-upgrade-registry >/dev/null 2>&1 || true      # (one left by a run that was cut off)
rm -rf "${work}"; mkdir -p "${work}"

login() { ssh -i "${work}/key" -p "${port}" -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR root@127.0.0.1 "$@"; }
on() { login "$@" < /dev/null; }        # a command as root in the machine
put() { login bash -s; }                # a script from stdin
session() { login "systemd-run --user --machine=${person}@.host --quiet --wait --pipe --setenv=LC_ALL=C bash -s"; }   # the same, as the person in their session

# the same machine again after a restart: another boot, its login open, its services through with starting
boot=none
started() {
    local id i
    for i in $(seq 1 120); do
        id=$(on cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [ -n "${id}" ] && [ "${id}" != "${boot}" ] && break
        id=""; sleep 5
    done
    [ -n "${id}" ] || stop "$1: no login after ten minutes"
    boot=${id}
    on 'timeout 400 systemctl is-system-running --wait' > "${work}/state" 2>/dev/null || true
}

digest() { on bootc status --json | jq -r ".status.$1.image.imageDigest // empty"; }

# What has to hold after every start. $1: a name for it, $2: the digest that has to run
healthy() {
    local name=$1 want=$2 i n x
    if [ "$(digest booted)" = "${want}" ]; then ok "${name}: runs ${want:0:19}"
    else        # what wrote the new system's boot entry at the shutdown says why there is none
        bad "${name}: runs $(digest booted), not ${want}"
        on 'journalctl -b -1 --no-pager -o cat -u ostree-finalize-staged.service -u bootc-finalize-staged.service | tail -n 15; df -h /boot /sysroot | tail -n 2' 2>/dev/null | cut -c1-300 | sed 's/^/      /'
    fi
    on '. /usr/lib/os-release; echo "      $PRETTY_NAME, kernel $(uname -r), GNOME $(rpm -q --qf "%{VERSION}" gnome-shell), $(mokutil --sb-state 2>/dev/null | head -1)"' || true
    for x in graphical.target gdm.service NetworkManager.service; do
        on systemctl is-active -q "$x" && ok "${name}: $x" || bad "${name}: $x is not active"
    done
    [ "$(on getenforce)" = Enforcing ] && ok "${name}: SELinux" || bad "${name}: SELinux is not enforcing"
    # the person's desktop, and every extension that is on runs on this GNOME
    n=""
    for i in $(seq 1 36); do
        n=$(on "pgrep -u ${person} -x gnome-shell" | head -1) && [ -n "$n" ] && break; sleep 5
    done
    if [ -n "$n" ]; then
        ok "${name}: the desktop of ${person} is up"
        # (the shell answers a while after it starts, without a graphics card later still: on a slow GitHub runner the whole round
        # took twice as long as on the others, and two minutes were too short, 16 December 2026)
        for i in $(seq 1 36); do
            sleep 10
            x=$(session <<'EOP'
for e in $(gnome-extensions list --enabled); do echo "$e $(gnome-extensions info "$e" | sed -n 's/^ *State: //p')"; done
EOP
            ) || true
            [ -n "$x" ] && ! grep -q 'INITIALIZED\|ACTIVATING' <<<"$x" && break
        done
        if [ -z "$x" ]; then bad "${name}: GNOME names no extension that is on ($(session <<< 'timeout 20 gnome-extensions list --enabled 2>&1 | tail -n 1' || true))"
        else grep -vE ' (ACTIVE|ENABLED)$' <<<"$x" | grep . | sed "s/^/FAIL  ${name}: extension /" && fail=1 || ok "${name}: $(grep -c . <<<"$x") extensions run"; fi
    else
        bad "${name}: no desktop after three minutes"
    fi
    on 'systemctl list-units --failed --plain --no-legend | cut -d" " -f1 | sort' > "${work}/failed.now" || bad "${name}: cannot list services"
}

# What the person has: it must not change
belongings() {
    on "id ${person}; stat -c '%U %G %u %g %a %n' /var/home/${person} /var/home/${person}/note; cat /var/home/${person}/note /etc/phoenix-upgrade-test
        systemctl is-enabled phoenix-upgrade-test.service; stat -c '%U %G %n' /var/lib/phoenix-upgrade-test/*"
    session <<< 'podman volume ls -q; gsettings get org.gnome.desktop.interface clock-show-date'
}

# (the two services that download apps at the first start are off in this machine: the test is not about Flathub. And no
# automatic mount of the EFI partition: this disk has no separate /boot, so systemd puts that mount on /boot, and at the
# shutdown it may be gone before ostree has written the new system's boot entry there ("Remounting /boot read-write: Invalid
# argument", Bluefin, 16 December 2026). A computer set up by Fedora's installer has /boot in its fstab, and no such mount)
say "1. ${old}, installed and started"
podman image exists "${old}" || podman pull -q "${old}" >/dev/null
podman image exists "${new}" || { echo "upgrade.sh: ${new} is not here" >&2; exit 2; }
podman run -d --name phoenix-upgrade-registry -p "127.0.0.1:${rport}:5000" -v "${work}:/var/lib/registry:z" "${registry}" >/dev/null
push() { # IMAGE: into the registry the machine updates from; prints its digest there
    podman push -q --tls-verify=false --compression-format gzip --compression-level 1 --digestfile "${work}/digest" \
        "$1" "127.0.0.1:${rport}/os/image:stable" >/dev/null && cat "${work}/digest"
}
ssh-keygen -q -t ed25519 -N '' -f "${work}/key"
truncate -s 64G "${work}/disk.raw"
podman run --rm --privileged --pid=host --security-opt label=type:unconfined_t -v /dev:/dev \
    -v /var/lib/containers:/var/lib/containers -v "${work}:/work" "${old}" \
    bootc install to-disk --via-loopback --generic-image --wipe --filesystem btrfs --skip-fetch-check \
    --target-imgref "${target}" --root-ssh-authorized-keys /work/key.pub \
    --karg console=tty0 --karg console=ttyS0 --karg systemd.wants=sshd.service \
    --karg systemd.mask=flatpak-preinstall.service --karg systemd.mask=kiwi-setup.service --karg systemd.gpt_auto=0 /work/disk.raw > "${work}/install.log" 2>&1 \
    || { tail -n 30 "${work}/install.log"; stop "the installation of ${old}"; }
ok "installed"

cp "${vars}" "${work}/vars.fd"
fmt() { case "$1" in *.qcow2) echo qcow2 ;; *) echo raw ;; esac; }
# shellcheck disable=SC2086 # QEMU may be a command with arguments
${qemu} -machine q35,accel=kvm,smm=on -global driver=cfi.pflash01,property=secure,value=on -cpu host -smp 4 -m 6144 \
    -drive "if=pflash,unit=0,readonly=on,format=$(fmt "${code}"),file=${code}" -drive "if=pflash,unit=1,format=$(fmt "${vars}"),file=${work}/vars.fd" \
    -drive "if=virtio,format=raw,cache=unsafe,discard=unmap,file=${work}/disk.raw" \
    -netdev "user,id=n,hostfwd=tcp:127.0.0.1:${port}-:22" -device virtio-net-pci,netdev=n -device virtio-rng-pci \
    -vga virtio -display none -serial "file:${work}/serial.log" > "${work}/qemu.log" 2>&1 &
echo $! > "${work}/qemu.pid"
started "the first start"

put <<EOP || stop "the person could not be added"
set -e
useradd -m -u 1000 -c 'A person' -G wheel ${person}
# (as 'ujust dx-group' does it: these groups are the image's, in /usr/lib/group)
for g in docker libvirt; do
    getent group \$g >/dev/null || continue
    grep -q "^\$g:" /etc/group || getent group \$g >> /etc/group
    usermod -aG \$g ${person}
done
printf '[daemon]\nAutomaticLoginEnable=True\nAutomaticLogin=${person}\n' > /etc/gdm/custom.conf
home=/var/home/${person}
install -d -o ${person} -g ${person} \$home/.config
echo yes > \$home/.config/gnome-initial-setup-done
echo 'written before the update' > \$home/note; chmod 600 \$home/note
chown ${person}:${person} \$home/.config/gnome-initial-setup-done \$home/note
echo 'changed by hand' > /etc/phoenix-upgrade-test
# a file of every user and group the system has: its owner's name must be the same after the update
# (from 61184 on are the ones systemd makes up while a service runs, as rpm-ostree's count once a week: gone with it)
t=/var/lib/phoenix-upgrade-test; mkdir -p \$t
getent passwd | while IFS=: read -r u _ n _; do if [ "\$n" -lt 61184 ]; then touch \$t/u-\$u; chown "\$u" \$t/u-\$u; fi; done
getent group | while IFS=: read -r g _ n _; do if [ "\$n" -lt 61184 ]; then touch \$t/g-\$g; chgrp "\$g" \$t/g-\$g; fi; done
printf '[Unit]\nDescription=Enabled by hand\n[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/usr/bin/true\n[Install]\nWantedBy=multi-user.target\n' \
    > /etc/systemd/system/phoenix-upgrade-test.service
systemctl enable -q phoenix-upgrade-test.service
printf '[[registry]]\nlocation = "10.0.2.2:${rport}"\ninsecure = true\n' > /etc/containers/registries.conf.d/99-upgrade-test.conf
EOP
on systemctl reboot || true
started "the start with a person"
was=$(digest booted)
healthy "before" "${was}"
cp "${work}/failed.now" "${work}/failed.before"
# a container volume of the person's, and a setting they changed
session <<< 'podman volume create kept >/dev/null && gsettings set org.gnome.desktop.interface clock-show-date false' || bad "before: the person's container volume"
[ -s "${work}/failed.before" ] && echo "      failed already before the update: $(tr '\n' ' ' < "${work}/failed.before")"
belongings > "${work}/has.before" || bad "before: what the person has cannot be listed"

say "2. the update to ${new}"
is=$(push "${new}")
on 'timeout 2400 bootc upgrade' > "${work}/upgrade.log" 2>&1 || { tail -n 20 "${work}/upgrade.log"; stop "bootc upgrade"; }
grep -E 'layers|Total|Deploying' "${work}/upgrade.log" | tail -n 3 | sed 's/^/      /' | cut -c1-160 || true
[ "$(digest staged)" = "${is}" ] && ok "the update waits for the restart" || bad "staged is $(digest staged), not ${is}"
on systemctl reboot || true
started "the start after the update"
after() { # NAME: no service fails that worked before, and the person has what they had
    comm -13 "${work}/failed.before" "${work}/failed.now" | grep . | sed "s/^/FAIL  $1: failed, and did not before: /" && fail=1 || ok "$1: no service fails that worked before"
    belongings > "${work}/has.now" || true
    diff "${work}/has.before" "${work}/has.now" > "${work}/has.diff" && ok "$1: the person has what they had" \
        || { bad "$1: something of the person's or of the system's files changed:"; head -n 20 "${work}/has.diff"; }
}
healthy "after the update" "${is}"
after "after the update"

say "3. back again"
# (it may end with an error about a time stamp after it has done its work, as on an encrypted disk on 16 December 2026: what
# counts is what runs after the restart)
on bootc rollback 2>&1 | sed 's/^/      /' || true
on systemctl reboot || true
started "the start after going back"
healthy "back again" "${was}"
after "back again"

say "result"
[ ${fail} = 0 ] && echo "The upgrade works, and so does the way back." || { echo "The upgrade does not work as it should: see FAIL above."; tail -n 15 "${work}/serial.log" | cut -c1-200; }
exit ${fail}
