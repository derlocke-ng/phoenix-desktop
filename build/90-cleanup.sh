#!/usr/bin/bash
# Leaves nothing of the build behind: dnf's caches and state, and what dnf and
# the packages' scriptlets put into /run (fapolicyd, the SELinux policy build),
# which bootc's lint rejects in an image.
set -euo pipefail

dnf5 clean all
rm -rf /var/lib/dnf /run/dnf /run/fapolicyd /run/selinux-policy
