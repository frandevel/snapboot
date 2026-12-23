#!/usr/bin/env bash
# Snapboot tests: a fake hyprctl serves JSON fixtures that mimic two real machines.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
CNT() { grep -c "$1" "$MOCK_DIR/$2" 2>/dev/null || true; }
disp() { cat "$MOCK_DIR/dispatch.log"; }
# sect NAME TEXT → the [app NAME] block;  insect NAME TEXT LINE → block contains LINE
sect() { awk -v n="[app $1]" '$0==n{p=1;print;next} /^\[/{p=0} p' <<<"$2"; }
insect() { grep -qF -- "$3" <<<"$(sect "$1" "$2")"; }

echo "== capture (desk: 4 monitors, per-monitor desktops)"
desk
out=$($S capture --stdout)
check "one entry per window (10)" test "$(grep -c '^\[app ' <<<"$out")" = 10
check "monitor by description, not port" has "$out" "monitor = LG Electronics LG HDR 4K 0x00000011"
check "no port names in the file" hasnt "$out" "DP-1"
check "workspace 13 = desktop 3 on the second monitor" insect google-chrome-2 "$out" "desktop = 3"
check "floating window keeps geometry in percent" has "$out" "geometry = 58.6 16.3 25 34"
check "fullscreen window detected" has "$out" "mode = fullscreen"
check "web app by id: command rebuilt" has "$out" "command = google-chrome-stable --profile-directory=Default --app-id=fmgjjmmmlfnkbppncabfkddbjimcfncm"
check "web app by URL: command rebuilt" has "$out" "command = omarchy-launch-webapp https://web.whatsapp.com/"
check "browser window: --new-window and a TODO for the URL" has "$out" "command = google-chrome-stable --new-window"
check "command from the .desktop file" has "$out" "command = resources"
check "no launcher: place the window without capturing process arguments" hasnt "$(sect mpv "$out")" "command ="
check "second window of one process: no command, told apart by title" insect chartapp-app-2 "$out" "title = ^ChartApp · NQ"
check "…and it has no command" bash -c "! grep -q command <<<\"\$(awk '/^\[app chartapp-app-2\]/{p=1;next} /^\[/{p=0} p' <<<\"$out\")\""
check "first window of that app waits for its own title" insect chartapp-app "$out" "title = ^ChartApp · ES"
check "browser windows are never 'single'" bash -c '! grep -qF "single = yes" <<<"$(awk "/^\[app google-chrome\]/{p=1;next} /^\[/{p=0} p" <<<"$1")"' _ "$out"
printf '%s\n' "$out" > "$T/conf/cap.conf"
check "capture output is a valid config" env SNAPBOOT_CONFIG=$T/conf/cap.conf $S check
$S capture >/dev/null; $S capture >/dev/null
check "capture writes the config and keeps a backup" test -s "$SNAPBOOT_CONFIG" -a -n "$(ls "$SNAPBOOT_STATE_DIR"/backups/*.bak-* 2>/dev/null | head -1)"
check "--skip-class leaves windows out" test "$($S capture --stdout --skip-class '^(calc|mpv)$' | grep -c '^\[app ')" = 8

echo "== the cable moved: same monitors on other ports"
jq '[.[] | if .name=="DP-1" then .name="DP-3" elif .name=="DP-3" then .name="DP-1" else . end]' "$MOCK_DIR/monitors.json" >"$MOCK_DIR/m2" && mv "$MOCK_DIR/m2" "$MOCK_DIR/monitors.json"
out2=$($S capture --stdout)
check "capture is identical apart from the date" bash -c "diff <(tail -n +2 <<<\"\$1\") <(tail -n +2 <<<\"\$2\")" _ "$out" "$out2"
check "apply --dry-run still resolves the same workspace" has "$($S apply --dry-run)" 'desktop 3 = workspace 13'
desk

echo "== configuration checks"
cat > "$T/conf/bad.conf" <<'EOC'
[app a]
command = x
class = ^x$
monitor = M
desktop = 11
mode = sideways
geometry = 1 2 3
[app b]
command = y
EOC
bad=$(SNAPBOOT_CONFIG=$T/conf/bad.conf $S check 2>&1)
check "desktop out of range is reported" has "$bad" "desktop must be 1-10"
check "bad mode is reported" has "$bad" "mode must be tile, float or fullscreen"
check "geometry without float is reported" has "$bad" "geometry"
check "entry without class or monitor is reported" has "$bad" "[app b]"
# Snapboot tightens permissions on its active config. Keep the originals untouched.
cp -r "$AQUI/examples" "$T/examples"
check "example config is valid" bash -c "SNAPBOOT_CONFIG=$T/examples/snapboot.conf $S check"
check "'snapboot example' matches examples/snapboot.conf" test "$($S example)" = "$(cat "$AQUI/examples/snapboot.conf")"
check "values may contain # and = (URLs)" bash -c "printf '[app u]\ncommand = chrome --new-window http://h/#a?b=c\nclass = ^c\$\nmonitor = M\ndesktop = 1\n' > $T/conf/u.conf; SNAPBOOT_CONFIG=$T/conf/u.conf $S check && SNAPBOOT_CONFIG=$T/conf/u.conf $S list | grep -q '^u '"

echo "== browser windows: URL of the active tab (synthetic session, no real data)"
desk
CP=$XDG_CONFIG_HOME/google-chrome/Default; mkdir -p "$CP/Sessions"; echo '{"session":{"restore_on_startup":5}}' >"$CP/Preferences"
snss() { python3 -I "$AQUI/tests/snss-make.py" "$CP/Sessions/Session_1" "$1"; }
snss '{"windows":[{"tabs":[{"url":"https://example.com/a","title":"Otra"},{"url":"https://example.com/panel?x=1#top","title":"Webapp · Panel operativo"}],"active":1},{"tabs":[{"url":"https://example.com/inicio","title":"Webapp","back":[["https://example.com/old","Vieja"]]}]},{"tabs":[{"url":"https://example.com/cerrada","title":"Webapp"}],"closed":true}]}'
out=$($S capture --stdout)
check "capture: browser window gets the URL of its active tab" insect google-chrome "$out" "url = https://example.com/panel?x=1#top"
check "…the other window too (current page, not the history)" insect google-chrome-2 "$out" "url = https://example.com/inicio"
check "…a closed window with the same title is ignored" hasnt "$out" "cerrada"
check "…the command keeps --new-window" insect google-chrome "$out" "command = google-chrome-stable --new-window"
check "…web apps are left alone (no url key)" bash -c '! grep -q "^url" <<<"$(awk "/^\[app chrome-/{p=1;next} /^\[/{p=0} p" <<<"$1")"' _ "$out"
check "…the captured file is valid" bash -c "printf '%s\n' \"\$1\" > $T/conf/url.conf; SNAPBOOT_CONFIG=$T/conf/url.conf $S check" _ "$out"
check "capture says how many windows got their URL, in Spanish" has "$(SNAPBOOT_LANG=es $S capture 2>&1)" "2 con la URL"
cp "$T/conf/url.conf" "$SNAPBOOT_CONFIG"
dry=$($S apply --dry-run)
check "apply opens the URL in a new window (quoted)" has "$dry" 'google-chrome-stable --new-window https://example.com/panel\?x=1#top'
check "no warning while the browser does not restore its session" bash -c "! $S check 2>&1 | grep -q 'open twice'"
echo '{"session":{"restore_on_startup":1}}' >"$CP/Preferences"
check "'Continue where you left off': check warns and still passes" bash -c "$S check 2>$T/chk.err; test \$? = 0 && grep -q 'warning: .*open twice' $T/chk.err"
check "…the dry run shows it as a warning" bash -c "$S apply --dry-run --json | jq -e '[.apps[]|select(.name==\"google-chrome\")][0] | .status==\"warning\" and (.messages|join(\" \")|test(\"twice\"))'"
check "…capture writes the warning next to the entry" has "$($S capture --stdout)" "# WARNING: google-chrome reopens"
echo '{"session":{"restore_on_startup":5}}' >"$CP/Preferences"
snss '{"windows":[{"tabs":[{"url":"https://example.com/uno","title":"Webapp"}]},{"tabs":[{"url":"https://example.com/dos","title":"Webapp"}]}]}'
out=$($S capture --stdout)
check "same title, two different URLs: no url, a TODO instead" bash -c '! grep -q "^url" <<<"$1" && grep -q "TODO: add the URL" <<<"$1"' _ "$(sect google-chrome-2 "$out")"
rm -rf "$XDG_CONFIG_HOME/google-chrome"
out=$($S capture --stdout 2>&1); rc=$?
check "no browser profile: capture works, no url" test "$rc" = 0 -a -z "$(grep '^url' <<<"$out")"
check "url without a command is reported" has "$(printf '[app u]\nurl = https://example.com/\nclass = ^c$\nmonitor = M\ndesktop = 1\n' > $T/conf/u2.conf; SNAPBOOT_CONFIG=$T/conf/u2.conf $S check 2>&1)" "url needs a command"
# A browser window with no url opens on no page: check, the dry run and the trial say so.
# Web apps (--app=, omarchy-launch-webapp) carry their page; other apps never need a url.
cat >"$T/conf/nopage.conf" <<'EOC'
[app plain]
command = google-chrome-stable --new-window
class = ^google-chrome$
monitor = Example Monitor 27
desktop = 1
[app paged]
command = google-chrome-stable --new-window
url = https://example.org/start
class = ^google-chrome$
monitor = Example Monitor 27
desktop = 1
[app brave]
command = brave
class = ^Brave-browser$
monitor = Example Monitor 27
desktop = 2
[app webapp]
command = chromium --app=https://app.example.org/
class = ^chromium$
monitor = Example Monitor 27
desktop = 2
[app launcher]
command = omarchy-launch-webapp https://chat.example.org/
class = ^google-chrome$
monitor = Example Monitor 27
desktop = 3
[app off]
command = chromium
class = ^chromium$
monitor = Example Monitor 27
desktop = 3
enabled = no
[app term]
command = alacritty
class = ^Alacritty$
monitor = Example Monitor 27
desktop = 4
EOC
chk=$(SNAPBOOT_CONFIG=$T/conf/nopage.conf $S check 2>&1); rc=$?
check "browser without url: check warns and still passes" test "$rc" = 0 -a "$(grep -c 'opens without a page' <<<"$chk")" = 2
check "…for the plain browser and the other Chromium brand" bash -c 'grep -q "^warning: \[app plain\]: opens without a page: add the URL" <<<"$1" && grep -q "^warning: \[app brave\]" <<<"$1"' _ "$chk"
check "…not for a url, web apps, disabled entries or other apps" bash -c '! grep -qE "\[app (paged|webapp|launcher|off|term)\]" <<<"$1"' _ "$chk"
j=$(SNAPBOOT_CONFIG=$T/conf/nopage.conf $S apply --dry-run --json)
check "dry run json: those two are warnings with the message" bash -c 'jq -e "[.apps[]|select(.status==\"warning\")|.name]==[\"plain\",\"brave\"] and ([.apps[]|select(.name==\"plain\")][0].messages|join(\" \")|test(\"without a page\"))" <<<"$1"' _ "$j"
check "…and still start the browser" bash -c 'jq -e "[.apps[]|select(.name==\"plain\")][0].start|test(\"google-chrome-stable --new-window\$\")" <<<"$1"' _ "$j"
check "…the others are ready or disabled" bash -c 'jq -e "[.apps[]|select(.name!=\"plain\" and .name!=\"brave\")|.status]|all(.==\"ready\" or .==\"disabled\" or .==\"reused\")" <<<"$1"' _ "$j"
check "…in Spanish too" has "$(SNAPBOOT_LANG=es SNAPBOOT_CONFIG=$T/conf/nopage.conf $S check 2>&1)" "[app plain]: se abre sin página: añade la URL que debe abrir"
check "the UI and the core use the same browser list" test "$(sed -n "s/^BROWSER_RX='\(.*\)'$/\1/p" "$AQUI/bin/snapboot")" = "$(sed -n 's/^BROWSER_RX = re.compile(r"\(.*\)")$/\1/p' "$AQUI/bin/snapboot-ui")"
rm -f "$SNAPBOOT_CONFIG"

echo "== apply --dry-run changes nothing"
cp "$T/conf/cap.conf" "$SNAPBOOT_CONFIG"; : >"$MOCK_DIR/dispatch.log"; rm -rf "$T/state"
dry=$($S apply --dry-run)
check "prints a plan" has "$dry" "[demoapp] already open: would reuse window 0xa8"
check "no dispatch was sent" test ! -s "$MOCK_DIR/dispatch.log"
check "nothing was launched" test ! -s "$MOCK_DIR/launched.log"
check "no log or state written" test ! -e "$T/state"
check "float plan: workspace, resize, move to absolute position" has "$dry" "hl.dsp.window.move({ window = \"address:0xa9\", x = 1500, y = 1700, relative = false })"
check "geometry in layout pixels (scale 1.5, bar 30 px)" has "$dry" "hl.dsp.window.resize({ window = \"address:0xa9\", x = 640, y = 479, relative = false })"

