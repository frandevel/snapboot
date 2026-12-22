#!/usr/bin/env bash
# Real GTK and CLI, fake monitors and a delayed rename acknowledgement.
set -eu
source "$(dirname "$0")/lib.sh"
desk
cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"
export SNAPBOOT_BIN=$S SNAPBOOT_UI_AUTORUN=test SNAPBOOT_LANG=es GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1
export TMPDIR=$T PATH="$T:$PATH"
cat > "$T/mv" <<'MOCK'
#!/bin/bash
/usr/bin/mv "$@" || exit
case "${@: -1}" in
  */slow.conf) sleep 1 ;;
  */bytes.conf) printf '\377\n' >&2 ;;
esac
MOCK
chmod +x "$T/mv"
timeout 30 xvfb-run -a python3 -I "$AQUI/tests/ui-export.py"
