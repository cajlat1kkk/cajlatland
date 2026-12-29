#!/usr/bin/env python3
# ╭──────────────────────────────────────────────────────────────────────────╮
# │                                                                          │
# │   V E R S I O N                                                          │
# │   the checkout cajlatland was installed from · what it has waiting          │
# │                                                                          │
# │   github.com/cajlat1kkk/cajlatland                                       │
# │                                                                          │
# ╰──────────────────────────────────────────────────────────────────────────╯

"""Compare what was installed from a checkout with that checkout's remote.

The checkout is told, never looked for: `setup sync` records its path, the
version it copied and the tree of what it copied, and the shell passes them
in. `check` fetches first and `status` answers from what was fetched before.
The fetch never asks for anything — no terminal prompt, no ssh password — so a
remote needing credentials is offline rather than a wait.

Packaged installs use GitHub Releases. Only update-release downloads and
runs an installer, from the terminal opened by the shell.
"""

import hashlib
import http.client
import json
from pathlib import Path
import re
import shutil
import tempfile
import urllib.request
import os
import subprocess
import sys

# Commits carried to the panel. The count is `behind`, whole.
LISTED = 12

FETCH_TIMEOUT = 25

ENV = dict(os.environ, LANG="C", LC_ALL="C",
           GIT_TERMINAL_PROMPT="0",
           GIT_SSH_COMMAND="ssh -oBatchMode=yes",
           GIT_OPTIONAL_LOCKS="0")


def git(repo, *args, timeout=15):
    try:
        return subprocess.run(["git", "-C", repo, *args], capture_output=True,
                              text=True, timeout=timeout, env=ENV)
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"git {args[0]} failed: {error}", file=sys.stderr)
        return None


def out(result):
    return result.stdout.strip() if result is not None and result.returncode == 0 else ""


def installed_commit(repo, version):
    """The commit `setup sync` recorded, or "" when this checkout lacks it."""
    name = version.removesuffix("-dirty")
    if not name or name == "unknown":
        return ""
    return out(git(repo, "rev-parse", "--verify", "--quiet", f"{name}^{{commit}}"))


def synced_commit(repo, base, upstream, tree):
    """The newest commit on the way whose tree is the one a sync copied.

    Edits synced before they were committed are on the desk already; the
    commit that records them, and every one before it, is not waiting.
    """
    if not tree:
        return ""
    for line in out(git(repo, "log", "--format=%H %T",
                        f"{base}..{upstream}")).splitlines():
        commit, _, commit_tree = line.partition(" ")
        if commit_tree == tree:
            return commit
    return ""


PROJECT = "cajlat1kkk/cajlatland"
TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")


def latest_release(current):
    with urllib.request.urlopen(f"https://api.github.com/repos/{PROJECT}/releases/latest",
                                timeout=FETCH_TIMEOUT) as response:
        tag = json.load(response)["tag_name"]
    if not isinstance(tag, str) or not TAG.fullmatch(tag):
        raise ValueError("invalid release tag")
    base = current.partition("-")[0]
    if TAG.fullmatch(base):
        if tuple(map(int, tag[1:].split("."))) <= tuple(map(int, base[1:].split("."))):
            return ""
    return tag


def release_report(current, fetch):
    result = dict(available=True, upstream="GitHub Releases", behind=0, target="", offline=False)
    if fetch:
        try:
            result["target"] = latest_release(current)
            result["behind"] = int(bool(result["target"]))
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError) as error:
            print(f"Release check failed: {error}", file=sys.stderr)
            result["offline"] = True
    return result


def update_release(current, args):
    tag = latest_release(current)
    if not tag:
        print(f"Up to date ({current})")
        return 0
    print(f"GitHub Releases: {current} → {tag}", flush=True)
    url = f"https://github.com/{PROJECT}/releases/download/{tag}/cajlatland.run"
    with tempfile.TemporaryDirectory(prefix="cajlatland-") as work:
        installer = Path(work) / "cajlatland.run"
        with urllib.request.urlopen(url + ".sha256", timeout=FETCH_TIMEOUT) as response:
            checksum = response.read(256).strip()
        if not re.fullmatch(rb"[0-9a-f]{64}  cajlatland\.run", checksum):
            raise ValueError("invalid release checksum file")
        with urllib.request.urlopen(url, timeout=FETCH_TIMEOUT) as response, installer.open("wb") as dest:
            shutil.copyfileobj(response, dest)
        with installer.open("rb") as source:
            if hashlib.file_digest(source, "sha256").hexdigest().encode() != checksum[:64]:
                raise ValueError("release checksum mismatch")
        return subprocess.run(["bash", str(installer), "--setup-install", tag, *args]).returncode


