#!/usr/bin/bash
# Checks a built image: the packages, clevis and the network in its boot image,
# the kernel arguments, the Kanidm client, and in a -t14amd image the kernel
# modules for the TrackPoint. Runs the checks inside the image, without network.
#
#   tests/check-image.sh localhost/phoenix-desktop:stable
#
# Unsigned modules in a -t14amd image only give a warning, so that a build
# without the signing key can be checked. With REQUIRE_SIGNED_MODULES=1, as CI
# sets before it publishes, they fail the check.
set -euo pipefail

image=${1:?usage: $0 IMAGE}

# SYS_ADMIN only for phoenix-signed-updates' own mount namespace (unshare).
podman run --rm -i --network none --cap-add SYS_ADMIN \
    -e REQUIRE_SIGNED_MODULES="${REQUIRE_SIGNED_MODULES:-}" \
    --entrypoint /usr/bin/bash "${image}" -s <<'INSIDE'
set -uo pipefail
fail=0
ok()  { echo "ok    $*"; }
bad() { echo "FAIL  $*"; fail=1; }

for p in clevis clevis-luks clevis-dracut kanidm-unixd-clients fapolicyd \
         gparted btop veracrypt nextcloud-client papirus-icon-theme-dark ntsync-autoload; do
    v=$(rpm -q "$p") && ok "package $v" || bad "package $p is not installed"
done

# installed, not on: only a managed desktop's machine agent turns it on
systemctl is-enabled -q fapolicyd.service 2>/dev/null && bad "fapolicyd is on by default" || ok "fapolicyd installed, not on"

