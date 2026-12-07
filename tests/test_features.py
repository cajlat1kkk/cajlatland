"""Feature tests for profiles, launcher helpers, clipboard pinning, archives, themes, backup, and system helpers."""

import importlib.machinery
import importlib.util
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = ROOT / "home/.config/quickshell/scripts"


def load_module(name: str, path: Path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    assert spec is not None
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class FeatureTests(unittest.TestCase):
    def test_profiles_are_valid_and_wallpapers_exist(self):
        palettes_qml = (ROOT / "home/.config/quickshell/theme/Palettes.qml").read_text(encoding="utf-8")
        palette_ids = {"adaptive"} | set(re.findall(r'id:\s*"([a-z0-9_]+)"', palettes_qml))
        wallpapers_dir = ROOT / "home/.local/share/wallpapers"
        profiles_dir = ROOT / "home/.local/share/cajlatland/profiles"

        profiles = sorted(profiles_dir.glob("*.json"))
        self.assertGreaterEqual(len(profiles), 8)
        for profile_path in profiles:
            data = json.loads(profile_path.read_text(encoding="utf-8"))
            self.assertEqual(data.get("cajlatland"), 1, profile_path.name)
            self.assertTrue(data.get("name"), profile_path.name)
            self.assertIn(data.get("palette"), palette_ids, profile_path.name)
            self.assertIsInstance(data.get("settings"), dict, profile_path.name)
            wallpaper = data.get("wallpaper", "")
            self.assertTrue(wallpaper.startswith("~/.local/share/wallpapers/"), profile_path.name)
            wall_file = wallpapers_dir / wallpaper.split("/")[-1]
            self.assertTrue(wall_file.is_file(), f"Missing wallpaper {wall_file} referenced by {profile_path.name}")

    def test_bundled_configs_and_cleanup(self):
        expected_files = [
            "home/.config/mpv/mpv.conf",
            "home/.config/mpv/input.conf",
            "home/.config/zathura/zathurarc",
            "home/.config/zathura/cajlatland-theme",
            "home/.config/lazygit/config.yml",
            "home/.config/bat/config",
            "home/.config/tmux/tmux.conf",
            "system/usr/lib/cajlatland/battery-limit",
            "system/usr/share/polkit-1/actions/org.cajlatland.battery.policy",
        ]
        for rel in expected_files:
            self.assertTrue((ROOT / rel).is_file(), f"Missing expected file {rel}")
        self.assertFalse((ROOT / "home/.config/Thunar").exists())
        self.assertFalse((ROOT / "home/.config/xfce4").exists())

    def test_launcher_helper_convert_ssh_and_files(self):
        helper = load_module("launcher_helper", SCRIPTS_DIR / "launcher_helper.py")

        km_to_mi = helper.convert_expr("100 km to mi")
        self.assertEqual(len(km_to_mi), 1)
        self.assertTrue(km_to_mi[0]["result"].startswith("62.1"))

        temp = helper.convert_expr("32 f in c")
        self.assertEqual(temp[0]["result"], "0 °C")

        colors = helper.convert_expr("#0a84ff")
        self.assertEqual(len(colors), 2)
        self.assertEqual(colors[0]["result"], "rgb(10, 132, 255)")
        self.assertTrue(colors[1]["result"].startswith("hsl("))

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            ssh_dir = tmp_path / ".ssh"
            ssh_dir.mkdir()
            (ssh_dir / "config").write_text(
                "Host prod-api\n  HostName 10.0.0.5\n  User deploy\n  Port 2222\n\nHost *\n  ServerAliveInterval 60\n",
                encoding="utf-8",
            )
            (tmp_path / "notes-report.md").write_text("# Notes\n", encoding="utf-8")

            with patch.dict(os.environ, {"HOME": tmp}):
                hosts = helper.ssh_hosts()
                self.assertEqual(len(hosts), 1)
                self.assertEqual(hosts[0]["host"], "prod-api")
                self.assertEqual(hosts[0]["hostname"], "10.0.0.5")

                found = helper.search_files("notes-report", 10)
                self.assertTrue(any(item["name"] == "notes-report.md" for item in found))

    def test_clipboard_pin_and_wipe_preserves_pinned(self):
        clip = load_module("clipboard", SCRIPTS_DIR / "clipboard.py")
        with tempfile.TemporaryDirectory() as tmp:
            state_dir = Path(tmp) / "quickshell"
            payloads = state_dir / "clipboard"
            payloads.mkdir(parents=True)
            f_one = payloads / "clip-1.txt"
            f_two = payloads / "clip-2.txt"
            f_one.write_text("first", encoding="utf-8")
            f_two.write_text("second", encoding="utf-8")

            with patch.dict(os.environ, {"XDG_STATE_HOME": tmp}):
                clip.save([
                    {"key": "clip-1", "hash": "h1", "kind": "text", "mime": "text/plain",
                     "file": str(f_one), "preview": "first", "bytes": 5, "copied": 200},
                    {"key": "clip-2", "hash": "h2", "kind": "text", "mime": "text/plain",
                     "file": str(f_two), "preview": "second", "bytes": 6, "copied": 100},
                ])
                clip.pin("clip-2")
                ordered = clip.load()
                self.assertEqual([e["key"] for e in ordered], ["clip-2", "clip-1"])
                self.assertTrue(ordered[0]["pinned"])

                with patch("subprocess.run"):
                    clip.wipe()
                remaining = clip.load()
                self.assertEqual([e["key"] for e in remaining], ["clip-2"])
                self.assertTrue(f_two.exists())
                self.assertFalse(f_one.exists())

    def test_nautilus_archive_pack_and_extract(self):
        if not Path("/usr/bin/7z").exists():
            self.skipTest("/usr/bin/7z not installed")
        archive = load_module("cajlatland_archive", ROOT / "home/.local/share/nautilus-python/extensions/cajlatland-archive")
        strings = archive.MESSAGES["en"]
        with tempfile.TemporaryDirectory() as tmp:
            src_dir = Path(tmp) / "sample"
            src_dir.mkdir()
            (src_dir / "hello.txt").write_text("cajlatland archive test\n", encoding="utf-8")

            created = archive.pack("zip", [str(src_dir)], strings)
            self.assertTrue(created.is_file())
            self.assertEqual(created.suffix, ".zip")

            extracted_folder = archive.extract("extract-folder", [str(created)], strings)
            self.assertTrue((extracted_folder / "sample/hello.txt").is_file())

            created.unlink()
            # Test extract-here into clean folder
            unpack_dir = Path(tmp) / "unpack"
            unpack_dir.mkdir()
            zip_in_unpack = archive.pack("7z", [str(src_dir)], strings)
            target_archive = unpack_dir / "bundle.7z"
            zip_in_unpack.replace(target_archive)
            archive.extract("extract-here", [str(target_archive)], strings)
            self.assertTrue((unpack_dir / "sample/hello.txt").is_file())

    def test_theme_manager_new_targets(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            cfg = tmp_path / "config"
            state = tmp_path / "state"
            ff_profile = tmp_path / ".mozilla/firefox/test.default-release"
            ff_profile.mkdir(parents=True)
            (tmp_path / ".mozilla/firefox/profiles.ini").write_text(
                "[Profile0]\nName=default-release\nIsRelative=1\nPath=test.default-release\nDefault=1\n",
                encoding="utf-8",
            )
            sys.path.insert(0, str(SCRIPTS_DIR))
            try:
                with patch.dict(os.environ, {"HOME": tmp, "XDG_CONFIG_HOME": str(cfg), "XDG_STATE_HOME": str(state)}):
                    tm = load_module("theme_manager", SCRIPTS_DIR / "theme_manager.py")
                    colors = {
                        "background": "#1e1e2e",
                        "surface": "#313244",
                        "surfaceHover": "#45475a",
                        "border": "#585b70",
                        "text": "#cdd6f4",
                        "textMuted": "#a6adc8",
                        "accent": "#89b4fa",
                        "accentHover": "#b4befe",
                        "accentText": "#11111b",
                        "red": "#f38ba8",
                        "green": "#a6e3a1",
                    }
                    tm.write_firefox_css(colors)
                    tm.write_telegram_theme(colors)
                    tm.write_zathura_theme(colors)
                    tm.write_lazygit_theme(colors)
                    tm.write_tmux_theme(colors)
                    tm.write_mpv_theme(colors)

                    self.assertTrue((ff_profile / "chrome/userChrome.css").is_file())
                    self.assertTrue((Path(tm.STATE_DIR) / "cajlatland.tdesktop-theme").is_file())
                    self.assertTrue((cfg / "zathura/cajlatland-theme").is_file())
                    self.assertTrue((Path(tm.STATE_DIR) / "lazygit-theme.yml").is_file())
                    self.assertTrue((Path(tm.STATE_DIR) / "tmux-theme.conf").is_file())
                    self.assertTrue((Path(tm.STATE_DIR) / "mpv-theme.conf").is_file())
            finally:
                if sys.path and sys.path[0] == str(SCRIPTS_DIR):
                    sys.path.pop(0)

    def test_backup_export_import_and_safety(self):
        backup = load_module("backup", ROOT / "home/.local/share/cajlatland/backup.py")
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            cfg = tmp_path / "config"
            state = tmp_path / "state"
            (state / "quickshell").mkdir(parents=True)
            (cfg / "cajlatland-switcher").mkdir(parents=True)
            (cfg / "hypr/user").mkdir(parents=True)

            (state / "quickshell/settings.json").write_text('{"language":"ru"}\n', encoding="utf-8")
            (cfg / "cajlatland-switcher/dictionary.txt").write_text("cajlat\n", encoding="utf-8")
            (cfg / "hypr/user/custom.conf").write_text("# custom\n", encoding="utf-8")
            archive_path = tmp_path / "my-backup.tar.gz"

            with patch.dict(os.environ, {"HOME": tmp, "XDG_CONFIG_HOME": str(cfg), "XDG_STATE_HOME": str(state)}):
                res = backup.export_backup(str(archive_path))
                self.assertTrue(res["ok"])
                self.assertEqual(res["count"], 3)

                (state / "quickshell/settings.json").write_text('{"language":"en"}\n', encoding="utf-8")
                (cfg / "hypr/user/custom.conf").unlink()

                imp = backup.import_backup(str(archive_path))
                self.assertTrue(imp["ok"])
                self.assertEqual(imp["restored"], 3)
                self.assertEqual((state / "quickshell/settings.json").read_text(encoding="utf-8"), '{"language":"ru"}\n')
                self.assertTrue((cfg / "hypr/user/custom.conf").is_file())

                # Path traversal must be rejected before writing anything
                evil_tar = tmp_path / "evil.tar.gz"
                manifest = json.dumps({"cajlatland_backup": 1}).encode("utf-8")
                with tarfile.open(evil_tar, "w:gz") as tar:
                    mi = tarfile.TarInfo("manifest.json")
                    mi.size = len(manifest)
                    tar.addfile(mi, io.BytesIO(manifest))
                    bad = tarfile.TarInfo("../escape.txt")
                    bad.size = 4
                    tar.addfile(bad, io.BytesIO(b"nope"))
                with self.assertRaises(ValueError):
                    backup.import_backup(str(evil_tar))

                # Symlinks must be rejected
                sym_tar = tmp_path / "sym.tar.gz"
                with tarfile.open(sym_tar, "w:gz") as tar:
                    mi = tarfile.TarInfo("manifest.json")
                    mi.size = len(manifest)
                    tar.addfile(mi, io.BytesIO(manifest))
                    si = tarfile.TarInfo("state/quickshell/settings.json")
                    si.type = tarfile.SYMTYPE
                    si.linkname = "/etc/passwd"
                    tar.addfile(si)
                with self.assertRaises(ValueError):
                    backup.import_backup(str(sym_tar))

    def test_battery_limit_containers_ambient_and_bt_audio(self):
        battery_script = ROOT / "system/usr/lib/cajlatland/battery-limit"
        with tempfile.TemporaryDirectory() as tmp:
            bat0 = Path(tmp) / "class/power_supply/BAT0"
            bat0.mkdir(parents=True)
            thresh = bat0 / "charge_control_end_threshold"
            thresh.write_text("100\n", encoding="utf-8")

            env = dict(os.environ, CAJLATLAND_SYSFS_ROOT=tmp)
            got = subprocess.run([sys.executable, str(battery_script), "get"], capture_output=True, text=True, env=env, check=True)
            self.assertEqual(json.loads(got.stdout)["limit"], 100)

            changed = subprocess.run([sys.executable, str(battery_script), "set", "80"], capture_output=True, text=True, env=env, check=True)
            self.assertEqual(json.loads(changed.stdout)["limit"], 80)
            self.assertEqual(thresh.read_text(encoding="utf-8").strip(), "80")

            bad = subprocess.run([sys.executable, str(battery_script), "set", "50"], capture_output=True, text=True, env=env)
            self.assertNotEqual(bad.returncode, 0)

        containers = load_module("containers", SCRIPTS_DIR / "containers.py")
        parsed = containers.parse_ps_lines('{"ID":"abc123def456","Names":["web"],"Image":"nginx:alpine","State":"running","Status":"Up 2 hours"}\n')
        self.assertEqual(len(parsed), 1)
        self.assertTrue(parsed[0]["running"])
        self.assertEqual(parsed[0]["name"], "web")

        bt = load_module("bluetooth_audio", SCRIPTS_DIR / "bluetooth_audio.py")
        a2dp, headset = bt.classify_profiles({
            "a2dp-sink-aac": {"available": "yes"},
            "headset-head-unit-msbc": {"available": "yes"},
        })
        self.assertEqual(a2dp, "a2dp-sink-aac")
        self.assertEqual(headset, "headset-head-unit-msbc")

        ambient_res = subprocess.run([sys.executable, str(SCRIPTS_DIR / "ambient.py"), "status"], capture_output=True, text=True, check=True)
        ambient_payload = json.loads(ambient_res.stdout)
        self.assertIn("available", ambient_payload)
        self.assertIn("rain", ambient_payload["presets"])

    def test_cross_device_portability(self):
        media_tap = load_module("cajlatland_media_tap", ROOT / "home/.local/lib/cajlatland-media-tap.py")
        with tempfile.TemporaryDirectory() as tmp:
            sys_in = Path(tmp) / "sys"
            dev_in = Path(tmp) / "dev"
            dev_in.mkdir()

            # Touchpad with ABS_MT_POSITION_X (53) + Y (54) + BTN_TOOL_FINGER (325)
            pad_cap = sys_in / "event3/device/capabilities"
            pad_cap.mkdir(parents=True)
            (pad_cap / "abs").write_text(f"{(1 << 53) | (1 << 54):x}\n", encoding="utf-8")
            (pad_cap / "key").write_text("e520 10000 0 0 0 0\n", encoding="utf-8")
            (sys_in / "event3/device/properties").write_text("5\n", encoding="utf-8")
            (sys_in / "event3/device/name").write_text("ELAN Touchpad\n", encoding="utf-8")
            (dev_in / "event3").write_text("", encoding="utf-8")

            # Touchscreen (INPUT_PROP_DIRECT = bit 1) should be skipped in favor of touchpad
            ts_cap = sys_in / "event1/device/capabilities"
            ts_cap.mkdir(parents=True)
            (ts_cap / "abs").write_text(f"{(1 << 53) | (1 << 54):x}\n", encoding="utf-8")
            (ts_cap / "key").write_text("e520 10000 0 0 0 0\n", encoding="utf-8")
            (sys_in / "event1/device/properties").write_text("2\n", encoding="utf-8")
            (sys_in / "event1/device/name").write_text("Wacom HID Touchscreen\n", encoding="utf-8")
            (dev_in / "event1").write_text("", encoding="utf-8")

            found = media_tap.find_touchpad_device(str(sys_in), str(dev_in))
            self.assertEqual(found, str(dev_in / "event3"))

            # Desktop/VM without touchpad must exit cleanly (0)
            with patch.object(media_tap, "find_touchpad_device", return_value=None):
                self.assertEqual(media_tap.main(), 0)

        # Fallback to swww when awww is absent
        sys.path.insert(0, str(SCRIPTS_DIR))
        try:
            tm = load_module("theme_manager", SCRIPTS_DIR / "theme_manager.py")
            with patch("shutil.which", side_effect=lambda name: "/usr/bin/swww" if name == "swww" else None):
                self.assertEqual(tm.wallpaper_tool(), "swww")
        finally:
            if sys.path and sys.path[0] == str(SCRIPTS_DIR):
                sys.path.pop(0)

        # Multi-vendor battery limits: macsmc-battery & IdeaPad conservation_mode
        battery_script = ROOT / "system/usr/lib/cajlatland/battery-limit"
        with tempfile.TemporaryDirectory() as tmp:
            mac_bat = Path(tmp) / "class/power_supply/macsmc-battery"
            mac_bat.mkdir(parents=True)
            (mac_bat / "charge_control_end_threshold").write_text("80\n", encoding="utf-8")
            env = dict(os.environ, CAJLATLAND_SYSFS_ROOT=tmp)
            got = subprocess.run([sys.executable, str(battery_script), "get"], capture_output=True, text=True, env=env, check=True)
            self.assertEqual(json.loads(got.stdout)["limit"], 80)

        with tempfile.TemporaryDirectory() as tmp:
            cons = Path(tmp) / "bus/platform/drivers/ideapad_acpi/VPC2004:00"
            cons.mkdir(parents=True)
            (cons / "conservation_mode").write_text("0\n", encoding="utf-8")
            env = dict(os.environ, CAJLATLAND_SYSFS_ROOT=tmp)
            changed = subprocess.run([sys.executable, str(battery_script), "set", "80"], capture_output=True, text=True, env=env, check=True)
            self.assertEqual(json.loads(changed.stdout)["limit"], 80)
            self.assertEqual((cons / "conservation_mode").read_text(encoding="utf-8").strip(), "1")

        # ./setup hardware command runs cleanly
        hw_proc = subprocess.run([str(ROOT / "setup"), "hardware"], capture_output=True, text=True, check=True)
        self.assertIn("gpu", hw_proc.stdout)

        # hardware.lua loads cleanly under lua if installed
        if os.path.exists("/usr/bin/lua"):
            lua_check = subprocess.run(
                [
                    "lua", "-e",
                    f'package.path = "{ROOT}/home/.config/hypr/?.lua;" .. package.path; '
                    'local hw = require("modules.hardware"); '
                    'assert(type(hw.has_nvidia) == "boolean"); '
                    'assert(type(hw.has_igpu) == "boolean"); '
                    'assert(type(hw.is_pure_nvidia) == "boolean"); '
                    'assert(type(hw.is_hybrid_nvidia) == "boolean"); '
                    'assert(type(hw.is_vm) == "boolean"); '
                    'assert(type(hw.has_battery) == "boolean")',
                ],
                capture_output=True, text=True, check=True,
            )
            self.assertEqual(lua_check.returncode, 0)


if __name__ == "__main__":
    unittest.main()
