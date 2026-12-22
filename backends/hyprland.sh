# Snapboot backend: Hyprland (0.55+ with the Lua configuration), tuned for Omarchy.
# Sourced by bin/snapboot; never run on its own. See docs/porting.md
# for the contract every backend follows.
#
# Everything that talks to hyprctl, depends on Hyprland's window model or on Omarchy's
# workspace layout lives here. The core only calls the wm_* functions below.

WM_NAME=hyprland
WM_NOT_RUNNING="Hyprland is not running (no HYPRLAND_INSTANCE_SIGNATURE)."
HYPRCTL=${SNAPBOOT_HYPRCTL:-hyprctl}
WS_STATE=${SNAPBOOT_WS_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/monitors/workspaces}
AUTOSTART=${SNAPBOOT_AUTOSTART:-${XDG_CONFIG_HOME:-$HOME/.config}/hypr/autostart.lua}
MARK_BEGIN='-- >>> snapboot (managed by "snapboot install"; do not edit) >>>'
MARK_END='-- <<< snapboot <<<'

# --- session ------------------------------------------------------------------
# Is there a running session to talk to? (Also finds the newest Hyprland instance
# when run from ssh or a plain terminal.) Returns 1 when there is none.
wm_connect() {
  [[ -n ${SNAPBOOT_HYPRCTL:-} || -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && return 0
  local d; d=$(ls -1t "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" 2>/dev/null | head -1)
  [[ -n $d ]] || return 1
  export HYPRLAND_INSTANCE_SIGNATURE=$d
}

# --- reading the desktop ------------------------------------------------------
# JSON arrays in Hyprland's own shape (the schema the core expects, see README).
wm_monitors() { "$HYPRCTL" monitors -j 2>/dev/null || echo '[]'; }
wm_clients()  { "$HYPRCTL" clients -j 2>/dev/null || echo '[]'; }
wm_active()   { "$HYPRCTL" activewindow -j 2>/dev/null | jq -r '.address? // empty' 2>/dev/null; }

# --- desktops (Omarchy workspace blocks) --------------------------------------
# Omarchy gives every monitor a block of ten workspaces (block*10+1 … block*10+10),
# kept by the monitor's description in $WS_STATE. Slot 3 on the monitor of block 1 is
# workspace 13. Without the state file the block is read from its current workspace.
hypr_block_of() {
  local mon=$1 desc name b aws
  desc=$(jq -r '.description' <<<"$mon"); name=$(jq -r '.name' <<<"$mon")
  if [[ -r $WS_STATE ]]; then
    b=$(awk -F'\t' -v d="$desc" '$3==d {print $1; exit}' "$WS_STATE")
    [[ -z $b ]] && b=$(awk -F'\t' -v n="$name" '$2==n {print $1; exit}' "$WS_STATE")
  fi
  if [[ -z ${b:-} ]]; then aws=$(jq -r '.activeWorkspace.id' <<<"$mon"); b=$(( (aws > 0 ? aws - 1 : 0) / 10 )); fi
  echo "$b"
}
# monitor_json slot(1-10) → the compositor's id of that desktop on that monitor.
wm_desktop_id() { echo $(( $(hypr_block_of "$1") * 10 + $2 )); }
# desktop id → slot 1-10 on the monitor that owns it.
wm_desktop_slot() { local id=$1; echo $(( id - ( (id - 1) / 10 ) * 10 )); }
# desktop id, monitors_json → description of the monitor that owns that desktop ("" = unknown).
wm_desktop_owner() {
  local id=$1 mons=$2 b desc=""; b=$(( (id - 1) / 10 ))
  [[ -r $WS_STATE ]] && desc=$(awk -F'\t' -v b="$b" '$1==b {print $3; exit}' "$WS_STATE")
  if [[ -z $desc ]]; then   # live fallback: whichever monitor shows a workspace of that block
    desc=$(jq -r --argjson lo $((b*10+1)) --argjson hi $((b*10+10)) '[.[]|select(.activeWorkspace.id>=$lo and .activeWorkspace.id<=$hi)]|first|.description // empty' <<<"$mons")
  fi
  echo "$desc"
}
# Monitor descriptions in the order the backend prefers for a fallback (one per line).
wm_monitor_order() { [[ -r $WS_STATE ]] && sort -n "$WS_STATE" | awk -F'\t' '{print $3}'; return 0; }

# --- acting on windows ---------------------------------------------------------
# A Hyprland Lua dispatch. In a dry run it is only printed.
hypr_dispatch() {
  if [[ ${DRY:-0} == 1 ]]; then printf '    hyprctl dispatch %s\n' "$1"; return 0; fi
  local out; out=$("$HYPRCTL" dispatch "$1" 2>&1)
  [[ $out == ok* ]] || log "dispatch failed: $1 -> ${out:-no output}"
}

# Give the keyboard focus to a window.
wm_focus() { hypr_dispatch "hl.dsp.focus({ window = \"address:$1\" })"; }

# Put a window on its desktop and in its mode. Sets PLACED_WS to the desktop id.
#   wm_place ADDRESS MONITOR_JSON SLOT MODE GEOMETRY_PERCENT   (mode: tile|float|fullscreen)
wm_place() {
  local addr=$1 mon=$2 slot=$3 mode=$4 geom=$5 ws w fl=false fs=0 cur px
  ws=$(wm_desktop_id "$mon" "$slot"); w="window = \"address:$addr\""
  cur=$(wm_clients | jq -c --arg a "$addr" '[.[]|select(.address==$a)]|first // {}')
  fl=$(jq -r '.floating // false' <<<"$cur"); fs=$(jq -r '.fullscreen // 0' <<<"$cur")
  hypr_dispatch "hl.dsp.window.move({ workspace = \"$ws\", follow = false, $w })"
  case $mode in
    tile)
      [[ $fs == 2 || $fs == 3 ]] && hypr_dispatch "hl.dsp.window.fullscreen({ mode = \"fullscreen\", action = \"unset\", $w })"
      [[ $fl == true ]] && hypr_dispatch "hl.dsp.window.float({ action = \"off\", $w })" ;;
    float)
      [[ $fl == true ]] || hypr_dispatch "hl.dsp.window.float({ action = \"on\", $w })"
      if [[ -n $geom ]]; then
        px=$(geom_px "$mon" "$geom"); local X Y W H; read -r X Y W H <<<"$px"
        hypr_dispatch "hl.dsp.window.resize({ $w, x = $W, y = $H, relative = false })"
        hypr_dispatch "hl.dsp.window.move({ $w, x = $X, y = $Y, relative = false })"
      fi ;;
    fullscreen)
      [[ $fl == true ]] && hypr_dispatch "hl.dsp.window.float({ action = \"off\", $w })"
      hypr_dispatch "hl.dsp.window.fullscreen({ mode = \"fullscreen\", action = \"set\", $w })" ;;
  esac
  PLACED_WS=$ws
}

