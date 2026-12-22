"""Real GTK input on the private Xvfb server created by ui-detail.sh."""
import ctypes as c
import os
from pathlib import Path
import runpy
import subprocess
import sys
import traceback

assert os.environ["TEST_DISPLAY"] == os.environ["DISPLAY"]
ui = runpy.run_path(str(Path(__file__).resolve().parents[1] / "bin/snapboot-ui"), run_name="snapboot_ui")
Win, GLib = ui["Win"], ui["GLib"]
x = c.CDLL("libX11.so.6")
xt = c.CDLL("libXtst.so.6")
x.XOpenDisplay.restype = c.c_void_p
display = c.c_void_p(x.XOpenDisplay(None))
assert display.value
passed = False


def pointer(px, py, button=None):
    xt.XTestFakeMotionEvent(display, -1, round(px), round(py), 0)
    if button is not None:
        xt.XTestFakeButtonEvent(display, 1, button, 0)
    x.XFlush(display)


def scenarios(w):
    global passed

    def point(widget, offset=None):
        ok, rect = widget.compute_bounds(w)
        assert ok and widget.get_mapped()
        dx, dy = offset or (rect.get_width()/2, rect.get_height()/2)
        return rect.get_x() + dx, rect.get_y() + dy

    def click(widget, offset=None):
        pos = point(widget, offset)
        pointer(*pos, True)
        pointer(*pos, False)

    def shot(name):
        if len(sys.argv) > 1:
            w.screenshot(str(Path(sys.argv[1]) / (name + ".png")))

    panel = w.stack.get_visible_child_name
    terminal, chrome = w.cfg.apps[:2]
    version = subprocess.check_output([os.environ["SNAPBOOT_BIN"], "--version"], text=True).split()[-1]
    assert w.version_lbl.get_mapped() and w.version_lbl.get_text() == "v" + version
    assert panel() == "settings"
    w.handle_key("Down", 0)
    yield
    assert w.sel is chrome and panel() == "settings"
    w.s_widgets["startup_delay"].grab_focus()
    yield
    assert not w.handle_key("Return", 0)
    shot("ajustes")
    click(w.rows[chrome][2])
    yield
    assert panel() == "detail" and w.d["url"].get_mapped()
    assert w.d["url"].get_text() == chrome.get("url") == "https://example.org/start"
    assert not w.dirty()
    shot("chrome")
    scroll = w.stack.get_visible_child().get_vadjustment()
    scroll.set_value(scroll.get_upper())
    yield
    click(w.rows[chrome][2])
    yield
    assert scroll.get_value() == 0 and not w.dirty()
    click(w.settings_btn)
    yield
    assert panel() == "settings"
    click(w.rows[terminal][4])
    yield
    assert terminal.get("enabled") == "no" and panel() == "settings"
    click(w.rows[terminal][4])
    yield
    click(w.rows[terminal][2])
    yield
    assert w.sel is terminal and panel() == "detail" and not w.d["urlrow"].get_visible()
    w.handle_key("Escape", 0)
    w.show_right(False)
    yield

    def card():
        left, top, width, height, *_ = next(h for h in w.canvas.hits if h[4] == "app" and h[5] is chrome)
        return point(w.canvas, (left + width/2, top + height/2))

    px, py = card()
    pointer(px, py, True)
    yield
    pointer(px + 16, py)
    yield
    assert w.canvas.drag and w.canvas.drag["moved"]
    pointer(px + 16, py, False)
    yield
    assert panel() == "settings" and not w.right_open()
    for _ in range(2):
        pointer(*card(), True)
        pointer(*card(), False)
        yield
        assert w.sel is chrome and panel() == "detail" and w.right_open()
        assert w.d["url"].get_mapped() and w.d["url"].get_text() == chrome.get("url")
        click(w.settings_btn)
        yield
        assert panel() == "settings"
    assert w.handle_key("Return", 0) and panel() == "detail"
    passed = True


def start(w):
    steps = scenarios(w)

    def advance():
        try:
            next(steps)
            return True
        except StopIteration:
            pass
        except Exception:
            traceback.print_exc()
        w.get_application().quit()
        return False

    GLib.timeout_add(300, advance)
    return False


Win.autorun_start = start
sys.exit(ui["main"]([sys.argv[0]]) or int(not passed))
