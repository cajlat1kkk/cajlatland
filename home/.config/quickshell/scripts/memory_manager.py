#!/usr/bin/env python3
"""Inspect user-space memory usage and trim shell thumbnail caches."""

import ctypes
import json
import os
from pathlib import Path
import sys
import time


def read_meminfo():
    info = {}
    try:
        for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
            if ":" not in line:
                continue
            key, rest = line.split(":", 1)
            parts = rest.strip().split()
            if parts and parts[0].isdigit():
                info[key] = int(parts[0]) * 1024
    except OSError:
        pass
    total = info.get("MemTotal", 0)
    avail = info.get("MemAvailable", info.get("MemFree", 0))
    return {
        "total": total,
        "available": avail,
        "used": max(0, total - avail),
        "swapTotal": info.get("SwapTotal", 0),
        "swapUsed": max(0, info.get("SwapTotal", 0) - info.get("SwapFree", 0)),
    }


def read_user_processes():
    uid = os.getuid()
    procs = []
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        try:
            st = entry.stat()
            if st.st_uid != uid:
                continue
            status_text = (entry / "status").read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        name = ""
        rss_kb = 0
        ppid = 0
        for line in status_text.splitlines():
            if line.startswith("Name:"):
                name = line.split(":", 1)[1].strip()
            elif line.startswith("VmRSS:"):
                parts = line.split()
                if len(parts) >= 2 and parts[1].isdigit():
                    rss_kb = int(parts[1])
            elif line.startswith("PPid:"):
                parts = line.split()
                if len(parts) >= 2 and parts[1].isdigit():
                    ppid = int(parts[1])
        if rss_kb > 0 and name:
            procs.append((int(entry.name), ppid, name, rss_kb * 1024))
    return procs


def status():
    procs = read_user_processes()
    shell_pids = {pid for pid, _, name, _ in procs if name in ("qs", "quickshell")}
    shell_rss = sum(rss for pid, _, _, rss in procs if pid in shell_pids)
    helpers_rss = sum(rss for pid, ppid, _, rss in procs if ppid in shell_pids and pid not in shell_pids)
    core_rss = sum(rss for _, _, name, rss in procs if name == "cajlatland-core")

    grouped = {}
    for pid, _, name, rss in procs:
        if name in ("Isolated Web Co", "Web Content", "WebExtensions", "Privileged Cont", "RDD Process"):
            label = "firefox"
        else:
            label = name
        bucket = grouped.setdefault(label, {"name": label, "rssBytes": 0, "count": 0})
        bucket["rssBytes"] += rss
        bucket["count"] += 1

    top = sorted(grouped.values(), key=lambda item: item["rssBytes"], reverse=True)[:6]
    return {
        "memory": read_meminfo(),
        "shellRss": shell_rss,
        "helpersRss": helpers_rss,
        "coreRss": core_rss,
        "top": top,
    }


def trim():
    removed = 0
    freed = 0
    cache_home = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
    cutoff = time.time() - 86400
    for folder in (cache_home / "cajlatland-core/thumbnails", cache_home / "quickshell/tmp"):
        if not folder.is_dir():
            continue
        for item in folder.rglob("*"):
            if not item.is_file():
                continue
            try:
                st = item.stat()
                if st.st_mtime < cutoff:
                    freed += st.st_size
                    item.unlink(missing_ok=True)
                    removed += 1
            except OSError:
                pass
    try:
        ctypes.CDLL("libc.so.6").malloc_trim(0)
    except Exception:
        pass
    report = status()
    report["trimmedFiles"] = removed
    report["freedBytes"] = freed
    return report


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    print(json.dumps(trim() if cmd == "trim" else status()))
