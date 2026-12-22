#!/usr/bin/env bash
# Overlaid on ublue-os/brew's file of the same name (github.com/ublue-os/brew, Apache-2.0, at 15d3e69). The only
# change: Homebrew's prefix belongs to the first account (brew-setup gives it UID 1000). Another account that ran
# it would run whatever that account put there (security scan of 20 Dec 2026, P7): only its owner does.

# Prioritize system binaries to prevent brew overriding things like dbus
# See: https://github.com/ublue-os/brew/blob/54b30cc07d3211fca65ca5cc724e9812c8c79b77/system_files/usr/lib/systemd/system/brew-upgrade.service#L17-L22
if [[ -z "${HOMEBREW_PREFIX:-}" && -d /home/linuxbrew/.linuxbrew && -O /home/linuxbrew/.linuxbrew && ! "$PATH" =~ "/home/linuxbrew/.linuxbrew" ]]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv | grep -Ev '\bPATH=')"
  HOMEBREW_PREFIX="${HOMEBREW_PREFIX:-/home/linuxbrew/.linuxbrew}"
  export PATH="${PATH}:${HOMEBREW_PREFIX}/bin:${HOMEBREW_PREFIX}/sbin"
fi