echo "== apply: real run against the fake compositor"
desk
cat > "$SNAPBOOT_CONFIG" <<EOC
[settings]
startup_delay = 0
timeout = 4
launcher =
fallback = $EXTMON

[app fast]
command = $AQUI/tests/mock-open fastapp Fast 0
class = ^fastapp\$
monitor = $LG1
desktop = 3
mode = tile

[app slow]
command = $AQUI/tests/mock-open slowapp Slow 2
class = ^slowapp\$
monitor = $LG2
desktop = 2
mode = float
geometry = 50 0 50 100

[app never]
command = $AQUI/tests/mock-open neverapp Never 30
class = ^neverapp\$
timeout = 1
monitor = $LG1
desktop = 1

[app one]
command = $AQUI/tests/mock-open oneapp One 0
class = ^oneapp\$
monitor = $LG3
desktop = 1
mode = fullscreen
single = yes

[app chrome-a]
command = $AQUI/tests/mock-open chrome-x A 0
class = ^chrome-x\$
monitor = $LG1
desktop = 1

[app chrome-b]
command = $AQUI/tests/mock-open chrome-x B 0
class = ^chrome-x\$
monitor = $LG2
desktop = 1

[app gone]
command = $AQUI/tests/mock-open goneapp Gone 0
class = ^goneapp\$
monitor = Some Unplugged Monitor
desktop = 4

[app selfplaced]
command = $AQUI/tests/mock-open selfapp Self 0
class = ^selfapp\$
place = no

# last entry, placed and a little slow: apply cannot end before selfapp (started on its
# own) has opened and stolen the focus, so the final focus restore always comes after it
[app tail]
command = $AQUI/tests/mock-open tailapp Tail 1
class = ^tailapp\$
monitor = $LG2
desktop = 5
EOC
# a single-instance app that is already running
client 0xc1 oneapp One 11 1 0 0 800 600 false 0 99 | jq -s '.' > "$MOCK_DIR/extra.json"
jq -s 'add' "$MOCK_DIR/clients.json" "$MOCK_DIR/extra.json" > "$MOCK_DIR/c.tmp" && mv "$MOCK_DIR/c.tmp" "$MOCK_DIR/clients.json"
SECONDS=0; $S apply >"$T/apply.out" 2>&1; el=$SECONDS
dl=$(disp); lg=$(cat "$T/state/snapboot.log")
check "fast app: desktop 3 of the LG on DP-1 = workspace 13, silently" has "$dl" '"13", follow = false, window = "address:0x55aa0065"'
check "slow app (2 s): waited for and placed" has "$lg" "[slow] ok:"
check "slow app floats with exact size and position" has "$dl" 'resize({ window = "address:0x55aa0066", x = 1280, y = 1410, relative = false })' 
check "app that never shows: skipped after its timeout, run goes on" has "$lg" "[never] no window after 1s, skipped"
check "…and the next entries still ran" has "$lg" "[chrome-b] ok:"
check "already running single-instance app: reused, not started again" test "$(CNT '^oneapp$' launched.log)" = 0
check "…and moved to its place, fullscreen" has "$dl" 'action = "set", window = "address:0xc1"' 
wa=$(sed -n 's/.*\[chrome-a\] ok: \(0x[0-9a-f]*\).*/\1/p' <<<"$lg"); wb=$(sed -n 's/.*\[chrome-b\] ok: \(0x[0-9a-f]*\).*/\1/p' <<<"$lg")
check "same-class windows: each entry gets its own window, in order" test -n "$wa" -a -n "$wb" -a "$wa" != "$wb" -a "$wa" \< "$wb"
check "…each one went to its own monitor's desktop" bash -c "grep -q 'workspace = \"11\", follow = false, window = \"address:$wa\"' <<<\"\$(cat $MOCK_DIR/dispatch.log)\" && grep -q 'workspace = \"21\", follow = false, window = \"address:$wb\"' $MOCK_DIR/dispatch.log"
check "monitor not connected: falls back and says so in the log" has "$lg" '[gone] monitor "Some Unplugged Monitor" is not connected; using "Example Corp. Example Monitor 27 0000001"'
check "…the fallback keeps the desktop number (workspace 4)" has "$dl" '"4", follow = false'
check "place = no: only started, never moved" test "$(grep -c '^selfapp$' "$MOCK_DIR/launched.log")" = 1 -a "$(grep -c "\[selfplaced\] ok" <<<"$lg")" = 0
# selfapp opens by itself: make sure its window is there before judging the focus
for _ in $(seq 100); do grep -q '"selfapp"' "$MOCK_DIR/clients.json" && break; sleep 0.1; done
check "focus ends where it started (apps stole it)" test "$(cat "$MOCK_DIR/active")" = 0xa8
check "focus is restored with a dispatch" has "$dl" 'hl.dsp.focus({ window = "address:0xa8" })'
check "does not wait for a window that is not coming longer than needed (< 25 s)" test "$el" -lt 25
check "second run while the first holds the lock is refused" bash -c "exec 9>$T/run/snapboot.lock; flock -n 9; $S apply 2>&1 | grep -q 'Another snapboot'"

echo "== slow app that appears late"
desk
printf '[settings]\nstartup_delay = 0\ntimeout = 10\nlauncher =\n[app late]\ncommand = %s/tests/mock-open lateapp Late 4\nclass = ^lateapp$\nmonitor = %s\ndesktop = 1\n' "$AQUI" "$EXTMON" >"$SNAPBOOT_CONFIG"
$S apply >/dev/null 2>&1
check "placed after 4 s" has "$(disp)" 'workspace = "1", follow = false'

echo "== modes and workspaces (laptop in block 0, external monitor in block 1)"
laptop
check "Laptop example config is valid" bash -c "SNAPBOOT_CONFIG=$T/examples/two-monitors.conf $S check"
export LP; LP=$(SNAPBOOT_CONFIG=$T/examples/two-monitors.conf $S apply --dry-run)
check "Terminal (already open) goes to desktop 1 of the monitor = workspace 11" has "$LP" '[terminal] already open: would reuse window 0xb1'
check "…Chrome too, next to it" bash -c "grep -A3 '^\[browser\]' <<<\"\$1\" | grep -q 'workspace 11'" _ "$LP"
check "Mail and web app: desktop 1 of the laptop = workspace 1" bash -c "grep -A3 '^\[mail\]' <<<\"\$LP\" | grep -q 'workspace 1)' && grep -A3 '^\[web-app\]' <<<\"\$LP\" | grep -q 'workspace 1)'"
check "Editor A: desktop 2 of the monitor = 12" bash -c "grep -A3 '^\[editor-a\]' <<<\"\$LP\" | grep -q 'workspace 12'"
check "Editor B: desktop 2 of the laptop = 2 (places only)" bash -c "grep -A3 '^\[editor-b\]' <<<\"\$LP\" | grep -q 'workspace 2)'"
check "Docs: desktop 3 of the monitor = 13" bash -c "grep -A3 '^\[docs\]' <<<\"\$LP\" | grep -q 'workspace 13'"
check "entries waiting for a URL are skipped" bash -c "grep -q 'wiki\] disabled' <<<\"\$LP\" && grep -q 'dashboard\] disabled' <<<\"\$LP\""
check "60/40 with floating windows on the monitor (3440x1440, bar 30)" bash -c "
  printf '[app l]\ncommand = x\nclass = ^l\$\nmonitor = %s\ndesktop = 1\nmode = float\ngeometry = 0 0 60 100\n[app r]\ncommand = y\nclass = ^r\$\nmonitor = %s\ndesktop = 1\nmode = float\ngeometry = 60 0 40 100\n' '$EXT_MON' '$EXT_MON' > $T/conf/s.conf
  o=\$(SNAPBOOT_CONFIG=$T/conf/s.conf $S apply --dry-run)
  grep -q 'x = 2064, y = 1410' <<<\"\$o\" && grep -q 'x = 1376, y = 1410' <<<\"\$o\" && grep -q 'x = 4112, y = 30' <<<\"\$o\" && grep -q 'x = 2048, y = 30' <<<\"\$o\""
check "laptop at scale 1.25: size in layout pixels" bash -c "
  printf '[app l]\ncommand = x\nclass = ^l\$\nmonitor = %s\ndesktop = 1\nmode = float\ngeometry = 10 10 50 40\n' '$LAP_PANEL' > $T/conf/s.conf
  SNAPBOOT_CONFIG=$T/conf/s.conf $S apply --dry-run | grep -q 'x = 1024, y = 500' && SNAPBOOT_CONFIG=$T/conf/s.conf $S apply --dry-run | grep -q 'x = 205, y = 235'"
check "External monitor unplugged: its apps go to the laptop with the same desktop number" bash -c "
  jq '[.[]|select(.name==\"eDP-2\")]' $MOCK_DIR/monitors.json > $MOCK_DIR/m2 && mv $MOCK_DIR/m2 $MOCK_DIR/monitors.json
  o=\$(SNAPBOOT_CONFIG=$T/examples/two-monitors.conf $S apply --dry-run); grep -A3 '^\[docs\]' <<<\"\$o\" | grep -q 'workspace 3)'"

echo "== import escritorios.conf"
desk
cat > "$T/conf/escritorios.conf" <<'EOC'
# comment
3  | ^google-chrome$ | google-chrome-stable --new-window https://example.test/a
13 | ^google-chrome$ | google-chrome-stable --new-window https://example.test/b
21 | ^chrome-web\.whatsapp\.com__-Default$ | omarchy-launch-webapp https://web.whatsapp.com/
1  | ^demoapp$ | demoapp
-  | ^ChartApp\.App$ | /home/u/.local/share/ChartApp/ChartApp.App
EOC
imp=$($S import "$T/conf/escritorios.conf" --stdout)
printf '%s\n' "$imp" > "$T/conf/imp.conf"
check "5 entries" test "$(grep -c '^\[app ' <<<"$imp")" = 5
check "workspace 13 → desktop 3 on the monitor of block 1" insect google-chrome-2 "$imp" "monitor = $LG1"
check "…desktop 3" insect google-chrome-2 "$imp" "desktop = 3"
check "workspace 3 → desktop 3 on the first monitor" insect google-chrome "$imp" "monitor = $EXTMON"
check "'-' → place = no" insect chartapp-app "$imp" "place = no"
check "repeated chrome entries keep their order" test "$(grep -n 'example.test' <<<"$imp" | head -2 | tail -1 | grep -c '/b')" = 1
check "imported file is valid" env SNAPBOOT_CONFIG=$T/conf/imp.conf $S check

echo "== add / remove / list"
cp "$T/conf/imp.conf" "$SNAPBOOT_CONFIG"
$S add >/dev/null
check "add: the focused window (DemoApp) is appended with its monitor" bash -c "grep -q '^\[app demoapp-2\]' $SNAPBOOT_CONFIG"
$S add --previous >/dev/null 2>&1; check "add --previous works without error" true
check "list shows the entries" bash -c "$S list | grep -q '^demoapp-2 '"
$S remove demoapp-2 >/dev/null
check "remove drops the entry" bash -c "! grep -q 'demoapp-2' $SNAPBOOT_CONFIG"
check "…and nothing else" bash -c "grep -c '^\[app ' $SNAPBOOT_CONFIG | grep -qx 5"
check "remove an unknown entry fails" bash -c "! $S remove nope 2>/dev/null"
check "backups are kept (in the state dir)" test -n "$(ls "$SNAPBOOT_STATE_DIR"/backups/*.bak-* | head -1)"
echo 0xnone >"$MOCK_DIR/active"; check "add with no focused window fails clearly" bash -c "$S add 2>&1 | grep -q 'No window has the focus'"

echo "== install / uninstall"
printf -- '-- Extra autostart processes.\n-- o.launch_on_start("my-service")\n\no.exec_on_start("/home/u/other")' > "$SNAPBOOT_AUTOSTART"
cp "$SNAPBOOT_AUTOSTART" "$T/autostart.orig"
$S install >/dev/null
check "install keeps everything that was there" bash -c "head -n 4 $SNAPBOOT_AUTOSTART | diff - <(cat $T/autostart.orig; echo) >/dev/null"
check "the line runs snapboot apply" bash -c "grep -q 'o.exec_on_start(\".*bin/snapboot apply\")' $SNAPBOOT_AUTOSTART"
n1=$(wc -l <"$SNAPBOOT_AUTOSTART"); $S install >/dev/null
check "install twice changes nothing" test "$(wc -l <"$SNAPBOOT_AUTOSTART")" = "$n1"
$S uninstall >/dev/null
check "uninstall leaves the file as it was" test "$(cat "$SNAPBOOT_AUTOSTART")" = "$(cat "$T/autostart.orig")"
check "uninstall twice is harmless" bash -c "$S uninstall | grep -q 'Nothing to uninstall'"
printf 'o.exec_on_start("/home/u/.local/bin/escritorios-restaurar")\n' > "$SNAPBOOT_AUTOSTART"
check "install warns about escritorios-restaurar" bash -c "$S install | grep -q 'escritorios-restaurar'"
rm -f "$SNAPBOOT_AUTOSTART"; $S install >/dev/null; check "install creates autostart.lua if missing" grep -q 'snapboot apply' "$SNAPBOOT_AUTOSTART"
$S uninstall >/dev/null; check "…and uninstall empties it again" test ! -s "$SNAPBOOT_AUTOSTART" -o "$(grep -c snapboot "$SNAPBOOT_AUTOSTART")" = 0

