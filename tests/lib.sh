# Shared setup for the tests: a fake hyprctl and fixtures that mimic Fran's machines.
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d /tmp/snapboot-test.XXXXXX)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/mock" "$T/conf" "$T/run" "$T/proc" "$T/apps"
export MOCK_DIR=$T/mock SNAPBOOT_HYPRCTL=$AQUI/tests/mock-hyprctl SNAPBOOT_CONFIG=$T/conf/snapboot.conf \
  SNAPBOOT_STATE_DIR=$T/state SNAPBOOT_WS_STATE=$T/wsstate SNAPBOOT_PROC=$T/proc SNAPBOOT_APP_DIRS=$T/apps \
  SNAPBOOT_AUTOSTART=$T/autostart.lua SNAPBOOT_LANG=en XDG_RUNTIME_DIR=$T/run SNAPBOOT_ASSUME_OMARCHY=1 \
  HOME=$T/home XDG_CONFIG_HOME=$T/home/.config XDG_STATE_HOME=$T/home/.local/state
unset HYPRLAND_INSTANCE_SIGNATURE
S=$AQUI/bin/snapboot
OK=0 FAIL=0
check() { local n=$1; shift; if "$@" >/dev/null 2>&1; then OK=$((OK+1)); echo "  ok   $n"; else FAIL=$((FAIL+1)); echo "  FAIL $n"; fi; }
has() { grep -qF -- "$2" <<<"$1"; }
hasnt() { ! grep -qF -- "$2" <<<"$1"; }
resumen() { echo; echo "Result: $OK passed, $FAIL failed"; [[ $FAIL -eq 0 ]]; }

# monitor NAME DESC ID X Y W H SCALE WS [SERIAL]
monitor() { jq -n --arg n "$1" --arg d "$2" --argjson id "$3" --argjson x "$4" --argjson y "$5" --argjson w "$6" --argjson h "$7" --argjson s "$8" --argjson ws "$9" --arg sr "${10:-}" \
  '{id:$id,name:$n,description:$d,serial:$sr,x:$x,y:$y,width:$w,height:$h,scale:$s,transform:0,reserved:[0,30,0,0],activeWorkspace:{id:$ws,name:($ws|tostring)},focused:($id==0)}'; }
# client ADDR CLASS TITLE WS MONITOR X Y W H FLOATING FULLSCREEN PID
client() { jq -n --arg a "$1" --arg c "$2" --arg t "$3" --argjson ws "$4" --argjson m "$5" --argjson x "$6" --argjson y "$7" --argjson w "$8" --argjson h "$9" \
  --argjson fl "${10}" --argjson fs "${11}" --argjson p "${12}" \
  '{address:$a,class:$c,initialClass:$c,title:$t,at:[$x,$y],size:[$w,$h],floating:$fl,fullscreen:$fs,fullscreenClient:0,workspace:{id:$ws,name:($ws|tostring)},monitor:$m,pid:$p,mapped:true,hidden:false,focusHistoryID:0}'; }
arr() { jq -s '.'; }

EXTMON="Example Corp. Example Monitor 27 0000001"; LG1="LG Electronics LG HDR 4K 0x00000011"; LG2="LG Electronics LG HDR 4K 0x00000012"; LG3="LG Electronics LG HDR 4K 0x00000013"
EXT_MON="Example Corp. Example Monitor 27 0000002"; LAP_PANEL="Example Corp. Laptop Panel"

# Desk: 4 monitors, per-monitor blocks 0-3.
desk() {
  { monitor HDMI-A-1 "$EXTMON" 0 2560 1440 3440 1440 1 1 0000001; monitor DP-1 "$LG1" 1 0 1440 3840 2160 1.5 11 0x00000011
    monitor DP-2 "$LG2" 2 6000 1440 3840 2160 1.5 21 0x00000012; monitor DP-3 "$LG3" 3 3000 0 3840 2160 1.5 31 0x00000013; } | arr >"$MOCK_DIR/monitors.json"
  printf '0\tHDMI-A-1\t%s\n1\tDP-1\t%s\n2\tDP-2\t%s\n3\tDP-3\t%s\n' "$EXTMON" "$LG1" "$LG2" "$LG3" >"$T/wsstate"
  { client 0xa1 google-chrome "Webapp · Panel operativo - Google Chrome" 3 0 2572 1482 3416 1386 false 0 2909
    client 0xa2 google-chrome "Webapp - Google Chrome" 13 1 12 1482 2536 1386 false 0 2909
    client 0xa3 org.gnome.Resources Resources 11 1 12 1482 1080 1386 false 0 9720
    client 0xa4 chrome-web.whatsapp.com__-Default WhatsApp 21 2 6012 1482 1200 1386 false 0 4001
    client 0xa5 chrome-fmgjjmmmlfnkbppncabfkddbjimcfncm-Default Gmail 21 2 7212 1482 1200 1386 false 0 4002
    client 0xa6 ChartApp.App "ChartApp · ES · ES (5m)" 2 0 2572 1482 3416 1386 false 0 7001
    client 0xa7 ChartApp.App "ChartApp · NQ · NQ (5m)" 32 3 3012 42 2536 1386 false 0 7001
    client 0xa8 demoapp DemoApp 1 0 2572 1482 1700 1386 false 0 5001
    client 0xa9 calc Calculator 11 1 1500 1700 640 480 true 0 6001
    client 0xaa mpv Video 21 2 6000 1470 3840 2130 false 2 6002; } | arr >"$MOCK_DIR/clients.json"
  echo 0xa8 >"$MOCK_DIR/active"; : >"$MOCK_DIR/dispatch.log"; : >"$MOCK_DIR/launched.log"
  # process and .desktop fixtures
  rm -rf "$T/proc"/*; mkdir -p "$T/proc"/{2909,9720,5001,6001,6002,7001}
  printf '/opt/google/chrome/chrome\0--ozone-platform=wayland\0' >"$T/proc/2909/cmdline"; ln -sfn /opt/google/chrome/chrome "$T/proc/2909/exe"
  printf '/usr/bin/resources\0' >"$T/proc/9720/cmdline"
  printf 'demoapp\0' >"$T/proc/5001/cmdline"
  printf '/usr/bin/calc\0--mode=basic\0' >"$T/proc/6001/cmdline"
  printf '/usr/bin/mpv\0--player-operation-mode=pseudo-gui\0/tmp/a b.mp4\0' >"$T/proc/6002/cmdline"
  printf '/home/u/.local/share/ChartApp/ChartApp.App\0' >"$T/proc/7001/cmdline"
  printf '[Desktop Entry]\nName=Resources\nExec=resources %%U\nStartupWMClass=org.gnome.Resources\n' >"$T/apps/org.gnome.Resources.desktop"
}

# Laptop: laptop panel (block 0) + external monitor (block 1), only the terminal open.
laptop() {
  { monitor eDP-2 "$LAP_PANEL" 0 0 80 2560 1600 1.25 1; monitor DP-3 "$EXT_MON" 1 2048 0 3440 1440 1 11 0000002; } | arr >"$MOCK_DIR/monitors.json"
  printf '0\teDP-2\t%s\n1\tDP-3\t%s\n' "$LAP_PANEL" "$EXT_MON" >"$T/wsstate"
  client 0xb1 Alacritty Alacritty 11 1 2060 40 1700 1380 false 0 1 | arr >"$MOCK_DIR/clients.json"
  echo 0xb1 >"$MOCK_DIR/active"; : >"$MOCK_DIR/dispatch.log"; : >"$MOCK_DIR/launched.log"
}
