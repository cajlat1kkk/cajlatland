#!/usr/bin/env python3
"""Export and restore Cajlatland configuration, profiles, notes, tasks, and switcher data."""

import io
import json
import os
from pathlib import Path, PurePosixPath
import sys
import tarfile
import tempfile
import time

SHELL_STATE_FILES = (
    "settings.json",
    "state.json",
    "profiles.json",
    "notes.json",
    "tasks.json",
    "clipboard.json",
    "pet.json",
    "screentime.json",
    "shortcuts.json",
)

SWITCHER_FILES = (
    "config.toml",
    "excluded.txt",
    "dictionary.txt",
    "snippets.json",
)


def xdg_state_dir():
    return Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "quickshell"


def xdg_config_dir():
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")


def allowed_targets():
    state_dir = xdg_state_dir()
    config_dir = xdg_config_dir()
    mapping = {}
    for name in SHELL_STATE_FILES:
        mapping[f"state/quickshell/{name}"] = state_dir / name
    for name in SWITCHER_FILES:
        mapping[f"config/cajlatland-switcher/{name}"] = config_dir / "cajlatland-switcher" / name
    return mapping


def atomic_write_bytes(dest: Path, data: bytes):
    dest.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=dest.parent, prefix=f".{dest.name}-", suffix=".tmp")
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
        os.replace(tmp_name, dest)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def export_backup(archive_arg=""):
    target = Path(archive_arg).expanduser() if archive_arg else Path.home() / f"cajlatland-backup-{time.strftime('%Y%m%d-%H%M%S')}.tar.gz"
    target = target.resolve()
    target.parent.mkdir(parents=True, exist_ok=True)

    sources = allowed_targets()
    entries = []
    for arcname, host_path in sources.items():
        if host_path.is_file():
            entries.append((arcname, host_path))

    hypr_user = xdg_config_dir() / "hypr/user"
    if hypr_user.is_dir():
        for root, _dirs, files in os.walk(hypr_user):
            for fname in sorted(files):
                fpath = Path(root) / fname
                if fpath.is_file() and not fpath.is_symlink():
                    rel = fpath.relative_to(hypr_user).as_posix()
                    entries.append((f"config/hypr/user/{rel}", fpath))

    manifest = json.dumps(
        {
            "cajlatland_backup": 1,
            "created_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "files": [arc for arc, _ in entries],
        },
        indent=2,
        ensure_ascii=False,
    ).encode("utf-8")

    fd, tmp_name = tempfile.mkstemp(dir=target.parent, prefix=".cajlatland-backup-", suffix=".tar.gz")
    os.close(fd)
    try:
        with tarfile.open(tmp_name, "w:gz") as tar:
            info = tarfile.TarInfo("manifest.json")
            info.size = len(manifest)
            info.mtime = int(time.time())
            tar.addfile(info, io.BytesIO(manifest))
            for arcname, host_path in entries:
                tar.add(host_path, arcname=arcname, recursive=False)
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise

    return {"ok": True, "path": str(target), "count": len(entries)}


def resolve_restore_target(member_name: str, static_map: dict, hypr_user_dir: Path) -> Path | None:
    if not member_name or member_name.startswith("/") or "\\" in member_name:
        return None
    posix = PurePosixPath(member_name)
    if any(part in ("", ".", "..") for part in posix.parts):
        return None
    clean = posix.as_posix()
    if clean == "manifest.json":
        return None
    if clean in static_map:
        return static_map[clean]
    prefix = "config/hypr/user/"
    if clean.startswith(prefix) and len(clean) > len(prefix):
        rel = clean[len(prefix) :]
        return hypr_user_dir / rel
    return None


def import_backup(archive_arg: str):
    if not archive_arg:
        raise ValueError("backup archive path is required")
    src = Path(archive_arg).expanduser().resolve()
    if not src.is_file():
        raise ValueError(f"backup file not found: {src}")

    static_map = allowed_targets()
    hypr_user_dir = xdg_config_dir() / "hypr/user"

    to_write = []
    has_manifest = False
    with tarfile.open(src, "r:*") as tar:
        for member in tar.getmembers():
            if not member.isfile():
                raise ValueError(f"unsafe or unsupported archive member type: {member.name}")
            if member.name == "manifest.json":
                fobj = tar.extractfile(member)
                manifest_data = json.loads((fobj.read() if fobj else b"{}").decode("utf-8"))
                if manifest_data.get("cajlatland_backup") != 1:
                    raise ValueError("unsupported backup manifest version")
                has_manifest = True
                continue
            dest = resolve_restore_target(member.name, static_map, hypr_user_dir)
            if dest is None:
                raise ValueError(f"rejected archive member path: {member.name}")
            fobj = tar.extractfile(member)
            if fobj is None:
                raise ValueError(f"cannot read archive member: {member.name}")
            to_write.append((dest, fobj.read()))

    if not has_manifest:
        raise ValueError("missing manifest.json in backup archive")

    for dest, data in to_write:
        atomic_write_bytes(dest, data)

    return {"ok": True, "restored": len(to_write), "path": str(src)}


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else ""
    try:
        if cmd == "export":
            print(json.dumps(export_backup(args[1] if len(args) > 1 else ""), ensure_ascii=False))
            return
        if cmd == "import":
            print(json.dumps(import_backup(args[1] if len(args) > 1 else ""), ensure_ascii=False))
            return
        raise ValueError("usage: backup.py export [path] | import <path>")
    except (ValueError, OSError, tarfile.TarError, json.JSONDecodeError) as error:
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False))
        sys.exit(1)


if __name__ == "__main__":
    main()
