#!/usr/bin/env bash
# Drive a private Xvfb display only. Optional destination for demo renders.
set -eu
source "$(dirname "$0")/lib.sh"
desk
sed -e 's/\[app browser\]/[app Google Chrome 2]/' -e '/^command = google-chrome$/a url = https://example.org/start' \
    "$AQUI/tests/fixtures/ui-demo.conf" > "$SNAPBOOT_CONFIG"
export SNAPBOOT_BIN=$S SNAPBOOT_UI_AUTORUN=test SNAPBOOT_LANG=es GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1
export GDK_BACKEND=x11
timeout 30 xvfb-run -a -s "-screen 0 1600x1000x24" bash -c 'export TEST_DISPLAY=$DISPLAY; exec python3 -I "$@"' _ "$AQUI/tests/ui-detail.py" "$@"
