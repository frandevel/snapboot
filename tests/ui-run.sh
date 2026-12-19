#!/usr/bin/env bash
# Runs snapboot-ui headless (Xvfb) with the fake hyprctl and generic data.
# Usage: tests/ui-run.sh AUTORUN-SCRIPT [aurora|laptop]   (needs xvfb-run and python-gobject)
source "$(dirname "$0")/lib.sh"
${2:-aurora}
SNAPBOOT_CONFIG=$T/conf/snapboot.conf
[[ -n ${UI_NOCONF:-} ]] || cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"
export SNAPBOOT_BIN=$S SNAPBOOT_UI_AUTORUN="$1" SNAPBOOT_LANG=${UI_LANG:-es} GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1
timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" 2>&1 | grep -v libEGL
echo "exit=${PIPESTATUS[0]}"
