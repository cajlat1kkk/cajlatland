#!/usr/bin/env python3
# ╭──────────────────────────────────────────────────────────────────────────╮
# │                                                                          │
# │   A N T I G R A V I T Y   U S A G E                                      │
# │   the plan's limits from `agy usage --json`                              │
# │                                                                          │
# ╰──────────────────────────────────────────────────────────────────────────╯

"""Print, as one JSON line, the current Antigravity quota limits.

Usage: antigravity_usage.py [--refresh]

Runs `agy usage --json` and caches the parsed result in
`$XDG_STATE_HOME/quickshell/antigravity-usage.json` for 3 minutes so the bar
stays responsive and battery-friendly.
"""

import calendar
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path(os.path.expanduser("~"))
STATE = Path(
    os.environ.get("XDG_STATE_HOME") or (HOME / ".local" / "state")
) / "quickshell"
CACHE = STATE / "antigravity-usage.json"
CACHE_FRESH = 300
CMD_TIMEOUT = 25


def fail():
    print(json.dumps({"available": False}))
    sys.exit(0)


def find_agy():
    for candidate in (
        shutil.which("agy"),
        str(HOME / ".local" / "bin" / "agy"),
        str(HOME / ".gemini" / "antigravity" / "bin" / "agy"),
    ):
        if candidate and os.access(candidate, os.X_OK):
            return candidate
    return None


def parse_timestamp(text):
    if not text or not isinstance(text, str):
        return 0
    try:
        return calendar.timegm(time.strptime(text[:19], "%Y-%m-%dT%H:%M:%S"))
    except (TypeError, ValueError):
        return 0


def short_group(name):
    low = (name or "").lower()
    if "gemini" in low:
        return "Gemini"
    if "claude" in low or "gpt" in low:
        return "Claude/GPT"
    return (name or "").strip()


def window_meta(bucket):
    win = (bucket.get("window") or "").lower()
    if win == "5h":
        return "5h", 300
    if win == "weekly":
        return "Week", 10080
    if win == "daily":
        return "Day", 1440
    if win == "monthly":
        return "Month", 43200
    return (bucket.get("name") or win or "Limit"), 300


def load_cache():
    try:
        data = json.loads(CACHE.read_text())
        if isinstance(data, dict) and data.get("available") is True:
            return data
    except (OSError, ValueError):
        pass
    return None


def save_cache(report):
    try:
        STATE.mkdir(parents=True, exist_ok=True)
        CACHE.write_text(json.dumps(report))
    except OSError:
        pass


def fetch(agy_bin):
    try:
        result = subprocess.run(
            [agy_bin, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=CMD_TIMEOUT,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if result.returncode != 0:
        return None

    # Parse JSON from stdout (skip any non-JSON prefix if present).
    raw = result.stdout.strip()
    start = raw.find("{")
    if start < 0:
        return None
    try:
        payload = json.loads(raw[start:])
    except ValueError:
        return None

    data = (payload.get("command") or {}).get("data") or {}
    groups = data.get("groups")
    if not isinstance(groups, list):
        return None

    limits = []
    for group in groups:
        if not isinstance(group, dict):
            continue
        gname = short_group(group.get("name"))
        buckets = group.get("buckets") or []
        for bucket in buckets:
            if not isinstance(bucket, dict):
                continue
            rem = bucket.get("remaining_fraction")
            if not isinstance(rem, (int, float)):
                continue
            rem = max(0.0, min(1.0, float(rem)))
            used = round(1.0 - rem, 4)
            wlabel, minutes = window_meta(bucket)
            resets = parse_timestamp(bucket.get("reset_time"))
            label = f"{gname} · {wlabel}" if gname else wlabel
            limits.append({
                "name": label,
                "minutes": minutes,
                "used": used,
                "resets": int(resets),
            })

    if not limits:
        return None

    # Put shorter windows first, with Gemini before Claude/GPT.
    limits.sort(key=lambda item: (item["minutes"], 0 if "Gemini" in item["name"] else 1, item["name"]))
    return {
        "available": True,
        "plan": "Quota",
        "observed": int(time.time()),
        "limits": limits,
    }


def main():
    force = "--refresh" in sys.argv[1:]
    agy_bin = find_agy()
    if not agy_bin:
        fail()

    now = time.time()
    cached = load_cache()
    if not force and cached and now - cached.get("observed", 0) < CACHE_FRESH:
        print(json.dumps(cached))
        return

    report = fetch(agy_bin)
    if report is not None:
        save_cache(report)
        print(json.dumps(report))
        return

    if cached is not None:
        print(json.dumps(cached))
        return

    fail()


if __name__ == "__main__":
    main()
