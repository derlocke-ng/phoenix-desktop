#!/usr/bin/bash
# Copies system_files/ over the image's root: the dracut and kernel-argument
# files that 30-initramfs.sh and bootc use, and phoenix-signed-updates with its
# service (40-signature-policy.sh).
set -euo pipefail

cp -avf /ctx/system_files/. /

# says to whoever is logged in that a new image waits for a restart (docs/automatic-updates.md)
systemctl --global enable phoenix-restart-notice.timer
# his desktop fixes (docs/fixes.md): the document portal looked after, the processor kept for a running game
systemctl --global enable doc-portal-guard.service game-cpu-guard.service
# the Claude app (docs/kiwi-apps.md)
systemctl --global enable phoenix-claude-app.service
