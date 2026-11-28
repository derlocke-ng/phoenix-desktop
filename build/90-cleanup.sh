#!/usr/bin/bash
# Leaves nothing of the build behind: dnf's caches and state, and what dnf put
# into /run, which bootc's lint rejects in an image.
set -euo pipefail

dnf5 clean all
rm -rf /var/lib/dnf /run/dnf
