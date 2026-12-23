#!/usr/bin/env python3
"""Tests of the configurator's logic (no window needed)."""
import importlib.machinery, importlib.util, os, sys, tempfile
here = os.path.dirname(os.path.abspath(__file__))
loader = importlib.machinery.SourceFileLoader("snapboot_ui", os.path.join(here, "..", "bin", "snapboot-ui"))
spec = importlib.util.spec_from_loader("snapboot_ui", loader)
U = importlib.util.module_from_spec(spec)
loader.exec_module(U)
fails = 0
def check(name, cond):
    global fails
    print(("  ok   " if cond else "  FAIL ") + name)
    fails += 0 if cond else 1

SAMPLE = """# Snapboot configuration.
# second line

[settings]
# wait
startup_delay = 3
timeout = 30

# window title when captured: Terminal
[app terminal]
command = alacritty
# (command: from the .desktop file)
class = ^Alacritty$
monitor = Laptop
desktop = 3
mode = tile

[app chrome]   
command = chrome
class = ^chrome$
monitor = Example Monitor
desktop = 1
mode = float
geometry = 10 10 50 50
# trailing comment of chrome

# last one
[app spotify]
class = ^spotify$
monitor = Laptop
desktop = 5
enabled = no
"""
c = U.Config(SAMPLE)
check("parse then dump is identical", c.dump() == SAMPLE)
check("no trailing newline is kept too", U.Config(SAMPLE.rstrip("\n")).dump() == SAMPLE.rstrip("\n"))
check("empty file", U.Config("").dump() == "")
check("apps in order", c.names() == ["terminal", "chrome", "spotify"])
check("header with spaces after ] is read", c.apps[1].name == "chrome")
check("get a value", c.apps[0].get("desktop") == "3" and c.setting("timeout") == "30")
c.apps[0].set("desktop", "4")
out = c.dump()
check("set changes only that line", out == SAMPLE.replace("desktop = 3", "desktop = 4"))
c = U.Config(SAMPLE)
c.apps[0].set("single", "yes")
check("a new key goes after the last key, before blank lines", "mode = tile\nsingle = yes\n\n[app chrome]" in c.dump())
c.apps[1].delete("geometry")
check("delete removes one line", "geometry" not in c.dump() and "# trailing comment of chrome" in c.dump())
c = U.Config(SAMPLE)
c.move_app(c.apps[0], 1)
d = c.dump()
check("moving keeps the comments of each entry", d.index("[app chrome]") < d.index("# window title when captured: Terminal") < d.index("[app terminal]"))
check("moving keeps (command: ...) comments inside the block", "# (command: from the .desktop file)\nclass" in d)
check("one blank line between entries after a move", "\n\n\n" not in d and d.endswith("\n") and not d.endswith("\n\n"))
check("order after the move", c.names() == ["chrome", "terminal", "spotify"])
c.move_app(c.apps[2], 1)
check("moving the last one down does nothing", c.names() == ["chrome", "terminal", "spotify"])
c.move_app(c.apps[2], -2)
check("move to the top", c.names()[0] == "spotify" and c.dump().startswith("# Snapboot configuration."))
c = U.Config(SAMPLE)
n = c.duplicate_app(c.apps[1])
check("duplicate: new name right after", c.names() == ["terminal", "chrome", "chrome-2", "spotify"] and n.get("class") == "^chrome$")
c.remove_app(n)
check("remove restores the file", c.dump() == SAMPLE)
c.remove_app(c.apps[2])
check("remove the last entry keeps one final newline", c.dump().endswith("geometry = 10 10 50 50\n# trailing comment of chrome\n"))
c = U.Config(SAMPLE)
c.add_app("New App", [("class", "^new$"), ("monitor", "Laptop"), ("desktop", "1"), ("mode", "tile"), ("command", "")])
check("add app at the end, valid block", c.dump().endswith("enabled = no\n\n[app new-app]\nclass = ^new$\nmonitor = Laptop\ndesktop = 1\nmode = tile\n"))
check("rename", c.rename_app(c.apps[0], "term") and "[app term]" in c.dump())
check("rename to an existing name is refused", not c.rename_app(c.apps[0], "chrome"))
c = U.Config("[app a]\nclass = ^a$\n")
c.set_setting("startup_delay", "5")
check("settings section is created on top when missing", c.dump().startswith("[settings]\nstartup_delay = 5\n\n[app a]"))
c.set_setting("startup_delay", "")
check("empty setting is removed", "startup_delay" not in c.dump())
# monitors and layout
mons = [{"name": "DP-1", "description": "Example Corp. Example Monitor 27 0000001", "x": 0, "y": 0, "width": 3440, "height": 1440, "scale": 1, "transform": 0},
        {"name": "eDP-1", "description": "Example Corp. Laptop Panel", "x": 3440, "y": 0, "width": 2560, "height": 1600, "scale": 1.25, "transform": 0}]
