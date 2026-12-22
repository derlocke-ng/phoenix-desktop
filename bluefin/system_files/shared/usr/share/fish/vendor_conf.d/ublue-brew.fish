#!/usr/bin/fish
#shellcheck disable=all
# Overlaid on ublue-os/brew's file of the same name (github.com/ublue-os/brew, Apache-2.0, at 15d3e69). The only
# change: Homebrew's prefix belongs to the first account (brew-setup gives it UID 1000). Another account that ran
# it would run whatever that account put there (security scan of 20 Dec 2026, P7): only its owner does.
if status --is-interactive
    if test -d /home/linuxbrew/.linuxbrew; and test -O /home/linuxbrew/.linuxbrew
        /home/linuxbrew/.linuxbrew/bin/brew shellenv fish | source

        # Prioritize system binaries to prevent brew overriding things like dbus
        fish_add_path --move --append --path (brew --prefix)/bin (brew --prefix)/sbin

        if test -d (brew --prefix)/share/fish/completions
            set -ga fish_complete_path (brew --prefix)/share/fish/completions
        end
        if test -d (brew --prefix)/share/fish/vendor_completions.d
            set -ga fish_complete_path (brew --prefix)/share/fish/vendor_completions.d
        end
    end
end
