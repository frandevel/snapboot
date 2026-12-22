"""Run via ui-export.sh. Check GTK after a frame, including the rendered layout."""
import os
from pathlib import Path
import runpy
import sys
import time
import traceback

ui = runpy.run_path(str(Path(__file__).resolve().parents[1] / "bin/snapboot-ui"), run_name="snapboot_ui")
Win, GLib = ui["Win"], ui["GLib"]
root = Path(os.environ["TMPDIR"])
passed = False
messages = []
toast = Win.toast


def record(self, text):
    messages.append(text)
    toast(self, text)


original = ui["run_cli"]


def run_cli(args, *params, **kwargs):
    if args[0] == "export" and args[1].endswith("/exception.conf"):
        raise RuntimeError("test worker failure")
    return original(args, *params, **kwargs)


Win.run_async.__globals__["run_cli"] = run_cli


def scenarios(win):
    global passed
    label = win.status_lbl
    initial = label.get_label()
    assert initial and label.get_mapped()
    for name in ("ok", "missing/error", "slow", "bytes", "exception", "retry"):
        path = root / (name + ".conf")
        messages.clear()
        win.export_to(str(path), False)
        assert win.busy and label.get_label() == "Exportando…"
        if name == "slow":
            win.changed()
            win.export_to(str(root / "duplicate.conf"), False)
            assert label.get_label() == "Exportando…"
        deadline = time.monotonic() + 5
        observed = False
        while win.busy and time.monotonic() < deadline:
            if name == "slow" and path.exists() and label.get_layout().get_text() == "Exportando…":
                observed = True
            yield
        yield
        print(name, "busy:", win.busy, "status:", label.get_label(), "toast:", messages, flush=True)
        assert not win.busy and label.get_label() == label.get_layout().get_text() == initial
        assert label.get_tooltip_text() == initial
        assert not list(root.glob("snapboot-ui-*.conf"))
        if name in ("missing/error", "exception"):
            assert not path.exists() and messages[-1].startswith("La exportación ha fallado")
        else:
            assert path.read_text().startswith("# snapboot export 1")
            assert messages[-1].startswith("Exportadas 8 aplicaciones")
        if name == "slow":
            assert observed and not (root / "duplicate.conf").exists()
        if name in ("slow", "bytes"):
            assert original(["import", str(path), "--merge", "--plan", "--json"])[0] == 0
    passed = True


def start(win):
    steps = scenarios(win)

    def advance():
        try:
            next(steps)
            return True
        except StopIteration:
            pass
        except Exception:
            traceback.print_exc()
        win.get_application().quit()
        return False

    GLib.timeout_add(60, advance)
    return False


Win.toast = record
Win.autorun_start = start
sys.exit(ui["main"](sys.argv) or int(not passed))