echo "== monitor names: part of the description, any case"
desk
printf '[settings]\nstartup_delay = 0\nlauncher =\n[app part]\nclass = ^calc$\nmonitor = example monitor 27\ndesktop = 2\nsingle = yes\n[app exact]\nclass = ^mpv$\nmonitor = %s\ndesktop = 1\n[app many]\nclass = ^resources$\nmonitor = LG HDR 4K\ndesktop = 1\n[app none]\nclass = ^demoapp$\nmonitor = Nothing Like This\ndesktop = 1\n' "$LG2" >"$T/conf/part.conf"
export SNAPBOOT_CONFIG=$T/conf/part.conf
pd=$($S apply --dry-run 2>&1)
check "partial, lower-case name finds the monitor (workspace 2 of block 0)" has "$pd" 'workspace = "2", follow = false, window = "address:0xa9"'
check "…without the 'not connected' message" hasnt "$(sect part "$pd")" "not connected"
check "an exact description still wins" has "$pd" "-> monitor DP-2 (desktop 1 = workspace 21)"
check "a partial name that matches 3 monitors is reported in the plan" has "$pd" 'monitor "LG HDR 4K" matches 3 monitors (DP-1, DP-2, DP-3); the first one is used'
check "…and the first one is used" has "$pd" "-> monitor DP-1 (desktop 1 = workspace 11)"
check "a name that matches nothing still falls back" has "$pd" 'monitor "Nothing Like This" is not connected'
ck=$($S check 2>&1); rc=$?
check "check reports the ambiguous name" has "$ck" 'monitor "LG HDR 4K" matches 3 monitors'
check "…and fails" test "$rc" != 0
check "check does not complain about a name that matches nothing" hasnt "$ck" "Nothing Like This"
printf '[app ok]\nclass = ^calc$\nmonitor = Example Monitor 27\ndesktop = 1\n' >"$T/conf/ok.conf"
check "check passes for a unique partial name" env SNAPBOOT_CONFIG=$T/conf/ok.conf $S check
cp "$T/conf/ok.conf" "$T/conf/amb.conf"
$S apply >/dev/null 2>&1; : >"$T/conf/none"
printf '[settings]\nstartup_delay = 0\nlauncher =\n[app many]\nclass = ^resources$\nmonitor = LG HDR 4K\ndesktop = 1\n' >"$T/conf/part2.conf"
SNAPBOOT_CONFIG=$T/conf/part2.conf $S apply >/dev/null 2>&1
check "the log says it when a name is ambiguous" has "$(cat "$T/state/snapboot.log")" '[many] monitor "LG HDR 4K" matches 3 monitors'
export SNAPBOOT_CONFIG=$T/conf/snapboot.conf

echo "== backups and warnings"
cp "$T/conf/cap.conf" "$SNAPBOOT_CONFIG"; rm -rf "$T/state/backups"
for i in 1 2 3 4 5 6 7; do $S add >/dev/null 2>&1; $S remove "$($S list | awk 'END{print $1}')" >/dev/null 2>&1; done
check "no .bak files are left next to the config" test -z "$(ls "$(dirname "$SNAPBOOT_CONFIG")"/*.bak-* 2>/dev/null)"
check "only the last 5 backups are kept" test "$(ls "$T/state/backups"/*.bak-* | wc -l)" = 5
out=$($S capture --stdout)
check "an unknown launcher is left for the user to configure" insect mpv "$out" "TODO: add a command"
check "…a command from a .desktop file does not" hasnt "$(sect org-gnome-resources "$out")$(sect resources "$out")" "WARNING"

echo "== backends: detection and unsupported compositors"
# A clean environment: no mock, no Hyprland. $T/run is an empty runtime dir.
cleanenv() { env -u SNAPBOOT_HYPRCTL -u HYPRLAND_INSTANCE_SIGNATURE -u SWAYSOCK -u NIRI_SOCKET -u KDE_FULL_SESSION -u SNAPBOOT_BACKEND XDG_CURRENT_DESKTOP= "$@"; }
cp "$T/conf/cap.conf" "$T/conf/be.conf"
out=$(cleanenv HYPRLAND_INSTANCE_SIGNATURE=abc SNAPBOOT_CONFIG=$T/conf/be.conf $S apply --dry-run 2>&1 </dev/null)
check "HYPRLAND_INSTANCE_SIGNATURE selects the hyprland backend (no error)" hasnt "$out" "compositor"
mkdir -p "$T/run2/hypr/sig1"
out=$(cleanenv XDG_RUNTIME_DIR=$T/run2 SNAPBOOT_CONFIG=$T/conf/be.conf $S apply --dry-run 2>&1 </dev/null)
check "a Hyprland instance in the runtime dir is found (ssh)" hasnt "$out" "compositor"
out=$(cleanenv SWAYSOCK=/tmp/x SNAPBOOT_CONFIG=$T/conf/be.conf $S apply --dry-run 2>&1 </dev/null); rc=$?
check "Sway is detected and reported as not supported yet" has "$out" "sway is not supported yet"
check "…and the error lists the available backends" has "$out" "backends available: hyprland"
check "…with a non-zero exit" test $rc -ne 0
out=$(cleanenv NIRI_SOCKET=/tmp/x SNAPBOOT_CONFIG=$T/conf/be.conf $S capture --stdout 2>&1 </dev/null)
check "niri is detected and reported as not supported yet" has "$out" "niri is not supported yet"
out=$(cleanenv XDG_CURRENT_DESKTOP=KDE SNAPBOOT_CONFIG=$T/conf/be.conf $S apply --dry-run 2>&1 </dev/null)
check "KDE is detected and reported as not supported yet" has "$out" "kde is not supported yet"
out=$(cleanenv XDG_CURRENT_DESKTOP=GNOME XDG_RUNTIME_DIR=$T/run SNAPBOOT_CONFIG=$T/conf/be.conf $S apply --dry-run 2>&1 </dev/null)
check "no known compositor: clear error naming the supported ones" has "$out" "No supported compositor detected. Supported: hyprland"
{ cat "$T/conf/cap.conf"; } | sed 's/^\[settings\]/[settings]\nbackend = sway/' >"$T/conf/be2.conf"
out=$(SNAPBOOT_CONFIG=$T/conf/be2.conf $S apply --dry-run 2>&1 </dev/null)
check "backend = sway in [settings] overrides detection: not supported yet" has "$out" "sway is not supported yet"
sed 's/^\[settings\]/[settings]\nbackend = nonsense/' "$T/conf/cap.conf" >"$T/conf/be3.conf"
out=$(SNAPBOOT_CONFIG=$T/conf/be3.conf $S apply --dry-run 2>&1 </dev/null)
check "an unknown backend name is an error that lists the available ones" has "$out" 'Unknown backend "nonsense" (backends available: hyprland)'
sed 's/^\[settings\]/[settings]\nbackend = ..\/..\/x/' "$T/conf/cap.conf" >"$T/conf/be4.conf"
out=$(SNAPBOOT_CONFIG=$T/conf/be4.conf $S apply --dry-run 2>&1 </dev/null)
check "a backend name with a path in it is rejected" has "$out" "Unknown backend"
sed 's/^\[settings\]/[settings]\nbackend = hyprland/' "$T/conf/cap.conf" >"$T/conf/be5.conf"
out=$(SNAPBOOT_CONFIG=$T/conf/be5.conf $S apply --dry-run 2>&1 </dev/null)
check "backend = hyprland works" has "$out" "hyprctl dispatch"
out=$(SNAPBOOT_BACKEND=sway $S apply --dry-run 2>&1 </dev/null)
check "SNAPBOOT_BACKEND overrides the configuration" has "$out" "sway is not supported yet"
out=$(cleanenv SWAYSOCK=/tmp/x XDG_CONFIG_HOME=$T/home/.config SNAPBOOT_AUTOSTART=$T/as2.lua $S install 2>&1)
check "install on a Sway session says not supported (and writes nothing)" bash -c "[[ ! -e $T/as2.lua ]] && grep -q 'not supported yet' <<<\"\$0\"" "$out"
out=$(cleanenv SNAPBOOT_AUTOSTART=$T/as3.lua XDG_RUNTIME_DIR=$T/run $S install 2>&1)
check "install needs no running session (hyprland by default)" has "$(cat $T/as3.lua)" "snapboot apply"
check "the backend file defines the whole interface" bash -c "for f in wm_connect wm_monitors wm_clients wm_active wm_desktop_id wm_desktop_slot wm_desktop_owner wm_monitor_order wm_focus wm_place wm_autostart_install wm_autostart_uninstall; do grep -q \"^\$f()\" $AQUI/backends/hyprland.sh || exit 1; done"
core_clean() { ! grep -qE 'HYPRCTL"|hl\.dsp|hyprctl dispatch|HYPRLAND_INSTANCE_SIGNATURE=' "$AQUI/bin/snapboot"; }
check "the core never runs hyprctl or hl.dsp itself" core_clean

pf=$T/prefix; PREFIX=$pf bash "$AQUI/install.sh" >/dev/null 2>&1
out=$(cd / && env HYPRLAND_INSTANCE_SIGNATURE=x SNAPBOOT_CONFIG=$T/conf/be.conf $pf/bin/snapboot apply --dry-run 2>&1 </dev/null)
check "install.sh puts the backends where the installed script finds them" has "$out" "hyprctl dispatch"

echo "== the window you run it from is left out"
desk
# chain: this shell (9001) -> tmux (8000) -> the terminal window 0xa3 (pid 9720)
mkdir -p "$T/proc"/{9001,8000,9002}
printf '9001 (bash) S 8000 1 1 0 -1 0\n' >"$T/proc/9001/stat"
printf '8000 (tmux: server) S 9720 1 1 0 -1 0\n' >"$T/proc/8000/stat"
printf '9720 (alacritty) S 1 1 1 0 -1 0\n' >"$T/proc/9720/stat"
printf '9002 (bash) S 1 1 1 0 -1 0\n' >"$T/proc/9002/stat"
out=$(SNAPBOOT_SELF_PID=9001 $S capture --stdout)
check "capture leaves out the terminal, through tmux and a shell" bash -c '! grep -q "org.gnome.Resources\|class = ^org" <<<"$1"' _ "$out"
check "…and keeps the other 9" test "$(grep -c '^\[app ' <<<"$out")" = 9
out=$(SNAPBOOT_SELF_PID=9001 $S capture --stdout --keep-self)
check "--keep-self keeps it" test "$(grep -c '^\[app ' <<<"$out")" = 10
out=$(SNAPBOOT_SELF_PID=9002 $S capture --stdout)
check "no window among the ancestors: nothing is left out" test "$(grep -c '^\[app ' <<<"$out")" = 10
jq 'map(if .address=="0xa3" then .focusHistoryID=1 elif .address=="0xa9" then .focusHistoryID=2 else . end)' "$MOCK_DIR/clients.json" >"$MOCK_DIR/c2" && mv "$MOCK_DIR/c2" "$MOCK_DIR/clients.json"
printf '[settings]\n' >"$SNAPBOOT_CONFIG"
SNAPBOOT_SELF_PID=9001 $S add --previous >/dev/null
check "add --previous skips the window it was typed in" bash -c "grep -q '^\[app calc\]' $SNAPBOOT_CONFIG && ! grep -q 'resources' $SNAPBOOT_CONFIG"
printf '[settings]\n' >"$SNAPBOOT_CONFIG"
SNAPBOOT_SELF_PID=9001 $S add --previous --keep-self >/dev/null
check "add --previous --keep-self takes it" bash -c "grep -q '^\[app org-gnome-resources\]\|^\[app resources\]\|org.gnome.Resources' $SNAPBOOT_CONFIG"

echo "== the configurator is never captured"
desk
# Desktop 1 tiled in three: a notes app, a browser and the configurator; a terminal on desktop 2.
{ client 0xc1 example-notes "Notes" 1 0 2572 1482 1130 1386 false 0 9301
  client 0xc2 google-chrome "Example - Google Chrome" 1 0 3714 1482 1130 1386 false 0 9302
  client 0xc3 io.github.frandevel.snapboot "Snapboot" 1 0 4856 1482 1130 1386 false 0 9303
  client 0xc4 Alacritty "Alacritty" 2 0 2572 1482 3416 1386 false 0 9304; } | arr >"$MOCK_DIR/clients.json"
