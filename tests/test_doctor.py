import hashlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch


path = Path(__file__).resolve().parents[1] / "home/.local/share/cajlatland/doctor.py"
spec = importlib.util.spec_from_file_location("cajlatland_doctor", path)
doctor_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(doctor_module)


class DoctorTests(unittest.TestCase):
    def setUp(self):
        fixture = self.enterContext(TemporaryDirectory())
        self.root = Path(fixture)
        self.home = self.root / "private-home"
        self.state = self.root / "state" / "cajlatland"
        self.repo = self.root / "private-source"
        self.state.mkdir(parents=True)
        self.env = self.enterContext(patch.dict(os.environ, {
            "HOME": str(self.home), "XDG_STATE_HOME": str(self.state.parent),
            "HYPRLAND_INSTANCE_SIGNATURE": "private-session", "WAYLAND_DISPLAY": "private-socket",
        }, clear=True))
        self.running = False
        self.hidden = True
        self.commands = []
        self.enterContext(patch.object(doctor_module.shutil, "which", return_value="/usr/bin/qs"))
        self.enterContext(patch.object(doctor_module.os, "getuid", return_value=1000))
        self.enterContext(patch.object(doctor_module, "run", side_effect=self.run_command))
        (self.state / "version").write_text(f"v1.3.6\nmain\n{self.repo}\n")
        self.doctor = doctor_module.Doctor("ru")

    def run_command(self, *args, **kwargs):
        self.commands.append(args)
        response = ""
        if args == ("hyprctl", "-j", "instances"):
            response = json.dumps([
                {"instance": "another-session", "wl_socket": "another-socket"},
                {"instance": "private-session", "wl_socket": "private-socket"},
            ])
        elif args[-2:] == ("-j", "version"):
            response = '{"tag":"v0.57.2","private_path":"/tmp/secret"}'
        elif args[:2] == ("qs", "list"):
            response = json.dumps([{"pid": 42}]) if self.running else "[]"
        elif args[-2:] == ("bar", "state"):
            response = json.dumps({"ready": True, "hidden": self.hidden})
        elif args[-2:] == ("bar", "show"):
            self.hidden = False
            response = '{"ok":true}'
        elif args[:1] == ("hyprctl",) and "dispatch" in args:
            self.running = True
            response = "ok"
        return subprocess.CompletedProcess(args, 0, stdout=response, stderr="private error log")

    def seed_manifest(self, files):
        records = []
        for name, content in files.items():
            source = self.repo / "home" / name
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_bytes(content)
            records.append(f"{hashlib.sha256(content).hexdigest()}\t{name}\n")
        (self.state / "home.manifest").write_text("".join(records))

    def test_report_contains_no_paths_or_raw_output(self):
        self.seed_manifest({".config/quickshell/shell.qml": b"installed"})
        report = self.doctor.report()
        self.assertTrue(report["needsRepair"])
        self.assertIn("Отсутствуют файлы оболочки: 1", report["report"])
        self.assertIn("v0.57.2", report["report"])
        self.assertNotIn("private", json.dumps(report))
        self.assertNotIn("/tmp/", json.dumps(report))
        self.assertFalse(any("dispatch" in args for args in self.commands))

    def test_repair_starts_shell_and_preserves_existing_files(self):
        self.seed_manifest({
            ".config/quickshell/shell.qml": b"installed shell",
            ".config/quickshell/settings/KeysSection.qml": b"installed keys",
            ".config/hypr/hyprland.lua": b"installed Hyprland",
        })
        edited = self.home / ".config/quickshell/settings/KeysSection.qml"
        edited.parent.mkdir(parents=True)
        edited.write_bytes(b"user edit")
        self.assertEqual(self.doctor.repair_panel(), {"ok": True, "message": "Панель восстановлена", "restored": 1})
        self.assertTrue(self.running)
        self.assertFalse(self.hidden)
        self.assertEqual((self.home / ".config/quickshell/shell.qml").read_bytes(), b"installed shell")
        self.assertEqual(edited.read_bytes(), b"user edit")
        self.assertFalse((self.home / ".config/hypr/hyprland.lua").exists())

    def test_refuses_a_mismatched_release_copy(self):
        self.seed_manifest({".config/quickshell/shell.qml": b"installed version"})
        (self.repo / "home/.config/quickshell/shell.qml").write_bytes(b"new upstream version")
        report = self.doctor.repair_panel()
        self.assertFalse(report["ok"])
        self.assertEqual(report["restored"], 0)
        self.assertFalse((self.home / ".config/quickshell/shell.qml").exists())

    def test_restores_from_matching_backup_without_checkout_copy(self):
        name = ".config/quickshell/shell.qml"
        content = b"installed version"
        self.seed_manifest({name: content})
        (self.repo / "home" / name).unlink()
        backup = self.state / "backups/20261203-123000/home" / name
        backup.parent.mkdir(parents=True)
        backup.write_bytes(content)
        self.assertTrue(self.doctor.repair_panel()["ok"])
        self.assertEqual((self.home / name).read_bytes(), content)

    def test_repairs_neither_symlink_nor_outside_target(self):
        name = ".config/quickshell/shell.qml"
        self.seed_manifest({name: b"installed version"})
        target = self.home / name
        target.parent.mkdir(parents=True)
        outside = self.root / "outside.qml"
        target.symlink_to(outside)
        self.assertFalse(self.doctor.repair_panel()["ok"])
        self.assertTrue(target.is_symlink())
        self.assertFalse(outside.exists())

    def test_translations_for_all_supported_languages(self):
        self.seed_manifest({".config/quickshell/shell.qml": b"installed"})
        expected_headings = {
            "en": "Cajlatland diagnostics",
            "ru": "Диагностика Cajlatland",
            "fr": "Diagnostics Cajlatland",
            "de": "Cajlatland-Diagnose",
            "es": "Diagnóstico de Cajlatland",
        }
        for lang, heading in expected_headings.items():
            report = doctor_module.Doctor(lang).report()
            self.assertTrue(report["ok"])
            self.assertTrue(report["report"].startswith(heading + "\n"))
            self.assertEqual(len(report["checks"]), 10)


if __name__ == "__main__":
    unittest.main()
