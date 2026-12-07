#!/usr/bin/env python3

# ╭──────────────────────────────────────────────────────────────────────────╮
# │                                                                          │
# │   S Y S T E M                                                            │
# │   live system state · brightness, audio, radios                          │
# │                                                                          │
# │   github.com/cajlat1kkk/cajlatland                                       │
# │                                                                          │
# ╰──────────────────────────────────────────────────────────────────────────╯

"""Read and toggle the radios, and read the power profile.

Only what nothing else can push: NetworkManager and bluez have no interface
the shell can subscribe to, so they are polled while a panel is open. The
power profile is read here only to tell whether power-profiles-daemon
answers; the shell follows and sets it over D-Bus. Volume, brightness and
battery are pushed by Pipewire, sysfs and UPower and are handled in QML, not
here.

Missing tools degrade to `None`, which the UI renders as an unavailable
control instead of failing.
"""

import glob
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

def run(*command):
    """Run a command and return its stdout, or None if it is unavailable."""
    if not shutil.which(command[0]):
        return None
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return None
    if result.returncode != 0:
        return None
    return result.stdout.strip()


def wifi():
    output = run("nmcli", "radio", "wifi")
    return None if output is None else output == "enabled"


def bluetooth():
    output = run("bluetoothctl", "show")
    if output is None:
        return None
    return "Powered: yes" in output


def power_profile():
    return run("powerprofilesctl", "get")


def _sysfs_root():
    if os.geteuid() != 0:
        custom = os.environ.get("CAJLATLAND_SYSFS_ROOT", "").strip()
        if custom:
            return Path(custom)
    return Path("/sys")


def battery_limit():
    root = _sysfs_root()
    for pattern in (
        "class/power_supply/BAT*/charge_control_end_threshold",
        "class/power_supply/BAT*/charge_stop_threshold",
        "class/power_supply/BATT/charge_control_end_threshold",
        "class/power_supply/macsmc-battery/charge_control_end_threshold",
        "devices/platform/lg-laptop/battery_care_limit",
    ):
        matches = sorted(glob.glob(str(root / pattern)))
        if matches:
            try:
                return {"supported": True, "limit": int(Path(matches[0]).read_text(encoding="utf-8").strip())}
            except (OSError, ValueError):
                pass
    for node in (
        root / "bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode",
        root / "devices/platform/samsung/battery_life_extender",
    ):
        if node.exists():
            try:
                val = int(node.read_text(encoding="utf-8").strip())
                return {"supported": True, "limit": 80 if val else 100}
            except (OSError, ValueError):
                pass
    return {"supported": False, "limit": 100}


def set_battery_limit(raw_value):
    try:
        limit = int(raw_value)
    except ValueError:
        return False
    if limit not in (80, 100):
        return False
    helper = "/usr/lib/cajlatland/battery-limit"
    if not os.path.exists(helper) or not shutil.which("pkexec"):
        return False
    try:
        res = subprocess.run(["pkexec", helper, "set", str(limit)], capture_output=True, text=True, timeout=30)
        return res.returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def status():
    return {
        "wifi": wifi(),
        "bluetooth": bluetooth(),
        "powerProfile": power_profile(),
        "batteryLimit": battery_limit(),
    }


def toggle(target):
    """Flip a boolean control, based on its current state."""
    if target == "wifi":
        state = wifi()
        if state is None:
            return False
        return run("nmcli", "radio", "wifi", "off" if state else "on") is not None

    if target == "bluetooth":
        state = bluetooth()
        if state is None:
            return False
        return run("bluetoothctl", "power", "off" if state else "on") is not None

    sys.stderr.write(f"Unknown toggle target: {target}\n")
    return False


def main():
    if len(sys.argv) < 2:
        sys.stderr.write("Usage: system.py status | toggle <wifi|bluetooth> | battery-limit <80|100>\n")
        sys.exit(1)

    action = sys.argv[1]
    if action == "status":
        print(json.dumps(status()))
    elif action == "toggle" and len(sys.argv) >= 3:
        toggle(sys.argv[2])
        print(json.dumps(status()))
    elif action == "battery-limit" and len(sys.argv) >= 3:
        ok = set_battery_limit(sys.argv[2])
        payload = status()
        payload["batteryLimitOk"] = ok
        print(json.dumps(payload))
    else:
        sys.stderr.write(f"Unknown action: {action}\n")
        sys.exit(1)


if __name__ == "__main__":
    main()