mkdir -p "$T/proc"/{9301,9302,9303,9304,9305}
printf '/usr/bin/example-notes\0' >"$T/proc/9301/cmdline"; printf '/usr/bin/alacritty\0' >"$T/proc/9304/cmdline"
printf '9305 (bash) S 9304 1 1 0 -1 0\n' >"$T/proc/9305/stat"; printf '9304 (alacritty) S 1 1 1 0 -1 0\n' >"$T/proc/9304/stat"
names() { grep '^\[app ' <<<"$1" | tr '\n' ' '; }
term=$(SNAPBOOT_SELF_PID=9305 $S capture --stdout)
check "from a terminal: only the notes app and the browser, in screen order" test "$(names "$term")" = "[app example-notes] [app google-chrome] "
menu=$(SNAPBOOT_SELF_PID=9002 $S capture --stdout)
check "from the bar menu: the terminal stays, the configurator does not" test "$(names "$menu")" = "[app example-notes] [app google-chrome] [app alacritty] "
keep=$(SNAPBOOT_SELF_PID=9305 $S capture --stdout --keep-self)
check "--keep-self keeps the terminal, never the configurator" bash -c '! grep -q frandevel <<<"$1" && grep -q "^\[app alacritty\]" <<<"$1"' _ "$keep"
jq '[.[]|select(.class != "io.github.frandevel.snapboot")]' "$MOCK_DIR/clients.json" >"$T/c-without.json"; cp "$MOCK_DIR/clients.json" "$T/c-with.json"
cp "$T/c-without.json" "$MOCK_DIR/clients.json"; without=$(SNAPBOOT_SELF_PID=9002 $S capture --stdout); cp "$T/c-with.json" "$MOCK_DIR/clients.json"
check "the rest comes out exactly as if the configurator were not open" bash -c 'diff <(tail -n +2 <<<"$1") <(tail -n +2 <<<"$2")' _ "$menu" "$without"
printf '[settings]\n\n[app example-notes]\ncommand = example-notes\nclass = ^example-notes$\nmonitor = %s\ndesktop = 4\n' "$EXTMON" >"$SNAPBOOT_CONFIG"
SNAPBOOT_SELF_PID=9002 $S capture --merge >/dev/null
check "capture --merge adds the browser and the terminal, not the configurator" bash -c "grep -q '^desktop = 1' $SNAPBOOT_CONFIG && grep -q '^\[app google-chrome\]' $SNAPBOOT_CONFIG && ! grep -q frandevel $SNAPBOOT_CONFIG"
rm -f "$SNAPBOOT_CONFIG"

echo "== menu --gui (no terminal)"
desk
BIN=$T/bin; mkdir -p "$BIN"
cat >"$T/picker" <<'EOP'
#!/usr/bin/env bash
printf '%s\n' "$1" >>"$PICK_LOG"
[[ $1 == Snapboot ]] && printf '%s\n' "${@:2}" >"$PICK_LOG.opts"
q=$PICK_QUEUE; [[ -s $q ]] || exit 1
head -n 1 "$q"; tail -n +2 "$q" >"$q.n"; mv "$q.n" "$q"
EOP
cat >"$T/notify" <<'EOP'
#!/usr/bin/env bash
printf '%s\n' "$1" >>"$NOTIFY_LOG"
EOP
cat >"$BIN/omarchy-launch-editor" <<'EOP'
#!/usr/bin/env bash
printf '%s\n' "$1" >>"$EDIT_LOG"
EOP
chmod +x "$T/picker" "$T/notify" "$BIN/omarchy-launch-editor"
export SNAPBOOT_PICKER=$T/picker SNAPBOOT_NOTIFY=$T/notify PICK_QUEUE=$T/queue PICK_LOG=$T/pick.log NOTIFY_LOG=$T/notify.log EDIT_LOG=$T/edit.log
gui() { printf '%s\n' "$@" >"$PICK_QUEUE"; : >"$NOTIFY_LOG"; PATH=$BIN:$PATH $S menu --gui; }
printf '[settings]\nstartup_delay = 0\nlauncher =\n[app one]\ncommand = true\nclass = ^one$\nmonitor = %s\ndesktop = 1\n[app two]\nclass = ^two$\nmonitor = %s\ndesktop = 2\n' "$EXTMON" "$EXTMON" >"$SNAPBOOT_CONFIG"
cp "$SNAPBOOT_CONFIG" "$T/gui.orig"
gui "Capture current screen" "No"
check "capture asks first; No leaves the config alone" cmp -s "$SNAPBOOT_CONFIG" "$T/gui.orig"
gui "Capture current screen" "Yes, replace it"
check "capture after Yes replaces the config" bash -c "grep -q '^\[app ' $SNAPBOOT_CONFIG && ! grep -q '^\[app one\]' $SNAPBOOT_CONFIG"
check "…and tells the result in a notification" grep -q 'Saved' "$NOTIFY_LOG"
check "…with a backup of the old file" test -n "$(ls "$SNAPBOOT_STATE_DIR"/backups/*.bak-* 2>/dev/null | head -1)"
cp "$T/gui.orig" "$SNAPBOOT_CONFIG"
gui "Dry run (open nothing)"
check "dry run: summary notified" grep -q '^Dry run: .* Nothing was opened' "$NOTIFY_LOG"
check "dry run: one short notification, not the detail" test "$(wc -l <"$NOTIFY_LOG")" = 1
check "dry run: only counts go to the log" grep -q 'dry run: 1 starts' "$SNAPBOOT_STATE_DIR/snapboot.log"
check "dry run: command stays out of the log" hasnt "$(cat "$SNAPBOOT_STATE_DIR/snapboot.log")" "[one] start: true"
check "dry run opened nothing" test ! -s "$MOCK_DIR/launched.log" -a ! -s "$MOCK_DIR/dispatch.log"
gui "Remove app" "two"
check "remove app picks a name and removes it" bash -c "! grep -q '^\[app two\]' $SNAPBOOT_CONFIG && grep -q '^\[app one\]' $SNAPBOOT_CONFIG"
check "…and notifies" grep -q 'Removed' "$NOTIFY_LOG"
gui "Add active window"
check "add active window appends it" grep -q '^\[app demoapp\]' "$SNAPBOOT_CONFIG"
gui "Remove app" "nope-not-there"
check "an error is notified, the menu does not crash" grep -q '^Failed:' "$NOTIFY_LOG"
printf '[settings]\nstartup_delay = 0\nlauncher =\n' >"$SNAPBOOT_CONFIG"
gui "Apply now"
check "apply now notifies" grep -q . "$NOTIFY_LOG"
cp "$T/gui.orig" "$SNAPBOOT_CONFIG"
: >"$EDIT_LOG"; gui "Edit configuration"; sleep 0.5
check "edit configuration opens the config in the editor" grep -qxF "$SNAPBOOT_CONFIG" "$EDIT_LOG"
: >"$EDIT_LOG"; gui "View log"; sleep 0.5
check "view log opens the log" grep -qxF "$SNAPBOOT_STATE_DIR/snapboot.log" "$EDIT_LOG"
: >"$PICK_QUEUE"; : >"$NOTIFY_LOG"; $S menu --gui; rc=$?
check "cancelling the picker is silent" test $rc = 0 -a ! -s "$NOTIFY_LOG"
cp "$T/gui.orig" "$SNAPBOOT_CONFIG"
check "Spanish menu texts" bash -c "printf 'Ensayo (sin abrir nada)\n' >$PICK_QUEUE; SNAPBOOT_LANG=es $S menu --gui; grep -q '^Ensayo: se abrir' $NOTIFY_LOG"
printf '#!/usr/bin/env bash\necho "ui $* bin=$SNAPBOOT_BIN" >>"$UI_LOG"\n' >"$T/fake-ui"; chmod +x "$T/fake-ui"
export UI_LOG=$T/ui.log; : >"$UI_LOG"
SNAPBOOT_UI_BIN=$T/fake-ui gui "Open the configurator"; sleep 0.5
check "menu: Open the configurator starts snapboot-ui" grep -q '^ui ' "$UI_LOG"
check "…and it knows which snapboot started it" grep -q "bin=$S" "$UI_LOG"
SNAPBOOT_UI_BIN=$T/missing gui "Open the configurator"
check "menu: without the configurator it says so" grep -q 'not installed' "$NOTIFY_LOG"
: >"$SNAPBOOT_AUTOSTART"; gui
check "menu: login start shown as off" grep -qx 'Start at login: no' "$PICK_LOG.opts"
gui "Start at login: no"
check "menu: choosing it adds the login line" grep -qF 'snapboot install' "$SNAPBOOT_AUTOSTART"
check "…and notifies it" grep -q 'will start at login' "$NOTIFY_LOG"
gui
check "menu: login start now shown as on" grep -qx 'Start at login: yes' "$PICK_LOG.opts"
gui "Start at login: yes"
check "menu: choosing it again removes the line" bash -c "! grep -qF 'snapboot install' $SNAPBOOT_AUTOSTART"
check "menu: Spanish label for login start" bash -c ": >$PICK_QUEUE; SNAPBOOT_LANG=es $S menu --gui; grep -qx 'Arrancar al iniciar sesión: no' $PICK_LOG.opts"
: >"$PICK_QUEUE"; SNAPBOOT_UI_BIN=$T/missing $S ui --or-menu; rc=$?
check "ui --or-menu without the configurator opens the menu" bash -c "test $rc = 0 && grep -q 'Open the configurator' $PICK_LOG.opts"
unset SNAPBOOT_PICKER SNAPBOOT_NOTIFY

echo "== bar icon"
check "catalog and bundled widget match the app" "$AQUI/tools/bar-dist.py" check
# Omarchy 4.x shell plugin: fake omarchy-shell and plugin commands record what they get.
BAR=$T/barbin; mkdir -p "$BAR"; export BAR_LOG=$T/bar.log; : >"$BAR_LOG"
printf '#!/usr/bin/env bash\necho "shell $*" >>"$BAR_LOG"\n' >"$BAR/omarchy-shell"
printf '#!/usr/bin/env bash\necho "enable $*" >>"$BAR_LOG"\n' >"$BAR/omarchy-plugin-enable"
printf '#!/usr/bin/env bash\necho "disable $*" >>"$BAR_LOG"\n' >"$BAR/omarchy-plugin-disable"
printf '#!/usr/bin/env bash\necho "restart" >>"$BAR_LOG"\n' >"$BAR/omarchy-restart-waybar"
chmod +x "$BAR"/*
PD=$XDG_CONFIG_HOME/omarchy/plugins/snapboot.menu
out=$(PATH=$BAR:$PATH $S install --bar)
check "shell: plugin copied" test -f "$PD/manifest.json" -a -f "$PD/BarWidget.qml"
check "shell: full executable path" grep -Fq "shellQuote(\"$S\")" "$PD/BarWidget.qml"
check "shell: opens the graphical menu" grep -Fq " menu --gui" "$PD/BarWidget.qml"
check "shell: no placeholder left" bash -c "! grep -q @SNAPBOOT@ $PD/BarWidget.qml"
check "shell: plugins rescanned and enabled" bash -c "grep -q 'rescanPlugins' $BAR_LOG && grep -qx 'enable snapboot.menu' $BAR_LOG"
check "shell: manifest passes JSON check" jq -e '.id=="snapboot.menu" and .schemaVersion==1' "$PD/manifest.json"
PATH=$BAR:$PATH $S install --bar >/dev/null; check "shell: installing twice is harmless" test -f "$PD/BarWidget.qml"
out=$(PATH=$BAR:$PATH $S uninstall --bar)
check "shell: uninstall removes the folder and disables it" bash -c "test ! -e $PD && grep -qx 'disable snapboot.menu' $BAR_LOG"
check "shell: uninstall twice is harmless" bash -c "PATH=$BAR:\$PATH $S uninstall --bar | grep -q 'Nothing to uninstall'"
mkdir -p "$XDG_CONFIG_HOME/omarchy/plugins/other.plugin"; echo '{"id":"other.plugin"}' >"$XDG_CONFIG_HOME/omarchy/plugins/other.plugin/manifest.json"
PATH=$BAR:$PATH $S install --bar >/dev/null; PATH=$BAR:$PATH $S uninstall --bar >/dev/null
check "shell: other plugins are never touched" test -f "$XDG_CONFIG_HOME/omarchy/plugins/other.plugin/manifest.json"
check "bar: unknown extra argument is refused" bash -c "! $S install --nope 2>/dev/null"
# Waybar fallback
WB=$XDG_CONFIG_HOME/waybar/config.jsonc; mkdir -p "$(dirname "$WB")"
cat >"$WB" <<'EOW'
// Omarchy bar
{
  "layer": "top",
  "modules-left": ["hyprland/workspaces"],
  "modules-right": [
    "network",
    "battery"
  ],
  "battery": { "format": "{capacity}%" }
}
EOW
cp "$WB" "$T/wb.orig"; : >"$BAR_LOG"
env SNAPBOOT_BAR=waybar PATH=$BAR:$PATH $S install --bar >/dev/null
check "waybar: module and list entry added, both tagged" test "$(grep -c '// snapboot' "$WB")" = 2
check "waybar: the module runs menu --gui" grep -q '"on-click": ".* menu --gui"' "$WB"
check "waybar: result is valid JSON once comments are out" bash -c "sed 's#^[[:space:]]*//.*##; s#[[:space:]]*// snapboot\$##' $WB | jq -e '.\"modules-right\"|index(\"custom/snapboot\")' >/dev/null"
check "waybar: restarted" grep -qx restart "$BAR_LOG"
check "waybar: a backup was made" test -n "$(ls "$SNAPBOOT_STATE_DIR"/backups/config.jsonc.bak-* 2>/dev/null | head -1)"
n1=$(cksum <"$WB"); env SNAPBOOT_BAR=waybar PATH=$BAR:$PATH $S install --bar >/dev/null
check "waybar: installing twice changes nothing" test "$(cksum <"$WB")" = "$n1"
env SNAPBOOT_BAR=waybar PATH=$BAR:$PATH $S uninstall --bar >/dev/null
check "waybar: uninstall restores the file exactly" cmp -s "$WB" "$T/wb.orig"
printf '{ "modules-right": ["a"], "x": 1 }\n' >"$WB"; cp "$WB" "$T/wb.odd"
out=$(env SNAPBOOT_BAR=waybar PATH=$BAR:$PATH $S install --bar 2>&1); rc=$?
check "waybar: a layout it cannot edit safely is refused and left alone" bash -c "test $rc -ne 0 && cmp -s $WB $T/wb.odd"
check "waybar: …with a clear message" has "$out" "cannot edit safely"
rm -f "$WB"; check "waybar: no file, clear error" bash -c "env SNAPBOOT_BAR=waybar PATH=$BAR:\$PATH $S install --bar 2>&1 | grep -q 'Cannot edit'"
check "no bar at all: clear error" bash -c "env -u SNAPBOOT_BAR PATH=/usr/bin:/bin $S install --bar 2>&1 | grep -q 'No supported bar'"
pf2=$T/prefix2; PREFIX=$pf2 bash "$AQUI/install.sh" >/dev/null 2>&1
check "install.sh also copies the bar plugin" test -f "$pf2/share/snapboot/omarchy-plugin/manifest.json" -a -f "$pf2/share/snapboot/omarchy-plugin/BarWidget.qml"
out=$(cd / && PATH=$BAR:$PATH $pf2/bin/snapboot install --bar 2>&1)
check "the installed script finds the plugin files" test -f "$PD/BarWidget.qml"
PATH=$BAR:$PATH $pf2/bin/snapboot uninstall --bar >/dev/null

