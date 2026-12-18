#!/usr/bin/env bash
# Copies snapboot to ~/.local/bin (or $PREFIX/bin). Does not touch your Hyprland config:
# run "snapboot install" afterwards to add the login line.
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest=${PREFIX:-$HOME/.local}/bin
mkdir -p "$dest"
install -m 755 "$here/bin/snapboot" "$dest/snapboot"
echo "Installed $dest/snapboot"
case ":$PATH:" in *":$dest:"*) ;; *) echo "Note: $dest is not in your PATH." ;; esac
