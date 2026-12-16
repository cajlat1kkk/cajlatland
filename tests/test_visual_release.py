import json
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
QS = ROOT / "home/.config/quickshell"
LOOKS = (QS / "theme/Looks.js").read_text()


class VisualReleaseTests(unittest.TestCase):
    def test_gallery_assets(self):
        palettes = (QS / "theme/Palettes.qml").read_text()
        entries = re.findall(r'^    \["(\w+)", "([\w-]+)", "(\w+)", "(\w+)"', LOOKS, re.M)
        self.assertEqual(len(entries), 10)
        self.assertEqual(len({entry[0] for entry in entries}), 10)
        for name, image, palette, style in entries:
            self.assertTrue((ROOT / "home/.local/share/wallpapers" / (image + ".jpeg")).is_file(), name)
            if palette != "adaptive":
                self.assertIn(f'id: "{palette}"', palettes)
            self.assertIn(style, ("classic", "glass", "liquid"))

    def test_control_layouts(self):
        catalogue = (QS / "services/ControlsService.qml").read_text()
        allowed = {key: json.loads(sizes) for key, sizes in
                   re.findall(r'id: "(\w+)",[^\n]*?sizes: (\[[^\]]+\])', catalogue)}
        layouts = json.loads(LOOKS.split("const layouts = ", 1)[1].split(".map(", 1)[0])
        self.assertEqual(len(layouts), 5)
        for name, cols, rows, blocks in layouts:
            used = set()
            self.assertLessEqual(cols, 6)
            self.assertLessEqual(rows, 8)
            self.assertEqual(len(blocks), len({b[0] for b in blocks}), name)
            for block, x, y, size in blocks:
                self.assertIn(size, allowed[block], name)
                w, h = map(int, size.split("x"))
                cells = {(x + i, y + j) for i in range(w) for j in range(h)}
                self.assertFalse(used & cells, name)
                used.update(cells)
            self.assertEqual(used, {(x, y) for x in range(cols) for y in range(rows)}, name)

    def test_sidebar_icons(self):
        sections = (QS / "settings/SettingsPanel.qml").read_text()
        names = re.findall(r'id: "(\w+)", category:', sections)
        self.assertTrue(names)
        for name in names:
            icon = ET.parse(QS / "theme/icons" / (name + ".svg"))
            self.assertEqual(icon.getroot().get("viewBox"), "0 0 24 24")