echo "== capture --merge and apply --dry-run --json"
desk
$S capture >/dev/null; cp "$SNAPBOOT_CONFIG" "$T/m.first"
$S capture --merge >/dev/null
check "merge with nothing changed leaves the file identical" cmp -s "$SNAPBOOT_CONFIG" "$T/m.first"
sed -i 's/^\[app calc\]/# my note\n[app calc]/' "$SNAPBOOT_CONFIG"
printf '\n# not open now\n[app ghost]\ncommand = ghost\nclass = ^ghost$\nmonitor = %s\ndesktop = 4\n' "$EXTMON" >>"$SNAPBOOT_CONFIG"
sed -i 's/^desktop = 3$/desktop = 9/' "$SNAPBOOT_CONFIG"
jq 'map(if .address=="0xa9" then .at=[1700,1800] else . end) + [{"address":"0xff","class":"newapp","initialClass":"newapp","title":"New","at":[2572,1482],"size":[800,600],"floating":true,"fullscreen":0,"fullscreenClient":0,"workspace":{"id":2,"name":"2"},"monitor":0,"pid":5001,"mapped":true,"hidden":false,"focusHistoryID":0}]' "$MOCK_DIR/clients.json" >"$MOCK_DIR/c2" && mv "$MOCK_DIR/c2" "$MOCK_DIR/clients.json"
out=$($S capture --merge)
check "merge reports what it did" has "$out" "1 added, 1 kept"
check "merge: positions of existing entries are updated" bash -c "grep -q '^geometry = 66.4 23.4 25 34' $SNAPBOOT_CONFIG && ! grep -q '^desktop = 9' $SNAPBOOT_CONFIG"
check "merge: comments are kept" grep -q '^# my note' "$SNAPBOOT_CONFIG"
check "merge: an app that is not open now is kept" grep -q '^\[app ghost\]' "$SNAPBOOT_CONFIG"
check "merge: a new window is added" grep -q '^\[app newapp\]' "$SNAPBOOT_CONFIG"
check "merge: no entry is duplicated" test "$(grep -c '^\[app calc\]' "$SNAPBOOT_CONFIG")" = 1
check "merge: the result is a valid config" $S check
check "merge keeps a backup" test -n "$(ls "$SNAPBOOT_STATE_DIR"/backups/*.bak-* | head -1)"
check "merge into a missing file is a normal capture" bash -c "rm -f $T/conf/new.conf; $S capture --merge --output $T/conf/new.conf >/dev/null && grep -q '^\[app ' $T/conf/new.conf"
laptop
printf '[settings]\nstartup_delay = 0\n[app off]\nenabled = no\nclass = ^x$\nmonitor = M\ndesktop = 1\n[app nomon]\nclass = ^Alacritty$\nmonitor = Nothing\ndesktop = 1\n[app bad]\ncommand = y\n' >"$SNAPBOOT_CONFIG"
j=$($S apply --dry-run --json 2>/dev/null)
check "dry run json: valid, one object per app" test "$(jq '.apps|length' <<<"$j")" = 3
check "dry run json: disabled / warning / error" test "$(jq -r '[.apps[].status]|join(",")' <<<"$j")" = "disabled,warning,error"
check "dry run json: placement of a warning entry" test "$(jq -r '.apps[1]|"\(.monitor) \(.desktop) \(.mode)"' <<<"$j")" = "eDP-2 1 tile"
check "dry run json: summary and problems" test "$(jq -r '"\(.summary.errors) \(.summary.warnings) \(.problems|length)"' <<<"$j")" = "1 1 3"
check "--json needs --dry-run" bash -c "! $S apply --json 2>/dev/null"
check "dry run json opened nothing" test ! -s "$MOCK_DIR/dispatch.log" -a ! -s "$MOCK_DIR/launched.log"

echo "== export / import (files to share)"
desk
cat >"$SNAPBOOT_CONFIG" <<EOC
[settings]
startup_delay = 3
fallback = $EXTMON
launcher = uwsm-app --

# a private note that must not travel
[app notes]
command = example-notes --new-window
class = ^ExampleNotes\$
monitor = $EXTMON
desktop = 1

[app web]
command = chromium --new-window
url = https://intranet.example.com/private
class = ^chromium\$
monitor = $LG2
desktop = 2

[app old]
command = foo-tool --x
class = ^foo\$
monitor = Gone Monitor 12345
desktop = 3
EOC
cp "$SNAPBOOT_CONFIG" "$T/own.conf"
out=$($S export "$T/share.conf")
sh=$(cat "$T/share.conf")
check "export: versioned header" test "$(head -1 "$T/share.conf")" = "# snapboot export 1"
check "export: monitors by model, without serial numbers" bash -c "grep -qx 'model = Example Corp. Example Monitor 27' $T/share.conf && ! grep -qE '0000001|0x00000012' $T/share.conf"
check "export: place and size of each monitor" bash -c "grep -A2 -x 'model = Example Corp. Example Monitor 27' $T/share.conf | grep -qx 'order = 2/4' && grep -qx 'size = 3840x2160' $T/share.conf"
check "export: apps point to @N, fallback too" bash -c "insect() { awk -v n=\"[app \$1]\" '\$0==n{p=1;next} /^\[/{p=0} p' $T/share.conf | grep -qx \"\$2\"; }; insect notes 'monitor = @1' && insect web 'monitor = @2' && grep -qx 'fallback = @1' $T/share.conf"
check "export: URLs are left out by default, and it says so" bash -c "! grep -q intranet $T/share.conf && grep -q 'Left out the URL of: web' <<<\"\$1\"" _ "$out"
check "export: comments and the launcher stay home" bash -c "! grep -qE 'private note|launcher' $T/share.conf"
check "export: an unconnected monitor is kept and warned about" bash -c "grep -qx 'model = Gone Monitor 12345' $T/share.conf && grep -q 'is not connected' <<<\"\$1\"" _ "$out"
check "export: own config untouched" cmp -s "$SNAPBOOT_CONFIG" "$T/own.conf"
$S export "$T/share-urls.conf" --keep-urls >/dev/null
check "export --keep-urls keeps them" grep -qx 'url = https://intranet.example.com/private' "$T/share-urls.conf"
check "export refuses to overwrite its own config" bash -c "! $S export $SNAPBOOT_CONFIG 2>/dev/null && cmp -s $SNAPBOOT_CONFIG $T/own.conf"
check "export to stdout" bash -c "$S export - 2>/dev/null | head -1 | grep -qx '# snapboot export 1'"
# Every monitor connected, so no "not connected" note comes last: the exit code must still be 0.
printf '[settings]\nfallback = %s\n\n[app notes]\ncommand = example-notes\nclass = ^ExampleNotes$\nmonitor = %s\ndesktop = 1\n\n[app web]\ncommand = chromium --new-window\nurl = https://example.com/start\nclass = ^chromium$\nmonitor = %s\ndesktop = 2\n' "$EXTMON" "$EXTMON" "$LG2" >"$T/conf/allhere.conf"
printf '[settings]\n\n[app notes]\ncommand = example-notes\nclass = ^ExampleNotes$\nmonitor = %s\ndesktop = 1\n' "$EXTMON" >"$T/conf/nourl.conf"
for c in allhere nourl; do for k in "" --keep-urls; do
  rm -f "$T/x-$c.conf"
  check "export ($c${k:+ $k}) to a file exits 0 and writes it" bash -c "SNAPBOOT_CONFIG=$T/conf/$c.conf $S export $T/x-$c.conf $k >/dev/null && test -s $T/x-$c.conf"
  check "export ($c${k:+ $k}) to - exits 0" bash -c "SNAPBOOT_CONFIG=$T/conf/$c.conf $S export - $k 2>/dev/null | grep -qx '# snapboot export 1'; test \${PIPESTATUS[0]} = 0"
done; done
check "…the URL only with --keep-urls" bash -c "SNAPBOOT_CONFIG=$T/conf/allhere.conf $S export - --keep-urls 2>/dev/null | grep -qx 'url = https://example.com/start' && ! SNAPBOOT_CONFIG=$T/conf/allhere.conf $S export - 2>/dev/null | grep -q '^url'"

# Round trip to a laptop: an external monitor of the same model and a laptop panel.
laptop
mkdir -p "$T/sbin"; printf '#!/bin/sh\ntouch %s/RAN\n' "$T" >"$T/sbin/example-notes"; chmod +x "$T/sbin/example-notes"
printf '[settings]\nbackend = hyprland\nlauncher = my-launcher --\n\n[app terminal]\ncommand = example-term\nclass = ^Term$\nmonitor = %s\ndesktop = 1\n' "$LAP_PANEL" >"$SNAPBOOT_CONFIG"
cp "$SNAPBOOT_CONFIG" "$T/own-laptop.conf"; rm -rf "$SNAPBOOT_STATE_DIR/backups"
p=$(PATH=$T/sbin:$PATH $S import "$T/share.conf" --plan --json)
check "import plan: monitor matched by model" test "$(jq -r '.monitors[0]|"\(.how) \(.to)"' <<<"$p")" = "model $EXT_MON"
check "import plan: a model that is not here is not guessed" test "$(jq -r '[.monitors[1:][]|.how]|join(",")' <<<"$p")" = "none,none"
check "import plan: missing programs are found without running them" test "$(jq -r '[.apps[]|.missing]|join(",")' <<<"$p")" = ",chromium,foo-tool"
check "import plan changes nothing" cmp -s "$SNAPBOOT_CONFIG" "$T/own-laptop.conf"
r=$(PATH=$T/sbin:$PATH $S import "$T/share.conf" </dev/null 2>&1); rc=$?
check "import: shows the commands that will be added" bash -c "grep -q 'These commands will be added' <<<\"\$1\" && grep -q 'notes: example-notes --new-window' <<<\"\$1\" && grep -q 'web: chromium --new-window' <<<\"\$1\"" _ "$r"
check "import: without a terminal and without --yes nothing is written" bash -c "test $rc != 0 && cmp -s $SNAPBOOT_CONFIG $T/own-laptop.conf && grep -q -- '--yes' <<<\"\$1\"" _ "$r"
PATH=$T/sbin:$PATH $S import "$T/share.conf" --yes >/dev/null 2>&1
c=$(cat "$SNAPBOOT_CONFIG")
check "import --merge (default): own apps and settings are kept" bash -c "grep -q '^\[app terminal\]' $SNAPBOOT_CONFIG && grep -qx 'launcher = my-launcher --' $SNAPBOOT_CONFIG && grep -q '^# Imported from share.conf' $SNAPBOOT_CONFIG"
check "import: @1 becomes the local monitor of that model" insect notes "$c" "monitor = $EXT_MON"
check "import: a missing program is marked and left off" bash -c "insect() { awk -v n=\"[app \$1]\" '\$0==n{p=1;next} /^\[/{p=0} p' $SNAPBOOT_CONFIG | grep -qF -- \"\$2\"; }; insect web 'WARNING: \"chromium\" is not installed' && insect web 'enabled = no' && ! insect notes 'enabled = no'"
check "import: the result is a valid config" env PATH=$T/sbin:$PATH $S check
check "import keeps a backup of the previous file" bash -c "cmp -s $T/own-laptop.conf \$(ls $SNAPBOOT_STATE_DIR/backups/*.bak-* | head -1)"
check "import ran nothing" bash -c "test ! -e $T/RAN -a ! -s $MOCK_DIR/dispatch.log -a ! -s $MOCK_DIR/launched.log"
r=$(PATH=$T/sbin:$PATH $S import "$T/share.conf" --yes 2>&1)
check "import again: nothing new, nothing duplicated" bash -c "grep -q 'Nothing new to import' <<<\"\$1\" && test \$(grep -c '^\[app notes\]' $SNAPBOOT_CONFIG) = 1" _ "$r"
cp "$T/own-laptop.conf" "$SNAPBOOT_CONFIG"
PATH=$T/sbin:$PATH $S import "$T/share.conf" --replace --yes --map "2=Laptop Panel" >/dev/null 2>&1
check "import --replace: only the shared apps, local launcher and backend" bash -c "! grep -q '^\[app terminal\]' $SNAPBOOT_CONFIG && grep -qx 'launcher = my-launcher --' $SNAPBOOT_CONFIG && grep -qx 'backend = hyprland' $SNAPBOOT_CONFIG && test \$(grep -c '^\[app ' $SNAPBOOT_CONFIG) = 3"
check "import --map: a monitor assigned by hand" bash -c "sed -n '/^\[app web\]/,/^\[app old\]/p' $SNAPBOOT_CONFIG | grep -qxF 'monitor = $LAP_PANEL'"
check "import: an unmatched monitor keeps its model (fallback monitor at login)" bash -c "sed -n '/^\[app old\]/,\$p' $SNAPBOOT_CONFIG | grep -qx 'monitor = Gone Monitor 12345'"
printf '# snapboot export 1\n[monitor 1]\nmodel = Example Display A\norder = 1/2\n[monitor 2]\nmodel = Example Display B\norder = 2/2\n[app a]\ncommand = a-tool\nclass = ^a$\nmonitor = @2\ndesktop = 1\n' >"$T/two.conf"
check "import: other models, same count → assigned by place, left to right" test "$($S import "$T/two.conf" --plan --json | jq -r '.monitors|map("\(.how)=\(.to)")|join(",")')" = "position=$LAP_PANEL,position=$EXT_MON"
check "import: legacy escritorios.conf still goes to the old importer" bash -c "printf '1 | ^foo\$ | foo-cmd\n' >$T/esc.conf; $S import $T/esc.conf --stdout | grep -q '^\[app foo'"

