#!/usr/bin/env python3
"""KDE Connect integration for the Phone island panel."""

import json
import re
import shutil
import subprocess
import sys


def run(*args, timeout=4):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=False)
    except (OSError, subprocess.SubprocessError):
        return None


def list_devices():
    if not shutil.which("kdeconnect-cli"):
        return {"available": False, "devices": []}
    res = run("kdeconnect-cli", "-l")
    if res is None:
        return {"available": False, "devices": []}
    devices = []
    # Example line: "- Pixel 8: abc123def456 (paired and reachable)"
    for line in (res.stdout or "").splitlines():
        m = re.match(r"^-\s+(.+?):\s+([A-Za-z0-9_-]+)\s+\((.+)\)\s*$", line.strip())
        if not m:
            continue
        name, dev_id, status_txt = m.group(1).strip(), m.group(2).strip(), m.group(3).lower()
        paired = "paired" in status_txt
        reachable = "reachable" in status_txt
        if not paired:
            continue
        charge = -1
        charging = False
        if reachable and shutil.which("qdbus6"):
            c_res = run("qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{dev_id}/battery",
                        "org.kde.kdeconnect.device.battery.charge", timeout=2)
            ch_res = run("qdbus6", "org.kde.kdeconnect", f"/modules/kdeconnect/devices/{dev_id}/battery",
                         "org.kde.kdeconnect.device.battery.isCharging", timeout=2)
            if c_res and c_res.returncode == 0:
                try:
                    charge = int(c_res.stdout.strip())
                except ValueError:
                    pass
            if ch_res and ch_res.returncode == 0:
                charging = ch_res.stdout.strip().lower() == "true"
        devices.append({
            "id": dev_id,
            "name": name,
            "reachable": reachable,
            "charge": charge,
            "charging": charging,
        })
    return {"available": True, "devices": devices}


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else "list"
    if action == "list":
        print(json.dumps(list_devices(), ensure_ascii=False))
        return
    if not shutil.which("kdeconnect-cli"):
        print(json.dumps({"ok": False, "error": "kdeconnect-cli not installed"}))
        return
    if action == "ring" and len(sys.argv) >= 3:
        res = run("kdeconnect-cli", "-d", sys.argv[2], "--ring")
        print(json.dumps({"ok": bool(res and res.returncode == 0)}))
    elif action == "ping" and len(sys.argv) >= 3:
        msg = sys.argv[3] if len(sys.argv) >= 4 else "Cajlatland"
        res = run("kdeconnect-cli", "-d", sys.argv[2], "--ping-msg", msg)
        print(json.dumps({"ok": bool(res and res.returncode == 0)}))
    elif action == "clipboard" and len(sys.argv) >= 3:
        clip = run("wl-paste", "--no-newline", timeout=2)
        text = clip.stdout if clip and clip.returncode == 0 else ""
        if not text:
            print(json.dumps({"ok": False, "error": "empty clipboard"}))
            return
        res = run("kdeconnect-cli", "-d", sys.argv[2], "--send-clipboard", text)
        print(json.dumps({"ok": bool(res and res.returncode == 0)}))
    elif action == "share" and len(sys.argv) >= 4:
        res = run("kdeconnect-cli", "-d", sys.argv[2], "--share", sys.argv[3])
        print(json.dumps({"ok": bool(res and res.returncode == 0)}))
    else:
        print(json.dumps({"ok": False, "error": "unknown action"}))


if __name__ == "__main__":
    main()
