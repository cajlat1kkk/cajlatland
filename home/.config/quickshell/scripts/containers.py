#!/usr/bin/env python3
"""Inspect and control local Docker or Podman containers for Cajlatland."""

import json
import os
import shutil
import subprocess
import sys

TIMEOUT = 5


def detect_runtime():
    """Return ('docker'|'podman', True) when a working runtime binary exists."""
    forced = os.environ.get("CAJLATLAND_CONTAINER_RUNTIME", "").strip().lower()
    candidates = [forced] if forced in ("docker", "podman") else ["docker", "podman"]
    found = [name for name in candidates if shutil.which(name)]
    if not found:
        return "", False
    for name in found:
        try:
            probe = subprocess.run([name, "info"], capture_output=True, text=True, timeout=TIMEOUT)
            if probe.returncode == 0:
                return name, True
        except (OSError, subprocess.SubprocessError):
            continue
    return found[0], False


def parse_ps_lines(raw):
    containers = []
    for line in raw.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if isinstance(row, list):
            for entry in row:
                containers.append(normalise_container(entry))
            continue
        if isinstance(row, dict):
            containers.append(normalise_container(row))
    return containers


def normalise_container(entry):
    names = entry.get("Names") or entry.get("Name") or ""
    if isinstance(names, list):
        name = str(names[0]) if names else ""
    else:
        name = str(names)
    name = name.lstrip("/")
    cid = str(entry.get("ID") or entry.get("Id") or "")[:12]
    state = str(entry.get("State") or "").lower()
    status = str(entry.get("Status") or state)
    ports = entry.get("Ports") or ""
    if isinstance(ports, list):
        ports = ", ".join(
            f"{p.get('host_port', '')}->{p.get('container_port', '')}"
            for p in ports if isinstance(p, dict)
        )
    image = str(entry.get("Image") or "")
    running = state == "running" or status.lower().startswith("up ")
    return {
        "id": cid or name,
        "name": name or cid,
        "image": image,
        "state": state or ("running" if running else "exited"),
        "status": status,
        "ports": str(ports),
        "running": running,
    }


def list_containers():
    runtime, ready = detect_runtime()
    if not runtime:
        return {"runtime": "", "available": False, "containers": [], "error": ""}
    try:
        proc = subprocess.run(
            [runtime, "ps", "-a", "--format", "{{json .}}"],
            capture_output=True,
            text=True,
            timeout=TIMEOUT,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"runtime": runtime, "available": False, "containers": [], "error": str(error)}

    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip().splitlines()
        return {
            "runtime": runtime,
            "available": False,
            "containers": [],
            "error": detail[-1] if detail else "daemon unavailable",
        }
    containers = parse_ps_lines(proc.stdout)
    containers.sort(key=lambda c: (not c["running"], c["name"].lower()))
    return {
        "runtime": runtime,
        "available": True if ready or containers else True,
        "containers": containers,
        "error": "",
    }


def run_action(action, cid):
    if action not in ("start", "stop", "restart") or not cid:
        return {"ok": False, "error": "invalid container action"}
    runtime, _ = detect_runtime()
    if not runtime:
        return {"ok": False, "error": "no container runtime found"}
    try:
        proc = subprocess.run(
            [runtime, action, "--", cid],
            capture_output=True,
            text=True,
            timeout=20,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"ok": False, "error": str(error)}
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip().splitlines()
        return {"ok": False, "error": detail[-1] if detail else f"{action} failed"}
    payload = list_containers()
    payload["ok"] = True
    return payload


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "list"
    if cmd == "list":
        print(json.dumps(list_containers(), ensure_ascii=False))
        return
    if cmd in ("start", "stop", "restart") and len(args) >= 2:
        result = run_action(cmd, args[1])
        print(json.dumps(result, ensure_ascii=False))
        sys.exit(0 if result.get("ok") else 1)
    print(json.dumps({"ok": False, "error": "usage: containers.py list | start|stop|restart <id>"}))
    sys.exit(1)


if __name__ == "__main__":
    main()
