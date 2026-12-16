import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "packaging/release-tag.sh"


class ReleaseTagTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.repo = work.name
        self.git("init", "-q", "-b", "main")
        self.git("commit", "--allow-empty", "-qm", "Initial")

    def git(self, *args):
        subprocess.run(["git", "-c", "user.name=CI", "-c", "user.email=ci@example.invalid", *args],
                       cwd=self.repo, check=True)

    def resolve(self, ref="refs/heads/main"):
        return subprocess.run(["bash", str(SCRIPT)], cwd=self.repo, env=dict(os.environ, GITHUB_REF=ref),
                              capture_output=True, text=True, check=True).stdout.strip()

    def test_patch_and_retry(self):
        self.assertEqual(self.resolve(), "v0.0.1")
        self.git("tag", "v2.0.9")
        self.git("tag", "-a", "v2.0.10", "-m", "stable")
        self.git("tag", "v2.0.11-rc1")
        self.git("tag", "v9x9x9")
        self.assertEqual(self.resolve(), "v2.0.10")
        self.assertEqual(self.resolve("refs/tags/v2.0.10"), "v2.0.10")
        self.git("commit", "--allow-empty", "-qm", "Next")
        self.assertEqual(self.resolve(), "v2.0.11")
        self.git("tag", "v2.0.11")
        self.assertEqual(self.resolve(), "v2.0.11")

    def test_reject_unrelated_refs(self):
        self.git("tag", "v1.0.0")
        self.git("commit", "--allow-empty", "-qm", "Next")
        for ref in ("refs/heads/dev", "refs/tags/v1.0.0", "refs/tags/v1.0", "refs/tags/v1.0.1-beta"):
            with self.subTest(ref=ref), self.assertRaises(subprocess.CalledProcessError):
                self.resolve(ref)
