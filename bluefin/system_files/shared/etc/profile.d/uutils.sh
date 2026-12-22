#!/usr/bin/env bash
# Homebrew's prefix belongs to the first account (brew-setup gives it UID 1000). Another account that ran
# it would run whatever that account put there (security scan of 20 Dec 2026, P7): only its owner does.
if [[ -d "/home/linuxbrew/.linuxbrew/opt/uutils-coreutils/libexec/uubin" && -O /home/linuxbrew/.linuxbrew && $- == *i* ]] ; then
  PATH="/home/linuxbrew/.linuxbrew/opt/uutils-coreutils/libexec/uubin:$PATH" 
  PATH="/home/linuxbrew/.linuxbrew/opt/uutils-diffutils/libexec/uubin:$PATH"
  PATH="/home/linuxbrew/.linuxbrew/opt/uutils-findutils/libexec/uubin:$PATH"
  export PATH
  # Fix compatibility issue with atuin - use GNU stty instead of uutils stty
  # uutils stty has format compatibility issues with GNU stty's saved state
  alias stty='/usr/bin/stty'
fi
