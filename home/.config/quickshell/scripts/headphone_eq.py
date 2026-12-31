#!/usr/bin/env python3
"""Live PipeWire 6-band parametric equalizer controller for Cajlatland."""

import json
import os
import subprocess
import sys
import time

STATE_PATH = os.path.expanduser("~/.local/state/quickshell/headphone-eq.json")
EQ_INPUT_NODE = "effect_input.headphone_eq"
EQ_OUTPUT_NODE = "effect_output.headphone_eq"
SERVICE_NAME = "headphone-eq.service"

DEFAULT_STATE = {
    "enabled": False,
    "preset": "flat",
    "bands": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    "hardware_sink": "",
}


def load_state():
    try:
        with open(STATE_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            merged = dict(DEFAULT_STATE)
            merged.update(data)
            bands = merged.get("bands")
            if not isinstance(bands, list) or len(bands) != 6:
                merged["bands"] = [0.0] * 6
            else:
                merged["bands"] = [max(-12.0, min(12.0, float(v))) for v in bands]
            return merged
    except Exception:
        pass
    return dict(DEFAULT_STATE)


def save_state(state):
    os.makedirs(os.path.dirname(STATE_PATH), exist_ok=True)
    tmp = STATE_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, STATE_PATH)


def run_cmd(cmd, timeout=4):
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except Exception as e:
        return 1, "", str(e)


def find_eq_nodes():
    rc, out, _ = run_cmd(["pw-dump"], timeout=5)
    if rc != 0 or not out:
        return None, None
    try:
        objs = json.loads(out)
    except Exception:
        return None, None

    input_id = None
    output_id = None
    for obj in objs:
        if obj.get("type") != "PipeWire:Interface:Node":
            continue
        props = (obj.get("info") or {}).get("props") or {}
        name = props.get("node.name", "")
        if name == EQ_INPUT_NODE:
            input_id = obj.get("id")
        elif name == EQ_OUTPUT_NODE:
            output_id = obj.get("id")
    return input_id, output_id


def ensure_service_running():
    input_id, output_id = find_eq_nodes()
    if input_id is not None:
        return input_id, output_id
    run_cmd(["systemctl", "--user", "start", SERVICE_NAME], timeout=5)
    for _ in range(12):
        time.sleep(0.15)
        input_id, output_id = find_eq_nodes()
        if input_id is not None:
            return input_id, output_id
    return None, None


def get_default_sink():
    rc, out, _ = run_cmd(["pactl", "get-default-sink"])
    return out if rc == 0 else ""


def find_best_hardware_sink(saved_sink=""):
    rc, out, _ = run_cmd(["pactl", "-f", "json", "list", "sinks"])
    if rc != 0 or not out:
        return saved_sink
    try:
        sinks = json.loads(out)
    except Exception:
        return saved_sink
    names = [s.get("name", "") for s in sinks if s.get("name") and s.get("name") != EQ_INPUT_NODE]
    # Prefer connected Bluetooth headphones first
    for n in names:
        if n.startswith("bluez_output."):
            return n
    if saved_sink and saved_sink in names:
        return saved_sink
    for n in names:
        if "analog-stereo" in n:
            return n
    return names[0] if names else ""


def move_streams(target_sink, exclude_node_names=()):
    rc, out, _ = run_cmd(["pactl", "-f", "json", "list", "sink-inputs"])
    if rc != 0 or not out:
        return
    try:
        inputs = json.loads(out)
    except Exception:
        return
    for inp in inputs:
        props = inp.get("properties") or {}
        node_name = props.get("node.name", "")
        if node_name in exclude_node_names or node_name == EQ_OUTPUT_NODE:
            continue
        idx = inp.get("index")
        if idx is not None:
            run_cmd(["pactl", "move-sink-input", str(idx), target_sink])


def route_eq_output_to(hw_sink):
    if not hw_sink:
        return
    rc, out, _ = run_cmd(["pactl", "-f", "json", "list", "sink-inputs"])
    if rc != 0 or not out:
        return
    try:
        inputs = json.loads(out)
    except Exception:
        return
    for inp in inputs:
        props = inp.get("properties") or {}
        if props.get("node.name") == EQ_OUTPUT_NODE:
            idx = inp.get("index")
            if idx is not None:
                run_cmd(["pactl", "move-sink-input", str(idx), hw_sink])


