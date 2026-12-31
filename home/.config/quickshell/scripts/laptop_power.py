#!/usr/bin/env python3
"""Read universal Linux and optional Thunderobot power/cooling sensors.

Never wakes a suspended discrete GPU: only reads runtime_status and cached
hwmon inputs when safe.
"""

import json
from pathlib import Path

THUNDEROBOT = Path("/sys/devices/thunderobot_power")
STARTUP_PROFILE = Path("/etc/thunderobot-power/startup-profile")
HW_MONITORS = Path("/sys/class/hwmon")
POWER_SUPPLY = Path("/sys/class/power_supply")
PCI_DEVICES = Path("/sys/bus/pci/devices")


def read_text(path):
    try:
        return path.read_text().strip()
    except OSError:
        return None


def read_number(path):
    text = read_text(path)
    try:
        return int(text)
    except (TypeError, ValueError):
        return None


def read_temperature(path):
    millidegrees = read_number(path)
    if millidegrees is None or millidegrees <= 0 or millidegrees > 150000:
        return None
    return round(millidegrees / 1000)


def find_battery():
    best = None
    for entry in sorted(POWER_SUPPLY.glob("BAT*")):
        if (entry / "capacity").is_file():
            best = entry
            break
    if best is None:
        return {"present": False, "percent": None, "status": None, "watts": None}
    power = read_number(best / "power_now")
    if power is None:
        current = read_number(best / "current_now")
        voltage = read_number(best / "voltage_now")
        if current is not None and voltage is not None:
            power = current * voltage / 1_000_000
    return {
        "present": True,
        "percent": read_number(best / "capacity"),
        "status": read_text(best / "status"),
        "watts": None if power is None else round(abs(power) / 1_000_000, 2),
    }


def discrete_gpu_sleeping():
    for dev in PCI_DEVICES.glob("*"):
        cls = read_text(dev / "class") or ""
        if not (cls.startswith("0x0300") or cls.startswith("0x0302")):
            continue
        vendor = (read_text(dev / "vendor") or "").lower()
        if vendor == "0x10de":  # NVIDIA dGPU
            return read_text(dev / "power/runtime_status") == "suspended"
    return False


def scan_hwmon():
    cpu_temp = None
    ssd_temps = []
    gpu_temp = None
    fans = []
    for monitor in sorted(HW_MONITORS.glob("hwmon*")):
        name = (read_text(monitor / "name") or "").lower()
        if name == "nvme":
            temp = read_temperature(monitor / "temp1_input")
            if temp is not None:
                ssd_temps.append(temp)
        elif name in ("coretemp", "k10temp", "zenpower", "cpu_thermal") and cpu_temp is None:
            cpu_temp = read_temperature(monitor / "temp1_input")
        elif name in ("amdgpu", "nouveau", "nvidia") and gpu_temp is None:
            gpu_temp = read_temperature(monitor / "temp1_input")
        for fan_path in sorted(monitor.glob("fan*_input")):
            rpm = read_number(fan_path)
            if rpm is not None and len(fans) < 2:
                fans.append(rpm)
    if cpu_temp is None:
        for monitor in sorted(HW_MONITORS.glob("hwmon*")):
            if (read_text(monitor / "name") or "").lower() == "acpitz":
                cpu_temp = read_temperature(monitor / "temp1_input")
                if cpu_temp is not None:
                    break
    return cpu_temp, gpu_temp, max(ssd_temps, default=None), fans


def snapshot():
    cpu_temp, gpu_temp, ssd_temp, fans = scan_hwmon()
    gpu_sleeping = discrete_gpu_sleeping()
    thunderobot = THUNDEROBOT.is_dir()

    profile = None
    startup = None
    if thunderobot:
        monitor = next((THUNDEROBOT / "hwmon").glob("hwmon*"), None)
        raw_startup = read_text(STARTUP_PROFILE)
        profile = read_text(THUNDEROBOT / "profile")
        startup = raw_startup if raw_startup in ("0", "1", "2") else "firmware"
        if monitor is not None:
            tb_fans = [read_number(monitor / f"fan{index}_input") for index in (1, 2)]
            if any(v is not None for v in tb_fans):
                fans = tb_fans
            tb_cpu = read_temperature(monitor / "temp1_input")
            tb_gpu = read_temperature(monitor / "temp2_input")
            if tb_cpu is not None:
                cpu_temp = tb_cpu
            if tb_gpu is not None:
                gpu_temp = tb_gpu

    has_any = (
        thunderobot
        or cpu_temp is not None
        or gpu_temp is not None
        or ssd_temp is not None
        or len(fans) > 0
        or find_battery().get("present") is True
    )
    return {
        "available": has_any,
        "thunderobot": thunderobot,
        "profile": profile,
        "startup": startup,
        "fans": fans,
        "cpu": cpu_temp,
        "gpu": gpu_temp,
        "gpuSleeping": gpu_sleeping,
        "ssd": ssd_temp,
        "battery": find_battery(),
    }


if __name__ == "__main__":
    print(json.dumps(snapshot()))
