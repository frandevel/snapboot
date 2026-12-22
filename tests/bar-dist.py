"""Exercise the distribution tool in a disposable copy, without a desktop."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class Distribution(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        for folder in ("snapboot-bar", "omarchy-plugin", "tools", "backends", "data/icons"):
            shutil.copytree(ROOT / folder, self.root / folder)
        (self.root / "bin").mkdir()
        for name in ("bin/snapboot", "bin/snapboot-ui"):
            shutil.copy2(ROOT / name, self.root / name)
        self.source = self.root / "snapboot-bar"

    def tool(self, *args, ok=True):
        result = subprocess.run([self.root / "tools/bar-dist.py", *args],
                                env=dict(os.environ, TMPDIR=str(self.root)),
                                capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, ok, result.stderr)
        return result.stdout.strip()

    def test_version(self):
        self.tool("check")
        (self.root / "bin/snapboot").write_text("VERSION=99.12.3\n")
        self.tool("check", ok=False)
        self.tool("sync")
        self.tool("check")
        self.assertIn("Version 99.12.3", (self.source / "README.md").read_text())
        for folder in ("snapboot-bar", "omarchy-plugin"):
            self.assertIn('"version": "99.12.3"', (self.root / folder / "manifest.json").read_text())

    def test_stage(self):
        preview = self.source / "preview.png"
        preview.unlink(missing_ok=True)
        self.tool("build", ok=False)
        test = Path(self.tool("build", "--without-preview"))
        self.tool("verify", test, "--without-preview")
        self.assertFalse((test / "preview.png").exists())
        (self.source / "notes").write_text("exclude")
        shutil.copyfile(self.source / "docs/images/menu.png", preview)
        stage = Path(self.tool("build"))
        self.assertEqual(stage.parent, self.root)
        self.assertNotEqual(stage, test)
        self.assertFalse((stage / "notes").exists())
        self.tool("verify", stage)
        (stage / "Widget.qml").write_text("changed")
        self.tool("verify", stage, ok=False)
        self.assertEqual((stage / "Widget.qml").read_text(), "changed")

    def test_payload(self):
        shutil.copyfile(self.source / "docs/images/menu.png", self.source / "preview.png")
        stage = Path(self.tool("build"))
        for name in ("bin/snapboot", "bin/snapboot-ui", "backends/hyprland.sh", "data/icons/hicolor/scalable/apps/snapboot.svg"):
            target = stage / name
            self.assertEqual(target.read_bytes(), (ROOT / name).read_bytes())
            if name.startswith("bin/"):
                self.assertTrue(os.access(target, os.X_OK))
                target.chmod(0o644)
                self.tool("verify", stage, ok=False)
                target.chmod(0o755)
            target.unlink()
            self.tool("verify", stage, ok=False)
            shutil.copy2(ROOT / name, target)
        self.tool("verify", stage)
        for folder in ("bin", "backends", "data"):
            shutil.rmtree(stage / folder)
        self.tool("verify", stage, ok=False)

    def test_safety(self):
        stage = Path(self.tool("build", "--without-preview"))
        (stage / "extra").touch()
        self.tool("verify", stage, "--without-preview", ok=False)
        (stage / "extra").unlink()
        (stage / "link").symlink_to(self.source)
        self.tool("verify", stage, "--without-preview", ok=False)
        widget = self.source / "Widget.qml"
        widget.unlink()
        widget.symlink_to(ROOT / "snapboot-bar/Widget.qml")
        self.tool("build", "--without-preview", ok=False)


if __name__ == "__main__":
    unittest.main()
