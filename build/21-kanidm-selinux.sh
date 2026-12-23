#!/usr/bin/bash
# SELinux for logins with the network's accounts (kiwi-kanidm2.cil). In the image it is part of the policy the image brings, so a
# computer's own copy in /etc stays untouched and goes on taking Fedora's newer policies.
set -euo pipefail

semodule -n -i /ctx/build/kiwi-kanidm2.cil
semodule -l | grep -qx kiwi-kanidm2
echo "SELinux: $(matchpathcon -n /run/kanidm-unixd/sock) for kanidm-unixd's socket"
