#!/usr/bin/env python3
"""Read and switch PipeWire Bluetooth audio profiles (A2DP vs HFP/HSP)."""

import json
import re
import shutil
import subprocess
import sys

TIMEOUT = 5


def normalize_mac(raw):
    text = str(raw or "").upper().replace("_", ":").replace("-", ":")
    match = re.search(r"([0-9A-F]{2}(?::[0-9A-F]{2}){5})", text)
    return match.group(1) if match else ""


def classify_profiles(profiles_dict):
    a2dp_candidates = [
        "a2dp-sink-ldac",
        "a2dp-sink-aptx_hd",
        "a2dp-sink-aptx",
        "a2dp-sink-aac",
        "a2dp-sink-sbc_xq",
        "a2dp-sink",
    ]
    headset_candidates = [
        "headset-head-unit-msbc",
        "headset-head-unit-cvsd",
        "headset-head-unit",
        "handsfree_head_unit",
    ]

    a2dp = ""
    headset = ""
    for name in a2dp_candidates:
        info = profiles_dict.get(name)
        if info and info.get("available", "yes") != "no":
            a2dp = name
            break
    if not a2dp:
        for name, info in profiles_dict.items():
            if name.startswith("a2dp") and info.get("available", "yes") != "no":
                a2dp = name
                break

    for name in headset_candidates:
        info = profiles_dict.get(name)
        if info and info.get("available", "yes") != "no":
            headset = name
            break
    if not headset:
        for name, info in profiles_dict.items():
            if (name.startswith("headset") or name.startswith("handsfree")) and info.get("available", "yes") != "no":
                headset = name
                break
    return a2dp, headset


def list_cards():
    if not shutil.which("pactl"):
        return {}
    try:
        proc = subprocess.run(["pactl", "-f", "json", "list", "cards"], capture_output=True, text=True, timeout=TIMEOUT)
    except (OSError, subprocess.SubprocessError):
        return {}
    if proc.returncode != 0:
        return {}
    try:
        cards = json.loads(proc.stdout)
    except ValueError:
        return {}

    result = {}
    for card in cards:
        if not isinstance(card, dict):
            continue
        card_name = str(card.get("name") or "")
        if "bluez_card" not in card_name:
            continue
        mac = normalize_mac(card.get("properties", {}).get("device.string") or card_name)
        if not mac:
            continue
        profiles = card.get("profiles") or {}
        if not isinstance(profiles, dict):
            continue
        active = str(card.get("active_profile") or "")
        a2dp, headset = classify_profiles(profiles)
        mode = "a2dp" if active.startswith("a2dp") else ("headset" if (active.startswith("headset") or active.startswith("handsfree")) else "other")
        result[mac] = {
            "card": card_name,
            "active": active,
            "mode": mode,
            "a2dp": a2dp,
            "headset": headset,
        }
    return result


def set_profile(card_name, profile_name):
    if not card_name or not profile_name or not shutil.which("pactl"):
        return False
    try:
        proc = subprocess.run(
            ["pactl", "set-card-profile", card_name, profile_name],
            capture_output=True,
            text=True,
            timeout=TIMEOUT,
        )
        return proc.returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "list"
    if cmd == "list":
        print(json.dumps({"cards": list_cards()}))
        return
    if cmd == "set" and len(args) >= 3:
        ok = set_profile(args[1], args[2])
        print(json.dumps({"ok": ok, "cards": list_cards()}))
        sys.exit(0 if ok else 1)
    sys.stderr.write("usage: bluetooth_audio.py list | set <card> <profile>\n")
    sys.exit(1)


if __name__ == "__main__":
    main()