kernels=(/usr/lib/modules/*/initramfs.img)
img=${kernels[0]}
[ "${#kernels[@]}" -eq 1 ] && [ -s "$img" ] || bad "expected one initramfs, found: ${kernels[*]}"

modules=$(lsinitrd -m "$img")
for m in clevis clevis-pin-tang clevis-pin-sss network network-manager crypt systemd-cryptsetup ostree; do
    grep -qx "$m" <<<"$modules" && ok "boot image has dracut module $m" || bad "boot image lacks dracut module $m"
done

files=$(lsinitrd "$img")
# Fedora moved /usr/sbin into /usr/bin; accept either place for programs.
for f in bin/clevis-decrypt-tang bin/clevis-decrypt-sss bin/jose bin/curl \
         bin/NetworkManager libexec/nm-initrd-generator; do
    grep -qE " usr/(s?)${f}\$" <<<"$files" && ok "boot image has /usr/$f" || bad "boot image lacks /usr/$f"
done
grep -q 'clevis-luks-askpass' <<<"$files" && ok "boot image has clevis-luks-askpass" || bad "boot image lacks clevis-luks-askpass"

kargs=$(cat /usr/lib/bootc/kargs.d/*.toml 2>/dev/null)
for a in rd.neednet=1 ip=dhcp; do
    grep -q "\"$a\"" <<<"$kargs" && ok "kernel argument $a" || bad "kernel argument $a missing"
done

# The look (docs/look.md): the defaults hold for a new user, and the added
# extension is there and says that it runs on this GNOME.
look() { GSETTINGS_BACKEND=memory gsettings get "$1" "$2" 2>/dev/null; }
while read -r schema key want; do
    got=$(look "$schema" "$key")
    [ "$got" = "$want" ] && ok "default $schema $key is $want" || bad "default $schema $key is ${got:-unset}, not $want"
done <<'DEFAULTS'
org.gnome.desktop.interface color-scheme 'prefer-dark'
org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
org.gnome.desktop.interface icon-theme 'Papirus-Dark'
org.gnome.desktop.interface clock-show-seconds true
org.gnome.mutter edge-tiling false
org.gnome.nautilus.preferences default-folder-viewer 'list-view'
DEFAULTS
[ -d /usr/share/icons/Papirus-Dark ] && ok "icon theme Papirus-Dark" || bad "the default icon theme Papirus-Dark is not in the image"
shell=$(rpm -q --qf '%{VERSION}' gnome-shell | cut -d. -f1)
enabled=$(look org.gnome.shell enabled-extensions)
for e in tilingshell@ferrarodomenico.com IP-Finder@linxgem33.com weatheroclock@CleoMenezesJr.github.io simple-timer@majortomvr.github.com; do
    d=/usr/share/gnome-shell/extensions/$e
    grep -q "'$e'" <<<"$enabled" && ok "extension $e is on by default" || bad "extension $e is not on by default"
    [ -s "$d/schemas/gschemas.compiled" ] && ok "extension $e has its settings" || bad "extension $e lacks compiled settings"
    jq -e --arg v "$shell" '."shell-version" | index($v)' "$d/metadata.json" >/dev/null 2>&1 \
        && ok "extension $e runs on GNOME $shell" || bad "extension $e does not say that it runs on GNOME $shell"
done
semodule -l 2>/dev/null | grep -qx kiwi-kanidm2 && [ "$(matchpathcon -n /run/kanidm-unixd/sock 2>/dev/null | cut -d: -f3)" = kanidm_unixd_var_run_t ] \
    && ok "SELinux lets the login screen ask the Kanidm client" || bad "SELinux: no rule for the Kanidm client's socket"
apps=/usr/share/flatpak/preinstall.d/kiwi.preinstall
[ "$(grep -c '^\[Flatpak Preinstall ' $apps 2>/dev/null)" -ge 25 ] && systemctl is-enabled -q flatpak-preinstall.service \
    && ok "$(grep -c '^\[Flatpak Preinstall ' $apps) apps install at the first start" || bad "the apps of the first start"
pinned=$(look org.gnome.shell favorite-apps)
for a in $(tr -d "[]'," <<<"$pinned"); do
    [ -e "/usr/share/applications/$a" ] || grep -qx "\[Flatpak Preinstall ${a%.desktop}\]" /usr/share/flatpak/preinstall.d/*.preinstall \
        || [ "$a" = com.microsoft.VSCode.desktop ] || bad "the dock pins $a, which nothing installs"
done
[ ! -e /usr/share/dbus-1/services/com.nextcloudgmbh.Nextcloud.service ] && ok "opening Files does not start the Nextcloud client" || bad "opening Files starts the Nextcloud client"
k=/usr/share/kiwi/kiwi-updater
[ -s $k/install.sh ] && [ -s $k/get-kiwi.sh ] && ok "kiwi-updater $(cat $k/RELEASE) for the first start" || bad "kiwi-updater is not in the image"
[ -x /usr/libexec/kiwi-setup ] && systemd-analyze verify /usr/lib/systemd/system/kiwi-setup.service 2>/dev/null \
    && [ -e /usr/lib/systemd/system/multi-user.target.wants/kiwi-setup.service ] && [ -e /usr/lib/systemd/user/graphical-session.target.wants/kiwi-setup.service ] \
    && ok "the Kiwi apps set themselves up" || bad "kiwi-setup does not run by itself"
sleep_conf=$(systemd-analyze cat-config systemd/sleep.conf 2>/dev/null)
for a in AllowSuspend AllowHibernation AllowSuspendThenHibernate AllowHybridSleep; do
    [ "$(grep "^$a=" <<<"$sleep_conf" | tail -1)" = "$a=no" ] && ok "$a=no" || bad "sleep is not off: $a"
done
lid=$(systemd-analyze cat-config systemd/logind.conf 2>/dev/null | grep '^HandleLidSwitch=' | tail -1)
[ "$lid" = HandleLidSwitch=lock ] && ok "closing the lid locks the screen" || bad "the lid: ${lid:-nothing set}"
python3 - <<'PY' && ok "Tiling Shell's layouts read, the four quarters first" || bad "Tiling Shell's layouts do not read"
import json, re, sys
m = re.search(r"^layouts-json='(.*)'$", open("/etc/dconf/db/distro.d/50-kiwi-look").read(), re.M)
layouts = json.loads(m.group(1))
sys.exit(0 if len(layouts) == 5 and len(layouts[0]["tiles"]) == 4 and all(abs(sum(t["width"] * t["height"] for t in l["tiles"]) - 1) < 0.01 for l in layouts) else 1)
PY
for e in $(tr -d "[]'," <<<"$enabled"); do
    [ -d "/usr/share/gnome-shell/extensions/$e" ] || bad "extension $e is on by default but not in the image"
done
dock=$(dconf compile /tmp/look-db /etc/dconf/db/distro.d 2>&1 && dconf dump / 2>/dev/null; true)
grep -q "^dock-position='LEFT'" /etc/dconf/db/distro.d/50-kiwi-look && [ -s /tmp/look-db ] \
    && ok "the dock's defaults read" || bad "the dock's defaults do not read: $dock"

# The -t14amd images: the three kernel modules for the TrackPoint are this
# build's, signed with the key of the certificate in the image, and the boot
# image has no other copy of them. The other images carry none of it.
name=$(jq -r '."image-name"' /usr/share/ublue-os/image-info.json)
kver=$(basename "$(dirname "$img")")
cert=/usr/lib/pki/phoenix-desktop/module-signing.der
# Checks the signature at the end of a module file against a certificate.
signed_by() {  # module file (.ko.xz), certificate (PEM)
    local d size n r; d=$(mktemp -d)
    xz -dc "$1" > "$d/mod"; size=$(stat -c %s "$d/mod")
    if [ "$(tail -c 28 "$d/mod" | tr -d '\0')" != "~Module signature appended~" ]; then rm -rf "$d"; return 2; fi
    n=$(tail -c 32 "$d/mod" | head -c 4 | od -An -tu1 | awk '{ print $1 * 16777216 + $2 * 65536 + $3 * 256 + $4 }')
    head -c $((size - 40 - n)) "$d/mod" > "$d/content"
    tail -c $((40 + n)) "$d/mod" | head -c "$n" > "$d/signature"
    openssl cms -verify -binary -inform DER -in "$d/signature" -content "$d/content" \
        -certfile "$2" -noverify -out /dev/null 2>/dev/null; r=$?
    rm -rf "$d"; return "$r"
}
if [[ "$name" == *-t14amd ]]; then
    pem=$(mktemp)
    openssl x509 -inform DER -in "$cert" -out "$pem" 2>/dev/null && ok "module signing certificate $cert" || bad "no readable certificate at $cert"
    openssl x509 -in "$pem" -noout -ext extendedKeyUsage 2>/dev/null | grep -q '1\.3\.6\.1\.4\.1\.2312\.16\.1\.2' \
        && ok "the certificate is for kernel modules only" || bad "the certificate is not limited to kernel modules"
    for m in i2c_piix4 rmi_core rmi_smbus; do
        f=$(modinfo -k "$kver" -n "$m" 2>/dev/null)
        [[ "$f" == */updates/phoenix-t14amd/* ]] && ok "module $m is this build's" || bad "module $m comes from ${f:-nowhere}"
        [[ "$(modinfo -k "$kver" -F vermagic "$m" 2>/dev/null)" == "$kver "* ]] && ok "module $m is built for $kver" || bad "module $m is not built for $kver"
        signed_by "$f" "$pem"
        case $? in
            0) ok "module $m is signed with the certificate's key" ;;
            2) if [ "${REQUIRE_SIGNED_MODULES:-}" = 1 ]; then bad "module $m is unsigned"
               else echo "warn  module $m is unsigned: a computer with Secure Boot will not load it"; fi ;;
            *) bad "module $m is signed, but not with the certificate's key" ;;
        esac
        # The boot image may leave a module to the system; if it has one, it is this build's.
        inboot=$(grep -E "/${m//_/[_-]}\.ko" <<<"$files")
        if [ -z "$inboot" ] || ! grep -qv 'updates/phoenix-t14amd/' <<<"$inboot"; then ok "boot image has no other copy of $m"
        else bad "boot image has the kernel's own $m"; fi
    done
    rm -f "$pem"
    grep -q '"psmouse.synaptics_intertouch=1"' <<<"$kargs" && ok "kernel argument psmouse.synaptics_intertouch=1" || bad "kernel argument psmouse.synaptics_intertouch=1 missing"
    grep -qx 'softdep i2c_piix4 post: rmi_smbus' /usr/lib/modprobe.d/phoenix-t14amd.conf 2>/dev/null \
        && ok "rmi_smbus loads after i2c_piix4" || bad "no softdep for rmi_smbus"
else
    if grep -q synaptics_intertouch <<<"$kargs" || [ -e "/usr/lib/modules/$kver/updates/phoenix-t14amd" ] \
        || [ -e "$cert" ] || [ -e /usr/lib/modprobe.d/phoenix-t14amd.conf ]; then
        bad "$name carries parts of the -t14amd images"
    else
        ok "$name carries nothing of the -t14amd images"
    fi
fi

# what Bluefin opens and this image does not (build/35-narrower.sh)
open_hid=$(grep -rlE 'hidraw.*MODE="0?66[0-9]"' /usr/lib/udev/rules.d /etc/udev/rules.d 2>/dev/null | xargs -r grep -hE 'KERNEL=="hidraw\*"' | grep -vE 'idVendor|KERNELS==|DRIVERS==|ID_' | grep -v '^#')
[ -z "$open_hid" ] && ok "no rule opens every HID device" || bad "a rule opens every HID device: $open_hid"
grep -q 'idVendor}=="3434", MODE="0660", TAG+="uaccess"' /usr/lib/udev/rules.d/70-phoenix-keychron.rules 2>/dev/null \
    && ok "Keychron keyboards for who sits at the computer" || bad "no rule for Keychron keyboards"
open_usb=$(grep -lE 'MODE:?="0?66[67]"' /usr/lib/udev/rules.d/* /etc/udev/rules.d/* 2>/dev/null | xargs -r grep -hE '^[^#]*(hidraw|"usb"|ttyACM).*MODE:?="0?66[67]"')
[ -z "$open_usb" ] && ok "no rule gives a keyboard or board to every user" || bad "open to every user: $open_usb"
ls /usr/share/ublue-os/privileged-setup.hooks.d/ | grep -q tailscale && bad "the login's setup hands out Tailscale" || ok "the login's setup leaves Tailscale alone"
grep -qE '<allow_(any|inactive|active)>(yes|auth_self)' /usr/share/polkit-1/actions/org.ublue.privileged.user.setup.policy \
    && bad "any account may start the login's setup as root" || ok "the login's setup is for administrators"
[ -s /usr/share/polkit-1/rules.d/10-phoenix-user-setup.rules ] && ok "and needs no password of theirs" || bad "no rule for the login's setup"
on=$(GSETTINGS_BACKEND=memory gsettings get org.gnome.shell enabled-extensions 2>/dev/null)
case $on in
    *gsconnect*) bad "GSConnect is on for a new user: $on" ;;
    *dash-to-dock*) ok "extensions on for a new user: $on" ;;
    *) bad "the extensions of a new user cannot be read: $on" ;;
esac

for f in /usr/bin/kanidm_unixd /usr/bin/kanidm_unixd_tasks; do
    [ -x "$f" ] && ok "has $f" || bad "lacks $f"
done
ls /usr/lib64/libnss_kanidm.so.* >/dev/null 2>&1 && ok "has the Kanidm NSS module" || bad "lacks the Kanidm NSS module"
ls /usr/lib64/security/pam_kanidm.so >/dev/null 2>&1 && ok "has the Kanidm PAM module" || bad "lacks the Kanidm PAM module"

# `ujust toggle-devmode`, run for real with stand-ins for gum (yes to the
# first question, no to the rest) and pkexec (records the switch).
dev=$(mktemp -d)
printf '#!/usr/bin/bash\n[ -e %s/asked ] && exit 1; touch %s/asked\n' "$dev" "$dev" > "$dev/gum"
printf '#!/usr/bin/bash\necho "$*" > %s/switched\n' "$dev" > "$dev/pkexec"
chmod +x "$dev/gum" "$dev/pkexec"
for pair in phoenix-desktop:phoenix-desktop-dx phoenix-desktop-dx:phoenix-desktop \
            phoenix-desktop-nvidia-open:phoenix-desktop-dx-nvidia-open \
            phoenix-desktop-dx-nvidia-open:phoenix-desktop-nvidia-open \
            phoenix-desktop-t14amd:phoenix-desktop-dx-t14amd \
            phoenix-desktop-dx-t14amd:phoenix-desktop-t14amd; do
    from=${pair%%:*} to=${pair#*:}
    rm -f "$dev/asked" "$dev/switched"
    jq -n --arg n "$from" '{"image-name": $n, "image-ref": ("ostree-image-signed:docker://ghcr.io/derlocke-ng/" + $n), "image-tag": "stable"}' > "$dev/info.json"
    IMAGE_INFO_FILE="$dev/info.json" PATH="$dev:$PATH" \
        just -f /usr/share/ublue-os/just/system.just -d / toggle-devmode >/dev/null 2>&1
    got=$(cat "$dev/switched" 2>/dev/null)
    want="bootc switch --enforce-container-sigpolicy ghcr.io/derlocke-ng/$to:stable"
    [ "$got" = "$want" ] && ok "ujust toggle-devmode: $from -> $to" || bad "ujust toggle-devmode on $from: got '$got', want '$want'"
done
rm -rf "$dev"
ref=$(jq -r '."image-ref"' /usr/share/ublue-os/image-info.json)
[ "$ref" = "ostree-image-signed:docker://ghcr.io/derlocke-ng/$name" ] && ok "image-info.json: $name, $ref" || bad "image-info.json: $name, $ref"

grep -q '^PRETTY_NAME="Phoenix Desktop' /usr/lib/os-release && ok "$(grep ^PRETTY_NAME= /usr/lib/os-release)" || bad "os-release does not name Phoenix Desktop"

# The signature check: key, rules, where the signatures are, the boot-time switch.
key=/usr/lib/pki/containers/phoenix-desktop.pub
openssl pkey -pubin -in "$key" -noout 2>/dev/null && ok "signing key $key" || bad "no readable public key at $key"
policy=/etc/containers/policy.json
for n in phoenix-desktop phoenix-desktop-dx phoenix-desktop-nvidia-open phoenix-desktop-dx-nvidia-open \
         phoenix-desktop-t14amd phoenix-desktop-dx-t14amd; do
    r=ghcr.io/derlocke-ng/$n
    jq -e --arg r "$r" --arg k "$key" '.transports.docker[$r] == [{type: "sigstoreSigned", keyPaths: [$k], signedIdentity: {type: "matchRepository"}}]' "$policy" >/dev/null \
        && ok "policy.json requires a signature for $r" || bad "policy.json has no signature rule for $r"
    grep -A1 -F "  $r:" /etc/containers/registries.d/phoenix-desktop.yaml | grep -q 'use-sigstore-attachments: true' \
        && ok "registries.d: sigstore attachments for $r" || bad "registries.d: no sigstore attachments for $r"
done
jq -e '.default == [{type: "reject"}]' "$policy" >/dev/null && ok "policy.json default stays reject" || bad "policy.json default changed"
[ -L /etc/systemd/system/multi-user.target.wants/phoenix-signed-updates.service ] \
    && ok "phoenix-signed-updates.service is enabled" || bad "phoenix-signed-updates.service is not enabled"

# phoenix-signed-updates against a stand-in for bootc: it switches only an
# unchecked phoenix-desktop image, in place, with the signature policy.
stub=$(mktemp -d)
cat > "$stub/bootc" <<'STUB'
#!/usr/bin/bash
if [ "$1" = status ]; then printf '%s\n' "$STUB_STATUS"; else echo "$*" >> "$STUB_CALLS"; fi
STUB
chmod +x "$stub/bootc"
signed_case() {  # image, signature ("" for none), expected bootc call ("" for none)
    local sig="" got
    [ -n "$2" ] && sig=",\"signature\":\"$2\""
    : > "$stub/calls"
    STUB_STATUS="{\"spec\":{\"image\":{\"image\":\"$1\",\"transport\":\"registry\"$sig}}}" STUB_CALLS="$stub/calls" \
        PATH="$stub:$PATH" /usr/libexec/phoenix-signed-updates >/dev/null 2>&1 || { bad "phoenix-signed-updates failed for $1 ${2:-unsigned}"; return; }
    got=$(cat "$stub/calls")
    [ "$got" = "$3" ] && ok "phoenix-signed-updates, $1 ${2:-without signature}: ${3:-no change}" \
        || bad "phoenix-signed-updates, $1 ${2:-without signature}: got '${got}', want '$3'"
}
signed_case ghcr.io/derlocke-ng/phoenix-desktop:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop-dx:stable insecure \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop-dx:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop-dx-nvidia-open:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop-dx-nvidia-open:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop-dx-t14amd:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop-dx-t14amd:stable"
signed_case ghcr.io/derlocke-ng/phoenix-desktop:stable containerPolicy ""
signed_case ghcr.io/derlocke-ng/phoenix-desktop-other:stable "" ""
signed_case ghcr.io/ublue-os/bluefin:stable "" ""
# On a running system /sysroot is mounted read-only, and bootc writes the
# origin under it: the switch must still write there, and /sysroot must stay
# read-only for the rest of the system.
mkdir -p /sysroot && mount -t tmpfs -o ro tmpfs /sysroot
printf '#!/usr/bin/bash\nif [ "$1" = status ]; then printf "%%s\\n" "$STUB_STATUS"; else touch /sysroot/origin && echo "$*" >> "$STUB_CALLS"; fi\n' > "$stub/bootc"
signed_case ghcr.io/derlocke-ng/phoenix-desktop:stable "" \
    "switch --mutate-in-place --enforce-container-sigpolicy ghcr.io/derlocke-ng/phoenix-desktop:stable"
findmnt -n -o OPTIONS /sysroot | tr ',' '\n' | grep -qx ro && ok "phoenix-signed-updates leaves /sysroot read-only for the rest of the system" \
    || bad "phoenix-signed-updates left /sysroot writable for the rest of the system"
umount /sysroot
rm -rf "$stub"

# automatic updates: phoenix-updates stands in front of uupd, and the image says which security fixes it has
systemctl cat uupd.service 2>/dev/null | grep -qx 'ExecStart=/usr/libexec/phoenix-updates' && [ -x /usr/libexec/phoenix-updates ] \
    && ok "phoenix-updates decides what uupd does" || bad "uupd.service does not go through phoenix-updates"
n=$(grep -cE '^FEDORA-[A-Za-z0-9-]+ (exploited|critical|important|moderate|low) [0-9-]{10}$' /usr/share/phoenix-desktop/security-fixes 2>/dev/null)
[ "${n:-0}" -gt 20 ] && [ "$n" = "$(wc -l < /usr/share/phoenix-desktop/security-fixes)" ] \
    && ok "the image lists its $n security fixes" || bad "the list of security fixes is missing, short or not as expected (${n:-0} lines)"
# (were most of them critical or used in attacks, nearly every image would be fetched between the regular updates)
m=$(grep -cE ' (exploited|critical) ' /usr/share/phoenix-desktop/security-fixes 2>/dev/null)
[ "$((${m:-0} * 3))" -lt "${n:-0}" ] && ok "$m of them are critical or used in attacks" || bad "${m:-0} of ${n:-0} security fixes count as critical or used in attacks"
for u in doc-portal-guard game-cpu-guard phoenix-claude-app; do
    systemctl --global is-enabled -q $u.service 2>/dev/null && ok "$u.service is on for every person" || bad "$u.service is not on"
done
[ -e /etc/systemd/user/graphical-session.target.wants/phoenix-restart-notice.timer ] && [ -x /usr/libexec/phoenix-restart-notice ] \
    && ok "the desktop says when a restart waits" || bad "phoenix-restart-notice.timer is not on"
for t in jq skopeo rpm-ostree flatpak uupd notify-send gnome-session-quit; do command -v "$t" >/dev/null && ok "phoenix-updates finds $t" || bad "phoenix-updates needs $t"; done

exit "$fail"
INSIDE
