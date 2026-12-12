import hashlib
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    "version", ROOT / "home/.config/quickshell/scripts/version.py")
version = importlib.util.module_from_spec(spec)
spec.loader.exec_module(version)


@unittest.skipIf(os.geteuid() == 0, "setup requires a regular user")
class Profiles(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.plan = self.home / "state/cajlatland/install-plan"
        self.env = dict(os.environ, HOME=work.name, XDG_STATE_HOME=str(self.home / "state"),
                        PATH=f"{work.name}:{os.environ['PATH']}", NO_COLOR="1")
        for tool in ("sudo", "pacman", "pacman-conf"):
            path = self.home / tool
            path.write_text("#!/bin/sh\necho multilib\n" if tool == "pacman-conf"
                            else "#!/bin/sh\nexit 42\n")
            path.chmod(0o755)

    def check_plan(self, *args, valid=True):
        proc = subprocess.run([ROOT / "setup", "preflight", *args], env=self.env,
                              capture_output=True, text=True)
        self.assertEqual(proc.returncode == 0, valid, proc.stdout + proc.stderr)
        return proc.stdout

    def packages(self, profile):
        line = self.check_plan("--profile", profile).split("repository packages: ")[1]
        return set(line.splitlines()[0].split())

    def test_components(self):
        minimal = self.packages("minimal")
        standard = self.packages("standard")
        full = self.packages("full")
        self.assertTrue({"hyprland", "quickshell", "kitty"} <= minimal < standard < full)
        self.assertNotIn("firefox", minimal)
        self.assertNotIn("neovim", standard)
        self.assertEqual(self.packages("gaming") - standard,
                         {"steam", "mangohud", "gamescope", "gamemode"})
        self.assertTrue({"neovim", "docker"} <= self.packages("developer"))
        self.assertEqual(full, {line.split()[0] for line in
                               (ROOT / "packages/pacman.txt").read_text().splitlines()
                               if line.strip() and not line.startswith("#")})
        self.assertFalse(self.plan.parent.exists())

    def test_saved_options_and_reset(self):
        self.plan.parent.mkdir(parents=True)
        self.plan.write_text("v1:custom:111111:paru\n")
        self.assertIn("profile=custom portable=1", self.check_plan())
        self.assertIn("packages=1 aur=1 system=1 plugins=1 extras=1", self.check_plan())
        self.assertIn("profile=full portable=0", self.check_plan("--full"))
        self.assertEqual(self.plan.read_text(), "v1:custom:111111:paru\n")
        self.plan.write_text("invalid")
        self.check_plan(valid=False)
        self.check_plan("--shell-only")
        self.check_plan("--profile=invalid", valid=False)

    def test_legacy_and_conflicting_modes(self):
        self.plan.parent.mkdir(parents=True)
        self.plan.with_name("install-mode").write_text("shell\n")
        self.assertIn("profile=minimal", self.check_plan())
        self.check_plan("--shell-only", "--full", valid=False)


class Releases(unittest.TestCase):
    @patch("urllib.request.urlopen")
    def test_check_and_offline(self, fetch):
        with tempfile.TemporaryDirectory() as repo:
            (Path(repo) / ".cajlatland-version").touch()
            fetch.return_value = io.BytesIO(b'{"tag_name":"v1.10.0"}')
            self.assertEqual(version.report(repo, True, "v1.9.9")["behind"], 1)
            fetch.return_value = io.BytesIO(b'{"tag_name":"v1.9.9"}')
            self.assertEqual(version.report(repo, True, "v1.10.0")["behind"], 0)
            fetch.return_value = io.BytesIO(b'{"tag_name":"v1.10.0"}')
            self.assertEqual(version.report(repo, True, "v1.10.0-dirty")["behind"], 0)
            fetch.side_effect = OSError("offline")
            self.assertTrue(version.report(repo, True, "v1.0.0")["offline"])

    @patch("subprocess.run")
    @patch("urllib.request.urlopen")
    def test_verify_before_launch(self, fetch, run):
        payload = b"installer"
        checksum = hashlib.sha256(payload).hexdigest().encode() + b"  cajlatland.run\n"
        for data in (b"damaged", payload):
            fetch.side_effect = [io.BytesIO(b'{"tag_name":"v1.5.0"}'),
                                 io.BytesIO(checksum), io.BytesIO(data)]
            if data != payload:
                with self.assertRaisesRegex(ValueError, "mismatch"):
                    version.update_release("v1.4.0", [])
                run.assert_not_called()
            else:
                version.update_release("v1.4.0", ["--portable"])
                self.assertEqual(run.call_args.args[0][2:], ["--setup-install", "v1.5.0", "--portable"])