def report(repo, fetch, version="", tree=""):
    if repo and (Path(repo) / ".cajlatland-version").is_file() and not (Path(repo) / ".git").exists():
        return release_report(version, fetch)
    if not repo or out(git(repo, "rev-parse", "--is-inside-work-tree")) != "true":
        return {"available": False}

    branch = out(git(repo, "rev-parse", "--abbrev-ref", "HEAD"))
    # Without an upstream there is nothing to compare against, and `setup
    # update` has nothing to pull: it installs what is already here.
    upstream = out(git(repo, "rev-parse", "--abbrev-ref",
                       "--symbolic-full-name", "@{upstream}"))
    answer = {"available": True, "branch": branch, "upstream": upstream,
              "behind": 0, "ahead": 0, "target": "", "commits": [],
              "offline": False, "unsynced": False}
    head_tree = out(git(repo, "rev-parse", "HEAD^{tree}"))
    dirty_home = bool(out(git(repo, "status", "--porcelain", "--", "home")))
    answer["unsynced"] = (not tree) or (bool(head_tree) and head_tree != tree) or dirty_home
    if not upstream:
        return answer

    if fetch:
        result = git(repo, "fetch", "--quiet", "--tags",
                     upstream.split("/", 1)[0], timeout=FETCH_TIMEOUT)
        if result is None or result.returncode != 0:
            if result is not None:
                print(result.stderr.strip(), file=sys.stderr)
            # The counts below still answer, from the last fetch.
            answer["offline"] = True

    # What each side has that the other does not. Commits of your own are
    # what stops `pull --ff-only`, so they are reported rather than counted
    # into the total.
    counts = out(git(repo, "rev-list", "--left-right", "--count",
                     f"HEAD...{upstream}")).split()
    if len(counts) == 2 and all(count.isdigit() for count in counts):
        answer["ahead"] = int(counts[0])
        answer["behind"] = int(counts[1])

    # Waiting is counted from what was installed: a pull that landed and an
    # install that stopped leave HEAD current and the desk behind it.
    base = installed_commit(repo, version) or "HEAD"
    base = synced_commit(repo, base, upstream, tree) or base
    if base != "HEAD":
        waiting = out(git(repo, "rev-list", "--count", f"{base}..{upstream}"))
        if waiting.isdigit():
            answer["behind"] = int(waiting)
    if answer["behind"] == 0:
        return answer

    answer["commits"] = [
        {"hash": line.split("\t", 1)[0], "subject": line.split("\t", 1)[1]}
        for line in out(git(repo, "log", f"--max-count={LISTED}",
                            "--pretty=%h\t%s", f"{base}..{upstream}")).splitlines()
        if "\t" in line]
    # What the version figure would read after the update: the remote's own
    # describe, in the shape `setup` records this one in.
    answer["target"] = out(git(repo, "describe", "--tags", "--always",
                               "--abbrev=7", upstream))
    return answer


def main():
    verb = sys.argv[1] if len(sys.argv) > 1 else "status"
    repo = sys.argv[2] if len(sys.argv) > 2 else ""
    version = sys.argv[3] if len(sys.argv) > 3 else ""
    tree = sys.argv[4] if len(sys.argv) > 4 else ""
    if verb == "update-release":
        try:
            sys.exit(update_release(sys.argv[2], sys.argv[3:]))
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError) as error:
            sys.exit(f"Release update failed: {error}")
    if verb not in ("status", "check"):
        print(f"Unknown verb: {verb}", file=sys.stderr)
        print(json.dumps({"available": False}))
        return
    print(json.dumps(report(repo, verb == "check", version, tree)))


if __name__ == "__main__":
    main()