# --- the configurator's own window -----------------------------------------------
# Make the next window of CLASS open floating, centred on the focused monitor, at WxH
# (logical pixels; by default 85% of the room the bars leave, at most 1920x1200). It is a
# rule in the running session, set before the window exists, so the window never takes a
# tile and never reshuffles the others (which a capture is about to read). It is not
# written to the user's configuration: each launch replaces the last one's, and a reload
# or a new login drops it. Prints the size it chose, as WxH.
#   wm_ui_window CLASS [WxH]
wm_ui_window() {
  local rx=$1 want=${2:-} size w h
  rx="^${rx//./[.]}\$"
  size=$(wm_monitors | jq -r --arg want "$want" '
    ([.[]|select(.focused)]|first) // .[0] // {} |
    (.scale // 1) as $s | ((.transform // 0) % 2 == 1) as $rot | (.reserved // [0,0,0,0]) as $r |
    ((if $rot then .height else .width end // 1520) / $s - $r[0] - $r[2]) as $aw |
    ((if $rot then .width else .height end // 900) / $s - $r[1] - $r[3]) as $ah |
    ($want | capture("^(?<w>[0-9]+)x(?<h>[0-9]+)$")? // null) as $u |
    if $u then [($u.w|tonumber), ($u.h|tonumber)] else [([$aw * 0.85, 1920] | min), ([$ah * 0.85, 1200] | min)] end |
    [([.[0], $aw] | min), ([.[1], $ah] | min)] | map(floor) | "\(.[0]) \(.[1])"') || return 1
  read -r w h <<<"$size"
  [[ $w =~ ^[0-9]+$ && $h =~ ^[0-9]+$ && $w -gt 0 && $h -gt 0 ]] || return 1
  local lua="if snapboot_ui_rule then snapboot_ui_rule:set_enabled(false) end; snapboot_ui_rule = hl.window_rule({ match = { class = \"$rx\" }, float = true, center = true, size = { $w, $h } })"
  if [[ ${DRY:-0} == 1 ]]; then printf '    hyprctl eval %s\n' "$lua"
  else
    local out; out=$("$HYPRCTL" eval "$lua" 2>&1)
    [[ $out == ok* ]] || { log "window rule failed: ${out:-no output}"; return 1; }
  fi
  echo "${w}x${h}"
}

# --- login autostart -------------------------------------------------------------
# Add / remove the line that runs "snapboot apply" when the session starts.
#   wm_autostart_install SNAPBOOT_PATH
wm_autostart_install() {
  mkdir -p "$(dirname "$AUTOSTART")"; [[ -e $AUTOSTART ]] || : >"$AUTOSTART"
  if grep -qF -- "$MARK_BEGIN" "$AUTOSTART"; then t "Already installed in %s\n" "$AUTOSTART"; return 0; fi
  grep -q 'escritorios-restaurar' "$AUTOSTART" && t "Warning: %s also starts escritorios-restaurar; remove that line or apps will open twice.\n" "$AUTOSTART"
  [[ -s $AUTOSTART && $(tail -c1 "$AUTOSTART" | wc -l) -eq 0 ]] && echo >>"$AUTOSTART"
  # Quote the executable for the shell, then encode the command as a Lua string.
  local command literal
  printf -v command '%q apply' "$1"
  literal=$(jq -rn --arg command "$command" '$command | @json') || return 1
  { echo "$MARK_BEGIN"; printf 'o.exec_on_start(%s)\n' "$literal"; echo "$MARK_END"; } >>"$AUTOSTART"
  t "Installed: autostart line added to %s\n" "$AUTOSTART"
}
# wm_autostart_file / wm_autostart_installed: where the login line goes and whether it is there.
wm_autostart_file() { echo "$AUTOSTART"; }
wm_autostart_installed() { [[ -f $AUTOSTART ]] && grep -qF -- "$MARK_BEGIN" "$AUTOSTART"; }
wm_autostart_uninstall() {
  if [[ -f $AUTOSTART ]] && grep -qF -- "$MARK_BEGIN" "$AUTOSTART"; then
    cp -f "$AUTOSTART" "$AUTOSTART.snapboot-bak"
    awk -v b="$MARK_BEGIN" -v e="$MARK_END" '$0==b{skip=1;next} $0==e{skip=0;next} !skip' "$AUTOSTART" >"$AUTOSTART.tmp" && mv -f "$AUTOSTART.tmp" "$AUTOSTART"
    rm -f "$AUTOSTART.snapboot-bak"
    t "Uninstalled: autostart line removed from %s\n" "$AUTOSTART"
  else t "Nothing to uninstall in %s\n" "$AUTOSTART"; fi
}