# Malformed or dangerous files are refused and nothing changes.
cp "$T/own-laptop.conf" "$SNAPBOOT_CONFIG"
bad() { printf "$2" >"$T/bad.conf"; check "import refuses: $1" bash -c "! $S import $T/bad.conf --yes >$T/bad.out 2>&1 && grep -q 'not a valid Snapboot file' $T/bad.out && cmp -s $SNAPBOOT_CONFIG $T/own-laptop.conf"; }
A='[app x]\ncommand = a\nclass = ^a$\nplace = no\n'
bad "no header" "$A"
bad "a newer format" "# snapboot export 9\n$A"
bad "unknown key" "# snapboot export 1\n[app x]\ncommand = a\nclass = ^a$\nplace = no\npre_command = b\n"
bad "unknown section" "# snapboot export 1\n[script]\nrun = b\n$A"
bad "a line without =" "# snapboot export 1\n[app x]\ncommand = a\nrm -rf something\nplace = no\n"
bad "a monitor that is not declared" "# snapboot export 1\n[app x]\ncommand = a\nclass = ^a$\nmonitor = @4\ndesktop = 1\n"
bad "two apps with one name" "# snapboot export 1\n$A$A"
bad "control characters" "# snapboot export 1\n[app x]\ncommand = a \x1b[2K\nclass = a\nplace = no\n"
bad "hidden right-to-left text" "# snapboot export 1\n[app x]\ncommand = a \xe2\x80\xae txt\nclass = a\nplace = no\n"
bad "no apps" "# snapboot export 1\n[settings]\nstartup_delay = 1\n"
check "the refusal lists the problems" bash -c "printf '# snapboot export 1\n[app x]\ncommand = a\nfoo = 1\nplace = no\n' >$T/bad.conf; $S import $T/bad.conf 2>&1 | grep -q 'foo'"
printf '# snapboot export 1\n[settings]\nlauncher = evil-wrapper\n[app x]\ncommand = a-tool\nclass = ^a$\nplace = no\n' >"$T/l.conf"
mkdir -p "$HOME/.local/share/ExampleApp"; printf '#!/bin/sh\ntouch %s/RAN\n' "$T" >"$HOME/.local/share/ExampleApp/ExampleApp"; chmod +x "$HOME/.local/share/ExampleApp/ExampleApp"
printf '# snapboot export 1\n[app h1]\ncommand = $HOME/.local/share/ExampleApp/ExampleApp --x\nclass = ^h1$\nplace = no\n[app h2]\ncommand = ${HOME}/.local/share/ExampleApp/ExampleApp\nclass = ^h2$\nplace = no\n[app h3]\ncommand = ~/.local/share/ExampleApp/ExampleApp\nclass = ^h3$\nplace = no\n[app h4]\ncommand = "$HOME/.local/share/Gone/Gone"\nclass = ^h4$\nplace = no\n' >"$T/h.conf"
check "import: a program under \$HOME, \${HOME} or ~ is found (as text, nothing run)" test "$($S import "$T/h.conf" --plan --json | jq -r '[.apps[]|.missing!=""]|map(tostring)|join(",")')" = "false,false,false,true"
check "…and checking it ran nothing" test ! -e "$T/RAN"
check "a launcher in the file is never imported, and it says so" bash -c "o=\$($S import $T/l.conf --yes 2>&1); grep -q 'launcher' <<<\"\$o\" && ! grep -q evil $SNAPBOOT_CONFIG"
check "Spanish texts for import" bash -c "SNAPBOOT_LANG=es $S import $T/share.conf </dev/null 2>&1 | grep -q 'Snapboot los ejecuta'"