check("monitor label drops vendor and serial", U.mon_label(mons[0]["description"]) == "Example Monitor 27")
check("label that would be only a serial keeps the full description", U.mon_label("Example Corp. 0x1A2B") == "Example Corp. 0x1A2B")
check("logical size uses the scale", U.logical_size(mons[1]) == (2048, 1280))
check("aspect", U.aspect_label(3440, 1440) == "21:9" and U.aspect_label(2560, 1600) == "16:10")
check("match by substring, case-insensitive", U.match_monitor(mons, "example monitor 27")["name"] == "DP-1")
check("match by port name", U.match_monitor(mons, "eDP-1")["name"] == "eDP-1")
check("no match", U.match_monitor(mons, "nothing") is None)
r = U.tile_rects(2, (0, 0, 100, 50))
check("two tiles: 50/50", r == [(0, 0, 50, 50), (50, 0, 50, 50)])
r = U.tile_rects(3, (0, 0, 100, 50))
check("three tiles: left half, right half split", r[1] == (50, 0, 50, 25) and r[2] == (50, 25, 50, 25))
check("one tile fills the area", U.tile_rects(1, (1, 2, 3, 4)) == [(1, 2, 3, 4)])
check("geometry parse/format", U.parse_geometry("58.6 16.3 25 34") == [58.6, 16.3, 25, 34] and U.fmt_geometry([58.6, 16.3, 25.0, 34.0]) == "58.6 16.3 25 34" and U.parse_geometry("1 2") is None)
# "+ Add app": installed apps (.desktop files are invented, under tests/fixtures/apps)
check("Exec: field codes out", U.clean_exec("example-calc %U") == "example-calc" and U.clean_exec("notas --new %f --x") == "notas --new --x")
check("Exec: %% stays a percent sign", U.clean_exec("app --fmt=100%% %u") == "app --fmt=100%")
check("Exec: Flatpak @@ markers out", U.clean_exec("/usr/bin/flatpak run --command=v org.example.V @@u %U @@") == "/usr/bin/flatpak run --command=v org.example.V")
check("Exec: an empty quoted field code is dropped", U.clean_exec('app "%F"') == "app")
check("web app: URL from omarchy-launch-webapp and --app=", U.webapp_url("omarchy-launch-webapp https://a.example.com/x/") == "https://a.example.com/x/" and U.webapp_url('chromium --app="https://b.example.org/"') == "https://b.example.org/" and U.webapp_url("firefox https://c.example.com/") is None)
check("web app class: as Chromium names it (root path)", U.webapp_class("https://web.example.com/") == r"^chrome-web\.example\.com__-.+$")
check("web app class: path with / as _", U.webapp_class("https://panel.example.com/inicio/") == r"^chrome-panel\.example\.com__inicio_-.+$")
n, f, note = U.entry_from_app({"id": "notas-demo.desktop", "name": "Notas Demo", "exec": "notas-demo --new-window %f", "wmclass": "NotasDemo"})
check("app with StartupWMClass: command and class, no guess", dict(f) == {"command": "notas-demo --new-window", "class": "^NotasDemo$"} and "use Capture" not in note)
n, f, note = U.entry_from_app({"id": "org.example.Calculadora.desktop", "name": "Calculadora Ejemplo", "exec": "example-calc %U", "wmclass": ""})
check("app without StartupWMClass: class from the .desktop id, flagged as a guess", dict(f)["class"] == r"^org\.example\.Calculadora$" and "use Capture" in note)
n, f, note = U.entry_from_app({"id": "x.desktop", "name": "Panel", "exec": "omarchy-launch-webapp https://panel.example.com/", "wmclass": ""})
check("web app: Omarchy command kept, Chromium class, flagged", dict(f) == {"command": "omarchy-launch-webapp https://panel.example.com/", "class": r"^chrome-panel\.example\.com__-.+$"} and "use Capture" in note)
n, f2, note2 = U.entry_from_app({"id": "google-chrome.desktop", "name": "Google Chrome", "exec": "/usr/bin/google-chrome-stable %U", "wmclass": "Google-chrome"})
check("browser: its window class (Chrome's file says Google-chrome), a new window each time", dict(f2) == {"command": "/usr/bin/google-chrome-stable --new-window", "class": "^google-chrome$"} and "URL" in note2)
n, f2, note2 = U.entry_from_app({"id": "chromium.desktop", "name": "Chromium", "exec": "chromium --new-window %U", "wmclass": "chromium"})
check("browser: --new-window is not added twice", dict(f2)["command"] == "chromium --new-window")
B = U.Config("[app b]\ncommand = brave\nclass = ^Brave-browser$\n[app u]\ncommand = google-chrome-stable --new-window\nurl = https://example.org/\nclass = ^google\\-chrome$\n"
             "[app w]\ncommand = chromium --app=https://app.example.org/\nclass = ^chromium$\n[app o]\ncommand = omarchy-launch-webapp https://x.example.org/\nclass = ^google-chrome$\n[app t]\ncommand = alacritty\nclass = ^Alacritty$\n")
