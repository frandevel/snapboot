#!/usr/bin/env bash
# Copies snapboot to ~/.local/bin and its backends to ~/.local/share/snapboot (or under
# $PREFIX). Does not touch your compositor config: run "snapboot install" afterwards to
# add the login line (and "snapboot install --bar" for the bar icon).
set -eu
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
prefix=${PREFIX:-$HOME/.local}
dest=$prefix/bin
lib=$prefix/share/snapboot/backends
plug=$prefix/share/snapboot/omarchy-plugin
mkdir -p "$dest" "$lib" "$plug"
install -m 755 "$here/bin/snapboot" "$dest/snapboot"
install -m 755 "$here/bin/snapboot-ui" "$dest/snapboot-ui"
mkdir -p "$prefix/share/applications" "$prefix/share/icons"
install -m 644 "$here/data/io.github.frandevel.snapboot.desktop" "$prefix/share/applications/"
cp -r "$here/data/icons/hicolor" "$prefix/share/icons/"
install -m 644 "$here"/backends/*.sh "$lib/"
install -m 644 "$here"/omarchy-plugin/* "$plug/"
echo "Installed $dest/snapboot, $dest/snapboot-ui (needs python-gobject, python-cairo, gtk4 and libadwaita), the launcher entry and the icons, the backends in $lib and the bar plugin in $plug"
case ":$PATH:" in *":$dest:"*) ;; *) echo "Note: $dest is not in your PATH." ;; esac