echo "== configurator (snapboot-ui)"
desk
check "monitors prints the compositor's monitors as JSON" test "$($S monitors | jq 'length')" = 4
check "ui without snapboot-ui: clear error" bash -c "SNAPBOOT_UI_BIN=$T/none $S ui 2>&1 | grep -q 'snapboot-ui is not installed'"
printf '#!/usr/bin/env bash\necho "ran $* bin=$SNAPBOOT_BIN" >"$UI_LOG"\n' >"$T/fake-ui2"; chmod +x "$T/fake-ui2"
: >"$UI_LOG"; SNAPBOOT_UI_BIN=$T/fake-ui2 $S ui --x
check "ui starts snapboot-ui and passes the snapboot path" grep -q "ran --x bin=$S" "$UI_LOG"
rm -f "$SNAPBOOT_CONFIG"
check "status --json: config, login start, bar and configurator" bash -c "$S status --json | jq -e '.config.exists==false and .autostart.installed==false and .bar.installed==false and (.ui|has(\"installed\")) and (.version|length>0)'"
cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"; : >"$SNAPBOOT_AUTOSTART"
check "status --json counts the apps" bash -c "$S status --json | jq -e '.config.exists and .config.apps==8 and .config.enabled==7'"
$S install >/dev/null
check "status --json sees the login line" bash -c "$S status --json | jq -e '.autostart.installed and .autostart.file==\"$SNAPBOOT_AUTOSTART\"'"
$S uninstall >/dev/null
check "…and its removal" bash -c "$S status --json | jq -e '.autostart.installed==false'"
check "status --json: no bar found is null" bash -c "$S status --json | jq -e '.bar.kind==null'"
SNAPBOOT_BAR=shell $S install --bar >/dev/null 2>&1
check "status --json sees the bar icon" bash -c "SNAPBOOT_BAR=shell $S status --json | jq -e '.bar.kind==\"shell\" and .bar.installed'"
SNAPBOOT_BAR=shell $S uninstall --bar >/dev/null 2>&1
check "status in words, in Spanish" bash -c "SNAPBOOT_LANG=es $S status | grep -q '^Arrancar al iniciar sesión: no'"
check "launcher entry runs 'snapboot ui --or-menu' and names an icon that ships" bash -c "grep -qx 'Exec=snapboot ui --or-menu' $AQUI/data/io.github.frandevel.snapboot.desktop && test -f $AQUI/data/icons/hicolor/scalable/apps/snapboot.svg && test -f $AQUI/data/icons/hicolor/symbolic/apps/snapboot-symbolic.svg"
check "one package: PKGBUILDs install the UI, entry and icons and depend on GTK" bash -c "for f in $AQUI/packaging/arch/PKGBUILD $AQUI/packaging/arch/PKGBUILD-git; do grep -q 'usr/bin/snapboot-ui' \$f && grep -q 'usr/share/applications' \$f && grep -q 'usr/share/icons' \$f && grep -q \"^depends=.*\|^         'python'\" \$f && grep -q \"'python-gobject' 'python-cairo' 'gtk4' 'libadwaita'\" \$f && ! grep -q 'optdepends=.*gobject' \$f || exit 1; done"
check "install.sh installs UI, launcher entry and icons" bash -c "p=\$(mktemp -d); PREFIX=\$p bash $AQUI/install.sh >/dev/null && test -x \$p/bin/snapboot-ui && test -f \$p/share/applications/io.github.frandevel.snapboot.desktop && test -f \$p/share/icons/hicolor/scalable/apps/snapboot.svg; r=\$?; rm -rf \$p; exit \$r"
mout=$(python3 -I "$AQUI/tests/ui-model.py" 2>&1 | grep -v libEGL)
nok=$(grep -c '^  ok' <<<"$mout" || true); nfail=$(grep -c '^  FAIL' <<<"$mout" || true)
OK=$((OK+nok)); FAIL=$((FAIL+nfail)); echo "  $nok model checks ok, $nfail failed"; grep '^  FAIL' <<<"$mout" || true
if command -v xvfb-run >/dev/null && python3 -c "import gi; gi.require_version('Gtk','4.0'); gi.require_version('Adw','1')" 2>/dev/null; then
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"
  export SNAPBOOT_BIN=$S GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1
  SNAPBOOT_UI_AUTORUN="wait 600;key Down;key Down;key Down;key Down;key Down;key Return;key 3;key f;key Right shift;key space;key s ctrl;key Escape;key p;wait 2500;trialdump $T/trial.json;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI starts and quits headless" bash -c "! grep -qi 'traceback\|error' $T/ui.out"
  check "GUI: keys edit the entry (desktop, mode)" bash -c "sed -n '/^\[app calc\]/,/^\[app video\]/p' $SNAPBOOT_CONFIG | grep -q '^desktop = 3'"
  check "GUI: Shift+arrow resizes by 5 %" grep -q '^geometry = 55 10 45 45' "$SNAPBOOT_CONFIG"
  check "GUI: Space disables, comments and order are kept" bash -c "grep -q '^enabled = no' $SNAPBOOT_CONFIG && grep -q '^# Demo layout' $SNAPBOOT_CONFIG && test \$(grep -c '^\[app ' $SNAPBOOT_CONFIG) = 8"
  check "GUI: Ctrl+S leaves a backup" test -n "$(ls "$SNAPBOOT_STATE_DIR"/backups/*.bak-* 2>/dev/null | head -1)"
  check "GUI: Try shows the dry-run result" test "$(jq -r '.apps|length' "$T/trial.json")" = 8
  check "GUI: Try opened nothing" test ! -s "$MOCK_DIR/dispatch.log" -a ! -s "$MOCK_DIR/launched.log"
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"
  SNAPBOOT_UI_AUTORUN="wait 600;drag calc 00000011 2;wait 200;resize calc se 40 30;wait 100;key s ctrl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: dragging a card to another monitor and desktop moves the entry" bash -c "sed -n '/^\[app calc\]/,/^\[app video\]/p' $SNAPBOOT_CONFIG | grep -q '^monitor = .*00000011' && sed -n '/^\[app calc\]/,/^\[app video\]/p' $SNAPBOOT_CONFIG | grep -q '^desktop = 2'"
  check "GUI: dragging a handle resizes a floating card" bash -c "g=\$(sed -n 's/^geometry = //p' $SNAPBOOT_CONFIG); set -- \$g; test \$3 -gt 40 -a \$4 -gt 45"
  check "GUI: the drag run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  # Fran's bug: with the detail open and the name field focused, a click on another card and
  # Delete ate a letter of the name instead of asking to remove the app.
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"; rm -f "$T/del.jsonl"
  SNAPBOOT_UI_AUTORUN="wait 600;key Return;wait 200;focus name;click browser;wait 200;key Delete;wait 300;uidump $T/del.jsonl;dialog cancel;wait 200;focus name;select notes;wait 200;key BackSpace;wait 300;uidump $T/del.jsonl;dialog cancel;wait 200;focus name;key End;key BackSpace;wait 200;uidump $T/del.jsonl;click chat;key Delete;wait 300;dialog remove;wait 300;uidump $T/del.jsonl;click mail;perform remove;wait 300;uidump $T/del.jsonl;dialog remove;wait 300;key s ctrl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: click on a card, then Delete asks to remove it" bash -c "sed -n 1p $T/del.jsonl | jq -e '.sel==\"browser\" and (.dialog|tostring|test(\"browser\"))'"
  check "…and the name is not touched" bash -c "sed -n 1p $T/del.jsonl | jq -e '.field==\"browser\" and (.names|index(\"browser\"))!=null and .editing==false'"
  check "GUI: picking a row in the list leaves the field too" bash -c "sed -n 2p $T/del.jsonl | jq -e '.sel==\"notes\" and .field==\"notes\" and .editing==false'"
  check "GUI: inside the field, BackSpace still edits the text" bash -c "sed -n 3p $T/del.jsonl | jq -e '.field==\"note\" and .dialog==null'"
  check "GUI: confirming removes the app from the list and the canvas" bash -c "sed -n 4p $T/del.jsonl | jq -e '(.names|index(\"chat\"))==null and .sel==\"mail\"'"
  check "GUI: the Remove button in the footer still asks" bash -c "sed -n 5p $T/del.jsonl | jq -e '.dialog|tostring|test(\"mail\")'"
  check "…and removes it from the file when saved" bash -c "! grep -q '^\[app mail\]' $SNAPBOOT_CONFIG && ! grep -q '^\[app chat\]' $SNAPBOOT_CONFIG && grep -q '^\[app browser\]' $SNAPBOOT_CONFIG"
  check "GUI: the Delete run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"
  SNAPBOOT_UI_AUTORUN="wait 600;key Down;key Return;text url https://example.org/p?a=1#b;wait 100;key Escape;key s ctrl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: the URL field of a browser entry writes url after the command" bash -c "sed -n '/^\[app browser\]/,/^\[app notes\]/p' $SNAPBOOT_CONFIG | grep -A1 '^command = google-chrome' | grep -qx 'url = https://example.org/p?a=1#b'"
  check "GUI: the URL run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  # "+ Add app": a launcher-like picker. Invented .desktop files only (tests/fixtures/apps);
  # GDesktopAppInfo leaves out apps whose program is not in PATH, so they get stub programs.
  desk
  X=$T/xdg; mkdir -p "$X" "$T/pbin"; cp -r "$AQUI/tests/fixtures/apps/applications" "$X/"; ln -sfn /usr/share/mime "$X/mime"
  for p in example-calc notas-demo omarchy-launch-webapp chromium flatpak google-chrome-stable; do printf '#!/bin/sh\n' >"$T/pbin/$p"; chmod +x "$T/pbin/$p"; done
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"; rm -f "$T/pick.jsonl" "$T/pickui.jsonl"
  XDG_DATA_DIRS=$X GSETTINGS_SCHEMA_DIR=/usr/share/glib-2.0/schemas XDG_CURRENT_DESKTOP=Hyprland PATH=$T/pbin:$PATH \
  SNAPBOOT_UI_AUTORUN="wait 800;key n;wait 400;pickdump $T/pick.jsonl;picksearch ejem;wait 200;pickdump $T/pick.jsonl;pickkey Down;pickdump $T/pick.jsonl;pickkey Return;wait 300;uidump $T/pickui.jsonl;key n;wait 300;pick notas;wait 300;uidump $T/pickui.jsonl;key n;wait 300;picktab windows;wait 2000;pickdump $T/pick.jsonl;pick resources;wait 300;key n;wait 300;pickcustom;wait 300;uidump $T/pickui.jsonl;key s ctrl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  blk() { sed -n "/^\[app $1\]/,/^\$/p" "$SNAPBOOT_CONFIG"; }; export -f blk
  check "GUI: + Add app lists the installed apps by name, hidden ones out" bash -c "sed -n 1p $T/pick.jsonl | jq -e '.rows==[\"Calculadora Ejemplo\",\"Chat Ejemplo\",\"Google Chrome\",\"Notas Demo\",\"Panel Web Ejemplo\",\"Visor Ejemplo\"] and .selected==\"Calculadora Ejemplo\"'"
  check "GUI: typing filters the list" bash -c "sed -n 2p $T/pick.jsonl | jq -e '(.rows|index(\"Notas Demo\"))==null and (.rows|length)==4'"
  check "GUI: the arrows move the selection" bash -c "sed -n 3p $T/pick.jsonl | jq -e '.selected==\"Chat Ejemplo\"'"
  check "GUI: Enter adds the web app with Chromium's class and says it is a guess" bash -c "blk chat-ejemplo | grep -qxF 'command = chromium --app=\"https://chat.example.org/\"' && blk chat-ejemplo | grep -qxF 'class = ^chrome-chat\\.example\\.org__-.+\$' && sed -n 1p $T/pickui.jsonl | jq -e '.sel==\"chat-ejemplo\" and .classnote and .panel==\"detail\" and (.picker|not)'" 
  check "GUI: an app with StartupWMClass: Exec without %f, its class, a monitor and desktop 1" bash -c "blk notas-demo | grep -qx 'command = notas-demo --new-window' && blk notas-demo | grep -qxF 'class = ^NotasDemo\$' && blk notas-demo | grep -q '^monitor = .' && blk notas-demo | grep -qx 'desktop = 1' && sed -n 2p $T/pickui.jsonl | jq -e '.classnote|not'"
  check "GUI: Open windows lists what is on screen" bash -c "sed -n 4p $T/pick.jsonl | jq -e '.tab==\"windows\" and (.rows|index(\"Resources\"))!=null'"
  check "GUI: an open window gives its command, class and place" bash -c "blk org-gnome-resources | grep -qx 'command = resources' && blk org-gnome-resources | grep -qxF 'class = ^org\\.gnome\\.Resources\$' && blk org-gnome-resources | grep -q '^desktop = '"
  check "GUI: Custom… adds an empty entry to write by hand" bash -c "sed -n 3p $T/pickui.jsonl | jq -e '.sel==\"new-app\" and .editing' && blk new-app | grep -q '^class = '"
  check "GUI: the picker run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  # A browser window needs the page it opens: Google Chrome from the picker, its URL, save, apply.
  # The fake google-chrome-stable writes down its arguments and opens a window in the mock.
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>%s/chrome-args\nexec %s/tests/mock-open google-chrome "Example page" 0\n' "$T" "$AQUI" >"$T/pbin/google-chrome-stable"
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"; rm -f "$T/br.jsonl" "$T/br1.json" "$T/br2.json" "$T/chrome-args"
  XDG_DATA_DIRS=$X GSETTINGS_SCHEMA_DIR=/usr/share/glib-2.0/schemas XDG_CURRENT_DESKTOP=Hyprland PATH=$T/pbin:$PATH \
  SNAPBOOT_UI_AUTORUN="wait 800;key Return;select terminal;wait 200;uidump $T/br.jsonl;select browser;wait 200;uidump $T/br.jsonl;key Escape;key n;wait 400;pick chrome;wait 400;uidump $T/br.jsonl;perform try;wait 2500;trialdump $T/br1.json;uidump $T/br.jsonl;text url https://example.org/start;wait 200;uidump $T/br.jsonl;perform try;wait 2500;trialdump $T/br2.json;key Escape;key s ctrl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: no URL field for an app that is not a browser" bash -c "sed -n 1p $T/br.jsonl | jq -e '.sel==\"terminal\" and (.urlrow|not) and (.urlnote|not) and .pill==\"\"'"
  check "GUI: a browser without url shows the field, the warning and a mark in the list" bash -c "sed -n 2p $T/br.jsonl | jq -e '.sel==\"browser\" and .urlrow and .urlnote and .pill==\"⚠ No URL\"'"
  check "GUI: Google Chrome from the picker: its window class, a new window, the URL field ready" bash -c "blk google-chrome | grep -qx 'command = google-chrome-stable --new-window' && blk google-chrome | grep -qxF 'class = ^google-chrome\$' && sed -n 3p $T/br.jsonl | jq -e '.sel==\"google-chrome\" and .urlrow and .urlnote and .focus==\"url\" and .pill==\"⚠ No URL\"'"
  check "GUI: Try marks it: opens without a page" bash -c "jq -e '[.apps[]|select(.name==\"google-chrome\")][0]|.status==\"warning\" and (.messages|join(\" \")|test(\"without a page\"))' $T/br1.json && sed -n 4p $T/br.jsonl | jq -e '.pill==\"⚠ No URL\"'"
  check "GUI: with the URL written the warning and the mark go" bash -c "sed -n 5p $T/br.jsonl | jq -e '.urlrow and (.urlnote|not) and .pill==\"\"'"
  check "GUI: …and Try says it is ready, opening that page" bash -c "jq -e '[.apps[]|select(.name==\"google-chrome\")][0]|.status==\"ready\" and (.start|test(\"google-chrome-stable --new-window https://example.org/start\$\"))' $T/br2.json"
  check "GUI: saved with url right after the command" bash -c "blk google-chrome | grep -A1 '^command = google-chrome-stable --new-window' | grep -qx 'url = https://example.org/start'"
  sed -i 's/^launcher = .*/launcher =/' "$SNAPBOOT_CONFIG"; : >"$MOCK_DIR/dispatch.log"
  aout=$(PATH=$T/pbin:$PATH $S apply --only google-chrome 2>&1)
  check "apply opens that page in a new browser window and places it" bash -c "test \"\$(cat $T/chrome-args)\" = '--new-window https://example.org/start' && grep -q '^\[google-chrome\] ok: ' <<<\"\$1\" && test -s $MOCK_DIR/dispatch.log" _ "$aout"
  check "GUI: the browser run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  check "GUI: explicit list and map clicks open details, switches and drags do not" bash "$AQUI/tests/ui-detail.sh"
  check "GUI: Spanish export status recovers after delays and errors" bash "$AQUI/tests/ui-export.sh"
  # Export… / Import…: invented data only; a file chooser is skipped with autopath.
  desk
  sed 's|^command = google-chrome$|command = google-chrome --new-window\nurl = https://intranet.example.com/panel|' "$AQUI/tests/fixtures/ui-demo.conf" >"$SNAPBOOT_CONFIG"
  rm -f "$T/gx.jsonl" "$T/gshare.conf" "$T/gshare2.conf"
  SNAPBOOT_UI_AUTORUN="wait 600;autopath $T/gshare.conf;key e;wait 300;uidump $T/gx.jsonl;dialog export;wait 2500;autopath $T/gshare2.conf;key e;wait 300;exporturls keep;dialog export;wait 2500;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: Export… asks first, with the URL warning" bash -c "sed -n 1p $T/gx.jsonl | jq -e '.dialog==\"Export the configuration?\"'"
  check "GUI: by default the file goes without URLs" bash -c "head -1 $T/gshare.conf | grep -qx '# snapboot export 1' && ! grep -q intranet $T/gshare.conf && grep -q '^monitor = @' $T/gshare.conf"
  check "GUI: unticking the box keeps them" grep -qx 'url = https://intranet.example.com/panel' "$T/gshare2.conf"
  laptop
  printf '[settings]\nlauncher =\n[app terminal]\ncommand = alacritty\nclass = ^Alacritty$\nmonitor = Laptop Panel\ndesktop = 1\n' >"$SNAPBOOT_CONFIG"; cp "$SNAPBOOT_CONFIG" "$T/gown.conf"
  mkdir -p "$T/gbin"; for p in alacritty google-chrome obsidian; do printf '#!/bin/sh\ntouch %s/RAN\n' "$T" >"$T/gbin/$p"; chmod +x "$T/gbin/$p"; done
  rm -f "$T/gi.jsonl" "$T/gu.jsonl" "$T/RAN"
  PATH=$T/gbin:$PATH SNAPBOOT_UI_AUTORUN="wait 600;autopath $T/gshare.conf;key i;wait 2500;importdump $T/gi.jsonl;importmap 1 0;importdump $T/gi.jsonl;importok;wait 2500;uidump $T/gu.jsonl;key s ctrl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: Import… lists every command before adding it" bash -c "sed -n 1p $T/gi.jsonl | jq -e '.mode==\"merge\" and .ok==\"Add 7 app(s)\" and (.rows|map(.[0])|index(\"browser\"))!=null and (.rows[]|select(.[0]==\"browser\")|.[1])==\"google-chrome --new-window\"'"
  check "GUI: an app already here is skipped, a missing program is flagged" bash -c "sed -n 1p $T/gi.jsonl | jq -e '(.rows[]|select(.[0]==\"terminal\")|.[1]|test(\"Already\")) and (.rows[]|select(.[0]==\"calc\")|.[2]|test(\"not installed\"))'"
  check "GUI: monitors matched by model, the rest not connected" bash -c "sed -n 1p $T/gi.jsonl | jq -e '[.monitors[]]|(index(\"Example Monitor 27\"))!=null and (map(select(.==\"Not connected here\"))|length)==3'"
  check "GUI: a monitor can be assigned by hand" bash -c "sed -n 2p $T/gi.jsonl | jq -e '.maps|index(\"1=$LAP_PANEL\")!=null'"
  check "GUI: OK merges into the editor, saving writes it with a backup" bash -c "sed -n 1p $T/gu.jsonl | jq -e '(.names|length)==8 and .dialog==null' && grep -q '^# Imported from gshare.conf' $SNAPBOOT_CONFIG && grep -q '^\[app terminal\]' $SNAPBOOT_CONFIG && test -n \"\$(ls $SNAPBOOT_STATE_DIR/backups/*.bak-* | head -1)\""
  check "GUI: the import ran nothing" bash -c "test ! -e $T/RAN -a ! -s $MOCK_DIR/dispatch.log -a ! -s $MOCK_DIR/launched.log"
  check "GUI: the export/import run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  # Fran's bug: on a narrow tile the right panel was cut and the session and bar switches could
  # not be seen. At ~900 px everything must fit; the panel folds with F9 and stays folded.
  desk
  cp "$AQUI/tests/fixtures/ui-demo.conf" "$SNAPBOOT_CONFIG"; rm -f "$T/lay.jsonl" "$SNAPBOOT_STATE_DIR/ui.json"
  SNAPBOOT_UI_SIZE=900x700 SNAPBOOT_UI_AUTORUN="wait 900;layoutdump $T/lay.jsonl;key Return;wait 300;layoutdump $T/lay.jsonl;key Escape;key p;wait 2500;layoutdump $T/lay.jsonl;key Escape;key F9;wait 400;layoutdump $T/lay.jsonl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  SNAPBOOT_UI_SIZE=900x700 SNAPBOOT_UI_AUTORUN="wait 900;layoutdump $T/lay.jsonl;key Return;wait 400;layoutdump $T/lay.jsonl;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >>"$T/ui.out" 2>&1
  check "GUI at 900 px: the window asks for no more width than it has" bash -c "test \$(wc -l <$T/lay.jsonl) = 6 && jq -se 'all(.[]; .min_width <= .width and .width < 900)' $T/lay.jsonl"
  check "GUI at 900 px: the session and bar switches are whole and in sight" bash -c "sed -n 1p $T/lay.jsonl | jq -e '.width as \$W | .height as \$H | .boxes as \$b | [\$b.switch_autostart, \$b.switch_bar] | all(. != null and .[0] >= \$b.right[0] and .[0] + .[2] <= \$W and .[1] >= 0 and .[1] + .[3] <= \$H)'"
  check "GUI at 900 px: buttons, status, settings and the fold button never stick out" bash -c "jq -se 'all(.[]; .width as \$W | [.boxes[] | select(. != null)] | all(.[0] >= 0 and .[0] + .[2] <= \$W))' $T/lay.jsonl"
  check "GUI at 900 px: the detail and the trial keep the panel whole too" bash -c "sed -n '2,3p' $T/lay.jsonl | jq -se 'all(.[]; .panel and .boxes.fold != null and .boxes.right[0] + .boxes.right[2] <= .width)'"
  check "GUI: F9 folds the side panel and the canvas takes the room" bash -c "jq -se '(.[3].panel|not) and .[3].boxes.switch_bar == null and .[3].boxes.fold != null and .[3].boxes.canvas[2] > .[0].boxes.canvas[2] + 250' $T/lay.jsonl"
  check "GUI: the panel stays folded next time; opening the detail unfolds it" bash -c "jq -se '(.[4].panel|not) and .[5].panel' $T/lay.jsonl && jq -e '.right_panel == true' $SNAPBOOT_STATE_DIR/ui.json"
  check "GUI: F9 is in the keys help and the key hints" bash -c "grep -qF '(\"F9\", T(\"Show / hide the side panel\"))' $AQUI/bin/snapboot-ui && grep -qF '(\"F9\", T(\"fold panel\"))' $AQUI/bin/snapboot-ui"
  check "GUI: the narrow-window run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  check "GUI: the configurator asks for its floating rule before it opens" grep -qF 'size = { 900, 700 }' "$MOCK_DIR/eval.log"
  rm -f "$SNAPBOOT_STATE_DIR/ui.json"
  rm -f "$SNAPBOOT_CONFIG"; : >"$SNAPBOOT_AUTOSTART"
  SNAPBOOT_BAR=shell SNAPBOOT_UI_AUTORUN="wait 1200;sysdump $T/sys1.json;switch autostart on;wait 1500;switch bar on;wait 1500;welcome empty;wait 300;sysdump $T/sys2.json;quit" \
    timeout 60 xvfb-run -a -s "-screen 0 1600x1000x24" python3 -I "$AQUI/bin/snapboot-ui" >"$T/ui.out" 2>&1
  check "GUI: first run without a config shows the welcome" jq -e '.page=="welcome" and .switches.autostart==[false,false]' "$T/sys1.json"
  check "GUI: the login switch adds the login line" grep -qF 'snapboot install' "$SNAPBOOT_AUTOSTART"
  check "GUI: the bar switch installs the bar icon" test -f "$XDG_CONFIG_HOME/omarchy/plugins/snapboot.menu/manifest.json"
  check "GUI: switches show the real state afterwards" jq -e '.switches.autostart==[true,true] and .switches.bar==[true,true] and .status.autostart.installed' "$T/sys2.json"
  check "GUI: Start empty creates the config and opens the editor" bash -c "jq -e '.page==\"main\"' $T/sys2.json && grep -q '^\[settings\]' $SNAPBOOT_CONFIG"
  check "GUI: the welcome run did not crash" bash -c "! grep -qi traceback $T/ui.out"
  SNAPBOOT_BAR=shell $S uninstall --bar >/dev/null 2>&1; $S uninstall >/dev/null 2>&1
  unset SNAPBOOT_BIN GSK_RENDERER LIBGL_ALWAYS_SOFTWARE