check("browser without url needs one; with url, web apps and other apps do not",
      [(a.name, U.is_browser(a), U.needs_url(a)) for a in B.apps] == [("b", True, True), ("u", True, False), ("w", False, False), ("o", False, False), ("t", False, False)])
c = U.Config("[app a]\ncommand = a\n")
e = c.add_app("Calculadora Ejemplo", f, note)
check("picked app: safe name and the note as a comment", e.name == "calculadora-ejemplo" and e.body[0].startswith("# (web app") and e.get("class").startswith("^chrome-"))
check("filter: every word, any order, any case", U.app_matches({"name": "Calculadora Ejemplo", "id": "org.example.Calculadora.desktop", "exec": "example-calc"}, "ejem CALC") and not U.app_matches({"name": "Notas Demo", "id": "", "exec": ""}, "calc"))
import json, subprocess
with tempfile.TemporaryDirectory() as d:
    os.makedirs(os.path.join(d, "bin"))
    for prog in ("example-calc", "notas-demo", "omarchy-launch-webapp", "chromium", "flatpak", "ayudante-oculto", "google-chrome-stable"):
        with open(os.path.join(d, "bin", prog), "w") as fh:
            fh.write("#!/bin/sh\n")
        os.chmod(os.path.join(d, "bin", prog), 0o755)
    env = dict(os.environ, XDG_DATA_HOME=os.path.join(d, "none"), XDG_DATA_DIRS=os.path.join(here, "fixtures", "apps"), XDG_CURRENT_DESKTOP="Hyprland",
               PATH=os.path.join(d, "bin") + ":/usr/bin:/bin")
    code = ("import importlib.machinery, importlib.util, json, sys\n"
            "l = importlib.machinery.SourceFileLoader('u', sys.argv[1]); s = importlib.util.spec_from_loader('u', l); U = importlib.util.module_from_spec(s); l.exec_module(U)\n"
            "print(json.dumps([{k: v for k, v in a.items() if k != 'icon'} for a in U.installed_apps()]))")
    r = subprocess.run([sys.executable, "-I", "-c", code, os.path.join(here, "..", "bin", "snapboot-ui")], env=env, capture_output=True, text=True)
    try:
        apps = json.loads(r.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        apps = []
names = [a["name"] for a in apps]
check("installed apps: read from the .desktop files, sorted by name", names == ["Calculadora Ejemplo", "Chat Ejemplo", "Google Chrome", "Notas Demo", "Panel Web Ejemplo", "Visor Ejemplo"])
check("installed apps: hidden ones (NoDisplay) are left out", "Ayudante Oculto" not in names)
check("installed apps: one whose program is not installed is left out, as in the launcher", "Sin Programa" not in names)
check("installed apps: StartupWMClass is read", any(a["wmclass"] == "NotasDemo" for a in apps))
# Every path into a generated block has the same one-line boundary.
private = U.Config()
entry = private.add_app("Café", [("class", "Photo\r\n[app extra]"), ("monitor", "A\ncommand = extra")],
                        "picked\u2028[settings]\nlauncher = extra")
entry.set("title", "Árbol 🦉\r\n[app extra]\u0085command = extra")
entry.set("command", r"demo --label 'é\nx'")
private.rename_app(entry, "海\n[app extra]")
private.set_setting("fallback", "A\u2029command = extra")
again = U.Config(private.dump())
check("UI metadata cannot add entries or settings", len(again.apps) == 1 and not again.setting("launcher")
      and not again.setting("command"))
check("UI round trip keeps Unicode and explicit command", again.apps[0].get("title").startswith("Árbol 🦉")
      and again.apps[0].get("command") == r"demo --label 'é\nx'")
check("UI emits no injected directive", "command = extra" not in private.dump().splitlines()
      and "launcher = extra" not in private.dump().splitlines())
# save with backup
with tempfile.TemporaryDirectory() as d:
    os.environ["SNAPBOOT_STATE_DIR"] = os.path.join(d, "state")
    p = os.path.join(d, "conf", "snapboot.conf")
    U.save_text(p, "a\n"); U.save_text(p, "b\n")
    check("save writes the file and keeps the previous one", open(p).read() == "b\n" and len(os.listdir(os.path.join(d, "state", "backups"))) == 1)
    backups = os.path.join(d, "state", "backups")
    old = os.path.join(backups, os.listdir(backups)[0])
    log = os.path.join(d, "state", "snapboot.log")
    open(log, "w").close()
    for path in (old, log, p):
        os.chmod(path, 0o644)
    U.save_text(p, "private\n")
    check("UI repairs permissions and keeps new backups private",
          all(os.stat(path).st_mode & 0o777 == 0o600 for path in
              [log, p] + [os.path.join(backups, n) for n in os.listdir(backups)]))
    for i in range(8):
        U.save_text(p, "v%d\n" % i)
    check("only the last 5 backups are kept", len(os.listdir(os.path.join(d, "state", "backups"))) == 5)
sys.exit(1 if fails else 0)
