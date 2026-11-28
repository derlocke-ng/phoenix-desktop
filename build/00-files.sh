#!/usr/bin/bash
# Copies system_files/ over the image's root: the dracut and kernel-argument
# files that 30-initramfs.sh and bootc use, and phoenix-signed-updates with its
# service (40-signature-policy.sh).
set -euo pipefail

cp -avf /ctx/system_files/. /
