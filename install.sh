#!/usr/bin/env bash
# Copies snapboot to ~/.local/bin and its backends to ~/.local/share/snapboot (or under
# $PREFIX). Does not touch your compositor config: run "snapboot install" afterwards to
# add the login line.
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
prefix=${PREFIX:-$HOME/.local}
dest=$prefix/bin
lib=$prefix/share/snapboot/backends
mkdir -p "$dest" "$lib"
install -m 755 "$here/bin/snapboot" "$dest/snapboot"
install -m 644 "$here"/backends/*.sh "$lib/"
echo "Installed $dest/snapboot and the backends in $lib"
case ":$PATH:" in *":$dest:"*) ;; *) echo "Note: $dest is not in your PATH." ;; esac