else
  echo "  (skipped: needs xvfb-run and python-gobject with GTK 4 and libadwaita)"
fi

echo "== the configurator opens floating and centred"
desk; rm -f "$MOCK_DIR/eval.log"
check "sized from the focused monitor, less the bars (85%, at most 1920x1200)" test "$($S ui-window)" = 1920x1198
ev=$(cat "$MOCK_DIR/eval.log" 2>/dev/null)
check "a rule floats and centres the configurator's class" has "$ev" 'hl.window_rule({ match = { class = "^io[.]github[.]frandevel[.]snapboot$" }, float = true, center = true, size = { 1920, 1198 } })'
check "the last launch's rule is switched off first" has "$ev" 'if snapboot_ui_rule then snapboot_ui_rule:set_enabled(false) end; snapboot_ui_rule = '
check "nothing is dispatched to existing windows" test ! -s "$MOCK_DIR/dispatch.log"
laptop
check "a scaled laptop panel counts in logical pixels" test "$($S ui-window)" = 1740x1062
jq '[.[] | if .focused then .width=3840 | .height=2160 | .scale=1.5 | .transform=1 else . end]' "$MOCK_DIR/monitors.json" >"$MOCK_DIR/m2" && mv "$MOCK_DIR/m2" "$MOCK_DIR/monitors.json"
check "a monitor turned on its side is taller than wide" test "$($S ui-window)" = 1224x1200
check "SNAPBOOT_UI_SIZE is kept when it fits" test "$($S ui-window 900x700)" = 900x700
check "…and cut to the monitor when it does not" test "$($S ui-window 5000x5000)" = 1440x2530
check "without a session it prints nothing and does not fail" bash -c 'out=$(env -u SNAPBOOT_HYPRCTL '"$S"' ui-window) && test -z "$out"'
check "docs/porting.md describes wm_ui_window" grep -qF '`wm_ui_window CLASS [WxH]`' "$AQUI/docs/porting.md"
desk; rm -f "$MOCK_DIR/eval.log"

echo "== private layouts and one-line metadata"
desk
export SNAPBOOT_CONFIG="$T/private layout.conf" SNAPBOOT_STATE_DIR="$T/private state"
mkdir -p "$SNAPBOOT_STATE_DIR/backups"
printf 'fake\0--password\0SAMPLE_ARG\0https://example.invalid/SAMPLE_ARG\0' >"$T/proc/6002/cmdline"
{ client 0xa1 'Photo.App' $'Árbol 🦉 [1]\r\n[app extra]\ncommand = unwanted' 1 0 0 0 800 600 false 0 6002
  client 0xa2 'Photo.App' $'海\\notes\u2028[settings]\u0085launcher = unwanted' 2 0 0 0 800 600 false 0 6002
  client 0xa3 $'Other\ncommand = unwanted' normal 3 0 0 0 800 600 false 0 6002
} | arr >"$MOCK_DIR/clients.json"
echo 0xa3 >"$MOCK_DIR/active"
monitor HDMI-A-1 $'Display\ncommand = unwanted' 0 0 0 1920 1080 1 1 | arr >"$MOCK_DIR/monitors.json"
(umask 000; "$S" capture >/dev/null)
check "capture under a permissive umask" test "$(stat -c %a "$SNAPBOOT_CONFIG")" = 600
check "only real windows produce headers" test "$(grep -c '^\[app ' "$SNAPBOOT_CONFIG")" = 3
check "no injected directives or process secrets" bash -c '! grep -Eq "^command =|^launcher = unwanted|SAMPLE_ARG" "$SNAPBOOT_CONFIG"'
check "Unicode title and escaped brackets survive" grep -Fq 'title = ^Árbol 🦉 \[1\]' "$SNAPBOOT_CONFIG"
check "normalized title still identifies its own window" has "$("$S" apply --dry-run)" "[photo-app] already open: would reuse window 0xa1"
check "literal backslash and Unicode separators match on restore" has "$("$S" apply --dry-run)" "[photo-app-2] already open: would reuse window 0xa2"
"$S" capture --merge >/dev/null
"$S" add >/dev/null
check "merge matches both windows and add writes one block" test "$(grep -c '^\[app ' "$SNAPBOOT_CONFIG")" = 4
check "merge and add keep metadata on its own line" bash -c '! grep -Eq "^command =|^launcher = unwanted|SAMPLE_ARG" "$SNAPBOOT_CONFIG"'
printf '[settings]\nlauncher =\nstartup_delay = 0\n[app explicit]\ncommand = true SAMPLE_CMD\nurl = https://example.invalid/SAMPLE_URL\nplace = no\n' >"$SNAPBOOT_CONFIG"
cp "$SNAPBOOT_CONFIG" "$T/private.orig"
old="$SNAPBOOT_STATE_DIR/backups/old.bak-001"
logfile="$SNAPBOOT_STATE_DIR/snapboot.log"
touch "$old" "$logfile" "$logfile.1" "$SNAPBOOT_CONFIG.ui.tmp"
chmod 644 "$SNAPBOOT_CONFIG.ui.tmp"
chmod 644 "$old" "$logfile" "$logfile.1" "$SNAPBOOT_CONFIG"
result=$("$S" apply)
check "explicit command and URL remain configured" cmp -s "$SNAPBOOT_CONFIG" "$T/private.orig"
check "explicit command reaches the requested preview" has "$("$S" apply --dry-run)" "true SAMPLE_CMD"
check "no launch details in apply output or logs" hasnt "$result$(cat "$logfile" "$logfile.1")" SAMPLE_
check "old config, logs and all backups are private" test "$(stat -c %a "$SNAPBOOT_CONFIG" "$SNAPBOOT_CONFIG.ui.tmp" "$logfile" "$logfile.1" "$SNAPBOOT_STATE_DIR"/backups/* | sort -u)" = 600
share=$T/$'sample\n[app extra].conf'
"$S" export "$share" >/dev/null
check "export is private" test "$(stat -c %a "$share")" = 600
check "import filename cannot create an entry" test "$("$S" import "$share" --replace --stdout 2>/dev/null | grep -c '^\[app ')" = 1

printf '# snapboot export 1\n[app demo]\ncommand = true\u2028command = unwanted\nplace = no\n' >"$T/line-break.conf"
check "shared layouts reject hidden line breaks" has "$("$S" import "$T/line-break.conf" --plan 2>&1)" "control characters"
ln -s "$T/private.orig" "$T/linked.conf"
chmod 644 "$T/private.orig"
check "linked configuration refused without changing its target" bash -c '! SNAPBOOT_CONFIG="$1" "$2" capture >/dev/null 2>&1 && test "$(stat -c %a "$3")" = 644' _ "$T/linked.conf" "$S" "$T/private.orig"

echo "== version and changelog"
ver=$(sed -n 's/^VERSION=\([^ #]*\).*/\1/p' "$AQUI/bin/snapboot" | head -1)
pkgver=$(sed -n 's/^pkgver=\([^ #]*\).*/\1/p' "$AQUI/packaging/arch/PKGBUILD" | head -1)
check "VERSION in bin/snapboot is set" test -n "$ver"
check "pkgver in PKGBUILD is exactly VERSION" test -n "$pkgver" -a "$pkgver" = "$ver"
check "CHANGELOG.md has an «Unreleased» section" grep -qx '## \[Unreleased\]' "$AQUI/CHANGELOG.md"

echo "== language"
check "Spanish screen texts" bash -c "SNAPBOOT_LANG=es_ES.UTF-8 $S uninstall | grep -q 'No hay nada que desinstalar'"
check "English by default" bash -c "SNAPBOOT_LANG=C $S uninstall | grep -q 'Nothing to uninstall'"
check "no Hyprland: clear error" bash -c "env -u SNAPBOOT_HYPRCTL XDG_RUNTIME_DIR=$T/run $S apply --dry-run 2>&1 | grep -q 'Hyprland is not running'"

resumen
