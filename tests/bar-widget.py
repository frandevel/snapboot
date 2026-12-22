"""Load both widgets with Qt Quick and an isolated mock of the Omarchy bar."""
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import time
import tempfile

os.environ["QT_QPA_PLATFORM"] = "offscreen"
from PySide6.QtCore import QUrl, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlEngine, QQmlComponent
from PySide6.QtQuick import QQuickItem

ROOT = Path(__file__).resolve().parents[1]
app = QGuiApplication([])
engine = QQmlEngine()
components = []


def instance(path):
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(path)))
    components.append(component)
    assert component.isReady(), component.errorString()
    item = component.create()
    assert item is not None, component.errorString()
    return item


with tempfile.TemporaryDirectory() as tmp:
    base = Path(tmp)
    ui = base / "qs/Ui"
    commons = base / "qs/Commons"
    ui.mkdir(parents=True)
    commons.mkdir()
    engine.addImportPath(tmp)
    (ui / "qmldir").write_text("module qs.Ui\nBarWidget 1.0 BarWidget.qml\nBarIconButton 1.0 BarIconButton.qml\n")
    (ui / "BarWidget.qml").write_text("""import QtQuick
Item { property QtObject bar; property string moduleName }
""")
    (ui / "BarIconButton.qml").write_text("""import QtQuick
Item {
    property QtObject bar
    property string text
    property string tooltipText
    property real slotSize
    implicitWidth: slotSize
    implicitHeight: slotSize
    signal pressed(int button)
}
""")
    (commons / "qmldir").write_text("module qs.Commons\nsingleton Style 1.0 Style.qml\nsingleton Util 1.0 Util.qml\n")
    (commons / "Style.qml").write_text("""pragma Singleton
import QtQuick
QtObject { property var bar: ({ statusSlot: 22 }) }
""")
    (commons / "Util.qml").write_text(r"""pragma Singleton
import QtQuick
QtObject { function shellQuote(path) { return "'" + path.replace(/'/g, "'\\''") + "'" } }
""")
    (base / "Mock.qml").write_text("""import QtQuick
QtObject {
    property string snapshot: "{}"
    property var layoutConfig: JSON.parse(snapshot)
    property string command
    function run(cmd) { command = cmd }
}
""")
    shell = instance(base / "Mock.qml")
    home = base / "Demo user's home"
    home.mkdir()
    path = base / "bin"
    path.mkdir()
    for name in ("clients", "monitors"):
        (base / (name + ".json")).write_text("[]")
    env = dict(HOME=str(home), PATH=f"{path}:/usr/bin:/bin", TMPDIR=tmp, XDG_RUNTIME_DIR=tmp,
               SNAPBOOT_HYPRCTL=str(ROOT / "tests/mock-hyprctl"), MOCK_DIR=tmp,
               SNAPBOOT_LANG="en", GSK_RENDERER="cairo", GTK_A11Y="none", GIO_USE_VFS="local",
               DBUS_SESSION_BUS_ADDRESS="disabled:", GSETTINGS_BACKEND="memory")
    plugin_id = "io.github.frandevel.snapboot-bar"
    plugin = home / ".config/omarchy/plugins" / plugin_id
    args = [] if (ROOT / "snapboot-bar/preview.png").exists() else ["--without-preview"]
    dist = Path(subprocess.check_output([ROOT / "tools/bar-dist.py", "build", *args], env=env, text=True).strip())
    assert not shutil.which("snapboot", path=env["PATH"])

    def stub(name, script):
        dest = path / name
        dest.write_text("#!/bin/bash\nset -eu\n" + script)
        dest.chmod(0o755)

    stub("notify-send", 'echo "$@" >> "$HOME/notices"')
    if os.getenv("OMARCHY_TEST_ROOT"):
        # Real local clone, validation and menu selection. No IPC to a user's shell.
        omarchy = Path(os.environ["OMARCHY_TEST_ROOT"]).resolve()
        env["OMARCHY_PATH"] = str(omarchy)
        for name in ("plugin-add", "plugin-catalog", "git-url-check", "plugin-validate", "plugin-list", "menu-select"):
            shutil.copy2(omarchy / "bin" / ("omarchy-" + name), path)
        stub("omarchy-shell", """case "$2" in
  rescanPlugins) ;;
  listPlugins) omarchy-plugin-catalog ;;
  summon)
    jq -r '.options[]' <<<"$4" > "$HOME/options"
    echo "$PICK" > "$(jq -r '.selectionFile' <<<"$4")"
    touch "$(jq -r '.doneFile' <<<"$4")" ;;
  *) exit 1 ;;
esac""")
        stub("omarchy-plugin-enable", 'echo "$1" > "$HOME/enabled"')
        for cmd in (["init", "-q"], ["add", "."],
                    ["-c", "user.name=Snapboot Test", "-c", "user.email=test@example.invalid", "commit", "-qm", "Disposable offline fixture"]):
            subprocess.run(["git", *cmd], cwd=dist, env=env, check=True)
        subprocess.run(["omarchy-plugin-add", str(dist), "--yes", "--enable"], env=env, check=True, timeout=20)
        assert (home / "enabled").read_text().strip() == plugin_id
    else:
        stub("omarchy-menu-select", 'printf "%s\\n" "$@" > "$HOME/options"; echo "$PICK"')
        shutil.copytree(dist, plugin)
    catalog = instance(plugin / "Widget.qml")
    local = instance(ROOT / "omarchy-plugin/BarWidget.qml")
    for item in (catalog, local):
        item.setProperty("bar", shell)
        assert item.childItems()[0].property("tooltipText") == "Snapboot"
    for layout, hidden in [({}, False), ({"tray": ["snapboot.menu"]}, True),
                           ({"right": [{"id": "snapboot.menu"}]}, True),
                           ({"left": [{"id": "other"}]}, False)]:
        shell.setProperty("snapshot", json.dumps(layout))
        assert catalog.property("suppressed") == hidden
        assert catalog.implicitWidth() == catalog.implicitHeight() == (0 if hidden else 22)
        assert local.implicitWidth() == 22
        button = catalog.childItems()[0]
        assert button.isVisible() != hidden
        shell.setProperty("command", "")
        button.pressed.emit(Qt.RightButton.value)
        assert not shell.property("command")
        button.pressed.emit(Qt.LeftButton.value)
        assert ("menu --gui" in shell.property("command")) != hidden
        local.childItems()[0].pressed.emit(Qt.LeftButton.value)
        assert shell.property("command") == "'@SNAPBOOT@' menu --gui"
    # Execute what a left click actually sent to bar.run.
    button.pressed.emit(Qt.LeftButton.value)
    command = shell.property("command")
    cli = plugin / "bin/snapboot"
    assert shlex.split(command) == [str(cli), "menu", "--gui"], command
    config = home / ".config/snapboot/snapboot.conf"
    login = home / ".config/hypr/autostart.lua"

    def click(selection):
        subprocess.run(["/bin/bash", "-c", command], cwd=base, env=dict(env, PICK=selection),
                       check=True, timeout=10)
        assert "Open the configurator" in (home / "options").read_text()
        assert not (home / "old").exists()

    def check_ui(tag):
        if os.getenv("SNAPBOOT_TEST_GTK") != "1":
            return
        # Run this test under a private xvfb-run display.
        for key in ("DISPLAY", "XAUTHORITY"):
            env[key] = os.environ[key]
        dump = base / f"status-{tag}.json"
        env["SNAPBOOT_UI_AUTORUN"] = f"wait 1500;switch bar off;sysdump {dump};quit"
        click("Open the configurator")
        for _ in range(150):
            if dump.is_file() and dump.stat().st_size:
                break
            time.sleep(.1)
        data = json.loads(dump.read_text())
        assert data["status"]["ui"]["path"] == str(plugin / "bin/snapboot-ui")
        assert data["status"]["bar"] == {"kind": "catalog", "installed": True}
        assert not any(data["sensitive"]["bar"]) and all(data["switches"]["bar"])
        assert not (plugin.parent / "snapboot.menu").exists()
        assert config.read_bytes() == saved and not (home / "old").exists()
        print(f"Bundled GTK configurator and local backend passed ({tag})")

    assert not login.exists() and not config.exists()
    click("")
    assert config.is_file() and not login.exists()
    saved = config.read_bytes()
    check_ui("clean")
    assert not login.exists()
    config.write_text("[settings]\n# keep this layout\nstartup_delay = 0\n")
    saved = config.read_bytes()
    for name in ("snapboot", "snapboot-ui"):
        stub(name, 'touch "$HOME/old"; exit 1')
    click("")
    assert config.read_bytes() == saved and not login.exists()
    login.parent.mkdir(parents=True, exist_ok=True)
    login.write_text("-- keep existing settings\n")
    click("Start at login: no")
    line = next(s for s in login.read_text().splitlines() if s.startswith("o.exec_on_start("))
    assert shlex.split(json.loads(line[len("o.exec_on_start("):-1])) == [str(cli), "apply"]
    managed = login.read_bytes()
    click("")
    assert login.read_bytes() == managed
    click("Start at login: yes")
    assert login.read_text() == "-- keep existing settings\n"
    check_ui("old-path")
    print("Qt Quick: four layouts, clean install, old PATH, saved layout and opt-in login passed")
