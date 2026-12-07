#!/usr/bin/python3
import fcntl
import json
import os
from pathlib import Path
import struct
import subprocess

SETTINGS = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "quickshell/settings.json"
BITS_PER_LONG = struct.calcsize("P") * 8
ABS_MT_POSITION_X = 53
ABS_MT_POSITION_Y = 54
BTN_TOOL_FINGER = 325
INPUT_PROP_DIRECT = 1


def _parse_sysfs_mask(text):
    val = 0
    for word in text.strip().split():
        val = (val << BITS_PER_LONG) | int(word, 16)
    return val


def _has_bit(mask, bit):
    return bool((mask >> bit) & 1)


def find_touchpad_device(sys_input_root="/sys/class/input", dev_input_root="/dev/input"):
    override = os.environ.get("CAJLATLAND_TOUCHPAD_DEVICE", "").strip()
    if override:
        return override if os.access(override, os.R_OK) else None

    sys_dir = Path(sys_input_root)
    dev_dir = Path(dev_input_root)
    if not sys_dir.is_dir():
        return None

    for event_dir in sorted(sys_dir.glob("event*")):
        dev_sub = event_dir / "device"
        try:
            abs_raw = (dev_sub / "capabilities/abs").read_text(encoding="utf-8")
            key_raw = (dev_sub / "capabilities/key").read_text(encoding="utf-8")
        except OSError:
            continue
        try:
            prop_raw = (dev_sub / "properties").read_text(encoding="utf-8")
        except OSError:
            prop_raw = "0"
        try:
            name_raw = (dev_sub / "name").read_text(encoding="utf-8").strip().lower()
        except OSError:
            name_raw = ""

        abs_mask = _parse_sysfs_mask(abs_raw)
        key_mask = _parse_sysfs_mask(key_raw)
        prop_mask = _parse_sysfs_mask(prop_raw)

        if not (_has_bit(abs_mask, ABS_MT_POSITION_X) and _has_bit(abs_mask, ABS_MT_POSITION_Y)):
            continue
        if not _has_bit(key_mask, BTN_TOOL_FINGER):
            continue
        if _has_bit(prop_mask, INPUT_PROP_DIRECT) and "touchpad" not in name_raw and "trackpad" not in name_raw:
            continue

        candidate = str(dev_dir / event_dir.name)
        if os.access(candidate, os.R_OK):
            return candidate
    return None


def action(fingers, direction):
    try:
        value = json.loads(SETTINGS.read_text()).get("touchpadGestures", {}).get(f"{fingers}_{direction}", "default")
    except (OSError, ValueError):
        value = "default"
    if value == "default":
        return {(4, "up"): "volumeUp", (4, "down"): "volumeDown", (4, "tap"): "play"}.get((fingers, direction), "none")
    return value


def perform(value):
    commands = {
        "volumeUp": ["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "10%+"],
        "volumeDown": ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "10%-"],
        "play": ["playerctl", "play-pause"],
        "next": ["playerctl", "next"],
    }
    if value in commands:
        subprocess.run(commands[value], check=False)


def main():
    device = find_touchpad_device()
    if not device:
        return 0

    event_fmt = struct.Struct("@llHHi")
    try:
        with open(device, "rb", buffering=0) as pad:
            def resolution(axis):
                info = fcntl.ioctl(pad, 0x80184540 + axis, bytes(24))
                return max(1, struct.unpack("6i", info)[5])

            limits = [resolution(axis) * 3 for axis in (53, 54)]
            active, origin, coords = set(), {}, {}
            slot = peak = 0
            start = None
            moved = False
            four_down = False
            last_update = 0.0
            gesture_anchor = None
            gesture_count = 0

            while True:
                chunk = pad.read(event_fmt.size)
                if len(chunk) < event_fmt.size:
                    break
                seconds, micros, kind, code, value = event_fmt.unpack(chunk)
                now = seconds + micros / 1e6
                if kind == 3:
                    if code == 47:
                        slot = value
                    elif code == 57:
                        if value < 0:
                            active.discard(slot)
                        else:
                            active.add(slot)
                            origin.pop(slot, None)
                            if start is None:
                                start = now
                    elif code in (53, 54):
                        coords.setdefault(slot, [None, None])[code - 53] = value
                elif kind == 1 and code == 335:
                    four_down = bool(value)
                    if four_down:
                        peak = max(peak, 4)
                elif kind == 1 and value and code == 328:
                    peak = 5
                elif kind == 0 and code == 3:
                    return 0
                elif kind == 0 and code == 0:
                    peak = max(peak, len(active))
                    for finger in active:
                        pos = coords.get(finger, [None, None])
                        if None not in pos:
                            base = origin.setdefault(finger, tuple(pos))
                            moved |= any(abs(a - b) > limit for a, b, limit in zip(pos, base, limits))
                    if len(active) in (2, 3, 4) and all(None not in coords.get(i, [None]) for i in active):
                        count = len(active)
                        x, y = [sum(coords[i][axis] for i in active) / count / (limits[axis] / 3) for axis in (0, 1)]
                        if gesture_count != count or gesture_anchor is None:
                            gesture_anchor = (x, y)
                            gesture_count = count
                        dx, dy = x - gesture_anchor[0], y - gesture_anchor[1]
                        if max(abs(dx), abs(dy)) >= 8 and now - last_update >= 0.035:
                            direction = ("right" if dx > 0 else "left") if abs(dx) > abs(dy) else ("down" if dy > 0 else "up")
                            perform(action(count, direction))
                            gesture_anchor = (x, y)
                            last_update = now
                            moved = True
                    else:
                        gesture_anchor = None
                        gesture_count = 0
                    if not active and start is not None:
                        if peak in (2, 3, 4) and not moved and 0.025 <= now - start <= 0.38:
                            perform(action(peak, "tap"))
                        peak, start, moved = 0, None, False
    except OSError:
        return 0
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
