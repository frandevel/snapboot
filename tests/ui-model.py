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
monitor = DELL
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
mons = [{"name": "DP-1", "description": "Dell Inc. DELL S3425DW 5L0QR44", "x": 0, "y": 0, "width": 3440, "height": 1440, "scale": 1, "transform": 0},
        {"name": "eDP-1", "description": "Samsung Display Corp. 0x41AB", "x": 3440, "y": 0, "width": 2560, "height": 1600, "scale": 1.25, "transform": 0}]
check("monitor label drops vendor and serial", U.mon_label(mons[0]["description"]) == "DELL S3425DW")
check("label that would be only a serial keeps the full description", U.mon_label("Samsung Display Corp. 0x41AB") == "Samsung Display Corp. 0x41AB")
check("logical size uses the scale", U.logical_size(mons[1]) == (2048, 1280))
check("aspect", U.aspect_label(3440, 1440) == "21:9" and U.aspect_label(2560, 1600) == "16:10")
check("match by substring, case-insensitive", U.match_monitor(mons, "dell s3425dw")["name"] == "DP-1")
check("match by port name", U.match_monitor(mons, "eDP-1")["name"] == "eDP-1")
check("no match", U.match_monitor(mons, "nothing") is None)
r = U.tile_rects(2, (0, 0, 100, 50))
check("two tiles: 50/50", r == [(0, 0, 50, 50), (50, 0, 50, 50)])
r = U.tile_rects(3, (0, 0, 100, 50))
check("three tiles: left half, right half split", r[1] == (50, 0, 50, 25) and r[2] == (50, 25, 50, 25))
check("one tile fills the area", U.tile_rects(1, (1, 2, 3, 4)) == [(1, 2, 3, 4)])
check("geometry parse/format", U.parse_geometry("58.6 16.3 25 34") == [58.6, 16.3, 25, 34] and U.fmt_geometry([58.6, 16.3, 25.0, 34.0]) == "58.6 16.3 25 34" and U.parse_geometry("1 2") is None)
# save with backup
with tempfile.TemporaryDirectory() as d:
    os.environ["SNAPBOOT_STATE_DIR"] = os.path.join(d, "state")
    p = os.path.join(d, "conf", "snapboot.conf")
    U.save_text(p, "a\n"); U.save_text(p, "b\n")
    check("save writes the file and keeps the previous one", open(p).read() == "b\n" and len(os.listdir(os.path.join(d, "state", "backups"))) == 1)
    for i in range(8):
        U.save_text(p, "v%d\n" % i)
    check("only the last 5 backups are kept", len(os.listdir(os.path.join(d, "state", "backups"))) == 5)
sys.exit(1 if fails else 0)
