#!/usr/bin/python3
"""The two recipes without Universal Blue's servers: alone.py FOLDER, where FOLDER holds copies of bluefin/ and ublue-main/.

For the day when nobody publishes their kernel modules and packages any more (or they are down for a while). The base then has Fedora's own
kernel, signed by Fedora, and Fedora's own updater. What it lacks is named here, and only this: the modules v4l2loopback and zfs, the
drivers of Universal Blue's akmods collection, uupd, and oversteer-udev (the rules that let a user set up a steering wheel). Everything
else comes from Fedora, the recipes kept in this repository, and the projects the recipes name.

Each change has to find its place exactly once. When the recipes change so that one does not, this fails, and so does the monthly drill
(.github/workflows/base.yml): while Universal Blue is still there, and not on the day it is needed.
"""
import os
import re
import sys

CHANGES = {
    "ublue-main/Containerfile": [
        (r"FROM \$\{IMAGE_REGISTRY\}/akmods:main-[^\n]* AS akmods\n", ""),
        (r"    --mount=type=bind,from=akmods,src=/rpms/ublue-os,dst=/tmp/akmods-rpms \\\n", ""),
        (r"    --mount=type=bind,from=akmods,src=/kernel-rpms,dst=/tmp/kernel-rpms \\\n", ""),
    ],
    "ublue-main/build_files/install.sh": [
        (r"# Add COPRs\ndnf5 -y copr enable ublue-os/packages\ndnf5 -y copr enable ublue-os/staging\n", ""),
        (r"    ublue-os-just \\\n    ublue-os-luks \\\n    ublue-os-signing \\\n    ublue-os-update-services \\\n    /tmp/akmods-rpms/\*\.rpm \\\n", ""),
        # (the policy with Universal Blue's key is laid over it by Bluefin's recipe)
        (r"mv /usr/etc/containers/policy\.json /etc/containers/policy\.json\n", ""),
        # Fedora's kernel stays: all from its removal to the locking of the other one goes
        (r"KERNEL_PKGS=\(kernel .*?\ndnf5 versionlock add kernel kernel-core kernel-modules kernel-modules-core kernel-modules-extra\n", ""),
    ],
    # (the one package of the list that only Universal Blue builds)
    "ublue-main/packages.json": [
        (r' *"oversteer-udev",\n', ""),
    ],
    "ublue-main/build_files/post-install.sh": [
        (r"systemctl enable flatpak-system-update\.timer\nsystemctl --global enable flatpak-user-update\.timer\n", ""),
        (r"cp /usr/share/ublue-os/update-services/etc/rpm-ostreed\.conf /etc/rpm-ostreed\.conf\n", ""),
        (r"dnf5 -y copr remove ublue-os/staging\ndnf5 -y copr remove ublue-os/packages\n", ""),
    ],
    "bluefin/build_files/base/04-packages.sh": [
        (r'copr_install_isolated "ublue-os/packages" "uupd"\n(?=\n)', ""),
    ],
    "bluefin/build_files/base/17-cleanup.sh": [
        (r"systemctl enable uupd\.timer\n", ""),
        # Fedora's updater stages the new image, as uupd did
        (r"systemctl disable rpm-ostreed-automatic\.timer\n", "systemctl enable rpm-ostreed-automatic.timer\n"),
    ],
    "bluefin/build_files/base/20-tests.sh": [
        (r"    uupd\n", ""),
        (r"    uupd\.timer\n", "    rpm-ostreed-automatic.timer\n"),
    ],
    "bluefin/build_files/dx/00-dx.sh": [
        (r"sed -i 's@enabled=1@enabled=0@g' /etc/yum\.repos\.d/_copr_ublue-os-akmods\.repo\n", ""),
    ],
}
# in place of Bluefin's 03-install-kernel-akmods.sh: the kernel is there already, only what fits it is added
KERNEL = r"""#!/usr/bin/bash
echo "::group:: ===$(basename "$0")==="
set -eoux pipefail
KERNEL=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)
dnf5 -y upgrade zstd libzstd
dnf5 -y install "kernel-devel-$KERNEL"
dnf5 versionlock add kernel kernel-devel kernel-devel-matched kernel-core kernel-modules kernel-modules-core kernel-modules-extra
echo "::endgroup::"
"""


def main(folder):
    for path, changes in CHANGES.items():
        p = os.path.join(folder, path)
        with open(p) as f:
            text = f.read()
        for old, new in changes:
            text, n = re.subn(old, lambda _m: new, text, flags=re.S)
            if n != 1:
                sys.exit("alone.py: %s has changed: %d places for %r" % (path, n, old[:70]))
        with open(p, "w") as f:
            f.write(text)
    with open(os.path.join(folder, "bluefin/build_files/base/03-install-kernel-akmods.sh"), "w") as f:
        f.write(KERNEL)
    left = []
    for d in ("ublue-main", "bluefin/build_files", "bluefin/Containerfile"):
        top = os.path.join(folder, d)
        files = [top] if os.path.isfile(top) else [os.path.join(r, n) for r, _d, names in os.walk(top) for n in names]
        for p in files:
            with open(p, errors="replace") as f:
                for i, line in enumerate(f, 1):
                    if not line.lstrip().startswith("#") and re.search(r"copr\w* [^#]*ublue-os|docker://ghcr\.io/ublue-os|FROM .*ublue-os/akmods", line):
                        left.append("%s:%d: %s" % (os.path.relpath(p, folder), i, line.strip()[:90]))
    if left:
        sys.exit("alone.py: still from Universal Blue's servers:\n  " + "\n  ".join(left))
    print("alone.py: the recipes take nothing from Universal Blue's servers but the two images base.sh names")


if __name__ == "__main__":
    main(sys.argv[1])