def apply_gains(node_id, bands):
    if node_id is None:
        return False
    parts = []
    for i, g in enumerate(bands, start=1):
        parts.append(f'"eq_band_{i}:Gain" {g:.2f}')
    param_str = "{ params = [ " + " ".join(parts) + " ] }"
    rc, _, _ = run_cmd(["pw-cli", "s", str(node_id), "Props", param_str])
    return rc == 0


def cmd_status():
    state = load_state()
    input_id, output_id = find_eq_nodes()
    default_sink = get_default_sink()
    hw_sink = find_best_hardware_sink(state.get("hardware_sink", ""))
    effective_enabled = bool(state.get("enabled")) and (input_id is not None) and (default_sink == EQ_INPUT_NODE)
    print(json.dumps({
        "ok": True,
        "running": input_id is not None,
        "enabled": effective_enabled,
        "preset": state.get("preset", "flat"),
        "bands": state.get("bands", [0.0] * 6),
        "defaultSink": default_sink,
        "hardwareSink": hw_sink,
        "inputId": input_id,
        "outputId": output_id,
    }))


def cmd_apply(args):
    if len(args) < 8:
        print(json.dumps({"ok": False, "error": "usage: apply <0|1> <preset> <g1> <g2> <g3> <g4> <g5> <g6>"}))
        sys.exit(1)

    enabled = args[0] in ("1", "true", "on", "yes")
    preset = args[1]
    try:
        bands = [max(-12.0, min(12.0, float(x))) for x in args[2:8]]
    except ValueError:
        print(json.dumps({"ok": False, "error": "invalid gain value"}))
        sys.exit(1)

    state = load_state()
    cur_default = get_default_sink()
    if cur_default and cur_default != EQ_INPUT_NODE:
        state["hardware_sink"] = cur_default
    hw_sink = find_best_hardware_sink(state.get("hardware_sink", ""))
    state["hardware_sink"] = hw_sink
    state["enabled"] = enabled
    state["preset"] = preset
    state["bands"] = bands
    save_state(state)

    if enabled:
        input_id, output_id = ensure_service_running()
        if input_id is None:
            print(json.dumps({"ok": False, "error": "failed to start PipeWire EQ node"}))
            sys.exit(1)
        # Apply biquad gains to the filter-chain input node (and output node fallback if needed)
        ok_gains = apply_gains(input_id, bands)
        if not ok_gains and output_id is not None:
            ok_gains = apply_gains(output_id, bands)
        # Ensure EQ output goes directly to headphones / hardware sink, never loops back
        if hw_sink:
            route_eq_output_to(hw_sink)
        run_cmd(["pactl", "set-default-sink", EQ_INPUT_NODE])
        move_streams(EQ_INPUT_NODE)
        print(json.dumps({
            "ok": True,
            "running": True,
            "enabled": True,
            "gainsApplied": ok_gains,
            "preset": preset,
            "bands": bands,
            "hardwareSink": hw_sink,
        }))
    else:
        input_id, output_id = find_eq_nodes()
        if input_id is not None:
            apply_gains(input_id, [0.0] * 6)
        if hw_sink:
            run_cmd(["pactl", "set-default-sink", hw_sink])
            move_streams(hw_sink)
        print(json.dumps({
            "ok": True,
            "running": input_id is not None,
            "enabled": False,
            "preset": preset,
            "bands": bands,
            "hardwareSink": hw_sink,
        }))


def cmd_restore():
    state = load_state()
    if state.get("enabled"):
        b = state.get("bands", [0.0] * 6)
        cmd_apply(["1", state.get("preset", "flat")] + [str(v) for v in b])
    else:
        cmd_status()


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "status"
    if cmd == "status":
        cmd_status()
    elif cmd == "restore":
        cmd_restore()
    elif cmd == "apply":
        cmd_apply(args[1:])
    else:
        print(json.dumps({"ok": False, "error": f"unknown command: {cmd}"}))
        sys.exit(1)


if __name__ == "__main__":
    main()
