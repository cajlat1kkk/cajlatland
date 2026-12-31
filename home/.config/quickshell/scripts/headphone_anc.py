#!/usr/bin/env python3
"""Bluetooth Active Noise Cancellation (ANC) & telemetry controller for Linux.

Supports real hardware ANC switching over native Linux Bluetooth sockets:
- Yandex Drops (Яндекс Дропс): BR/EDR ATT/GATT (L2CAP PSM 0x001F, Protobuf on 0x000d/0x000a)
  -> Supports real ANC (anc / off / transparency / adaptive) + exact L / R / Case battery %
- Apple AirPods Pro / AirPods Max: L2CAP Apple Accessory Protocol (PSM 0x1001)
- Sony WF-1000XM3 / WF-1000XM4 / WF-1000XM5: RFCOMM Sony MDR protocol (v1/v2)
"""

import fcntl
import json
import os
import select
import socket
import struct
import sys
import time

LOCK_PATH = "/tmp/cajlatland-headphone-anc.lock"

# ── YANDEX DROPS (GATT over BR/EDR L2CAP PSM 0x001F, Protobuf) ──────────────
ATT_PSM = 0x001F
YANDEX_TX_HANDLE = 0x000D
YANDEX_CCCD_HANDLE = 0x000B
YANDEX_GET_STATE = bytes.fromhex("0012021001")

# Yandex Drops ANC enum (Capabilities field 2 reports [1, 2, 3, 4]):
# 1 = Off, 2 = Transparency, 3 = ANC, 4 = Adaptive
YANDEX_MODE_TO_ID = {
    "off": 1,
    "transparency": 2,
    "anc": 3,
    "adaptive": 4,
}
YANDEX_ID_TO_MODE = {v: k for k, v in YANDEX_MODE_TO_ID.items()}

# ── APPLE AIRPODS (L2CAP AAP PSM 0x1001) ────────────────────────────────────
AAP_PSM = 0x1001
AAP_HANDSHAKE = bytes.fromhex("00000400010002000000000000000000")
AAP_SET_FEATURES = bytes.fromhex("040004004d00ff00000000000000")
AAP_NOTIFY = bytes.fromhex("040004000f00ffffffff")
AAP_MODES = {
    "off": bytes.fromhex("0400040009000d01000000"),
    "anc": bytes.fromhex("0400040009000d02000000"),
    "transparency": bytes.fromhex("0400040009000d03000000"),
}


# ── MINIMAL PROTOBUF WIRE DECODER (ZERO EXTERNAL DEPS) ──────────────────────

def _read_varint(buf: bytes, pos: int):
    val = 0
    shift = 0
    n = len(buf)
    while pos < n:
        b = buf[pos]
        pos += 1
        val |= (b & 0x7F) << shift
        if not (b & 0x80):
            return val, pos
        shift += 7
        if shift > 63:
            break
    return val, pos


def decode_pb(buf: bytes):
    """Parse raw Protobuf bytes into dict[field_num -> list of values]."""
    fields = {}
    pos = 0
    n = len(buf)
    while pos < n:
        tag, pos = _read_varint(buf, pos)
        field_num = tag >> 3
        wire_type = tag & 0x07
        if field_num == 0:
            break
        if wire_type == 0:
            val, pos = _read_varint(buf, pos)
        elif wire_type == 1:
            if pos + 8 > n:
                break
            val = buf[pos:pos + 8]
            pos += 8
        elif wire_type == 2:
            length, pos = _read_varint(buf, pos)
            if pos + length > n:
                break
            val = buf[pos:pos + length]
            pos += length
        elif wire_type == 5:
            if pos + 4 > n:
                break
            val = buf[pos:pos + 4]
            pos += 4
        else:
            break
        fields.setdefault(field_num, []).append(val)
    return fields


def parse_yandex_state(pkt: bytes):
    """Decode Yandex Drops GetState/SetState/Event Protobuf packet cleanly."""
    result = {"mode": None, "batteryLeft": -1, "batteryRight": -1, "batteryCase": -1, "status": None}
    if not pkt or len(pkt) < 5:
        return result
    # Strip ATT Notify header (1b 0a 00) and 1-byte frame prefix (00)
    body = pkt[4:] if pkt[0] == 0x1B else pkt
    top = decode_pb(body)

    state_bytes = None
    # Field 2 = GetStateResponse { field 1: DeviceState }
    if 2 in top and isinstance(top[2][0], (bytes, bytearray)):
        resp = decode_pb(top[2][0])
        if 1 in resp and isinstance(resp[1][0], (bytes, bytearray)):
            state_bytes = resp[1][0]
    # Field 3 = SetStateResponse { field 1: Status { f1=field_id, f2=code }, field 2: DeviceState }
    elif 3 in top and isinstance(top[3][0], (bytes, bytearray)):
        resp = decode_pb(top[3][0])
        if 1 in resp and isinstance(resp[1][0], (bytes, bytearray)):
            st = decode_pb(resp[1][0])
            if 2 in st and isinstance(st[2][0], int):
                result["status"] = st[2][0]
        if 2 in resp and isinstance(resp[2][0], (bytes, bytearray)):
            state_bytes = resp[2][0]
    # Field 4 = EventNotification { field 1: DeviceState }
    elif 4 in top and isinstance(top[4][0], (bytes, bytearray)):
        ev = decode_pb(top[4][0])
        if 1 in ev and isinstance(ev[1][0], (bytes, bytearray)):
            state_bytes = ev[1][0]

    if not state_bytes:
        return result

    state = decode_pb(state_bytes)

    # Field 1 = Battery { 1: left, 2: right, 3: case }
    if 1 in state and isinstance(state[1][0], (bytes, bytearray)):
        bat = decode_pb(state[1][0])
        if 1 in bat and isinstance(bat[1][0], int) and 0 <= bat[1][0] <= 100:
            result["batteryLeft"] = bat[1][0]
        if 2 in bat and isinstance(bat[2][0], int) and 0 <= bat[2][0] <= 100:
            result["batteryRight"] = bat[2][0]
        if 3 in bat and isinstance(bat[3][0], int) and 0 <= bat[3][0] <= 100:
            result["batteryCase"] = bat[3][0]

    # Field 2 = ANC { 1: mode (1..4), 2: gesture_cycle, 3: intensity }
    if 2 in state and isinstance(state[2][0], (bytes, bytearray)):
        anc = decode_pb(state[2][0])
        if 1 in anc and isinstance(anc[1][0], int):
            result["mode"] = YANDEX_ID_TO_MODE.get(anc[1][0])

    return result


def yandex_open_att(mac: str):
    last_err = None
    for _ in range(3):
        sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP)
        sock.settimeout(3.0)
        try:
            sock.connect((mac, ATT_PSM))
            sock.send(struct.pack("<BHH", 0x12, YANDEX_CCCD_HANDLE, 0x0001))
            sock.recv(512)
            return sock
        except OSError as e:
            last_err = e
            try:
                sock.close()
            except Exception:
                pass
            time.sleep(0.25)
    raise last_err


def _with_bt_lock(fn):
    lock_fd = open(LOCK_PATH, "w")
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX)
        return fn()
    finally:
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_UN)
            lock_fd.close()
        except Exception:
            pass


def yandex_get_telemetry(mac: str):
    def _run():
        sock = None
        try:
            sock = yandex_open_att(mac)
            sock.send(struct.pack("<BH", 0x52, YANDEX_TX_HANDLE) + YANDEX_GET_STATE)
            deadline = time.time() + 1.3
            while time.time() < deadline:
                r, _, _ = select.select([sock], [], [], max(0.05, deadline - time.time()))
                if not r:
                    break
                pkt = sock.recv(1024)
                parsed = parse_yandex_state(pkt)
                if parsed["mode"] is not None or parsed["batteryLeft"] >= 0:
                    return parsed
        except OSError:
            return {}
        finally:
            if sock:
                try:
                    sock.close()
                except Exception:
                    pass
        return {}
    return _with_bt_lock(_run)


def set_yandex_anc(mac: str, mode: str):
    mode_id = YANDEX_MODE_TO_ID.get(mode)
    if mode_id is None:
        return False, f"unknown mode: {mode}"

    # Must send ONLY field 1 (mode_id); including field 3 (intensity) causes firmware to ignore mode switch
    payload = bytes([0x00, 0x1A, 0x06, 0x0A, 0x04, 0x12, 0x02, 0x08, mode_id])

    def _run():
        sock = None
        try:
            sock = yandex_open_att(mac)
            for attempt in range(4):
                sock.send(struct.pack("<BH", 0x52, YANDEX_TX_HANDLE) + payload)
                deadline = time.time() + 1.0
                status = None
                reported = None
                while time.time() < deadline:
                    r, _, _ = select.select([sock], [], [], max(0.05, deadline - time.time()))
                    if not r:
                        break
                    pkt = sock.recv(1024)
                    parsed = parse_yandex_state(pkt)
                    if parsed["status"] is not None:
                        status = parsed["status"]
                        reported = parsed["mode"] or mode
                        break
                if status == 1:
                    return True, reported or mode
                if status == 2 and attempt < 3:
                    time.sleep(0.65)
                    continue
                return False, "Наушники заняты переключением, попробуйте через секунду"
            return False, "Таймаут ответа наушников"
        except OSError as e:
            return False, str(e)
        finally:
            if sock:
                try:
                    sock.close()
                except Exception:
                    pass
    return _with_bt_lock(_run)


# ── APPLE AIRPODS PROTOCOL ──────────────────────────────────────────────────

def set_airpods_anc(mac, mode):
    pkt = AAP_MODES.get(mode)
    if not pkt:
        return False, f"unknown mode: {mode}"
    sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_SEQPACKET, socket.BTPROTO_L2CAP)
    sock.settimeout(3.5)
    try:
        sock.connect((mac, AAP_PSM))
        sock.send(AAP_HANDSHAKE)
        time.sleep(0.12)
        sock.send(AAP_SET_FEATURES)
        time.sleep(0.08)
        sock.send(AAP_NOTIFY)
        time.sleep(0.08)
        sock.send(pkt)
        time.sleep(0.15)
        return True, ""
    except OSError as e:
        return False, str(e)
    finally:
        try:
            sock.close()
        except Exception:
            pass


# ── SONY MDR PROTOCOL ───────────────────────────────────────────────────────

def sony_escape(data: bytes) -> bytes:
    out = bytearray()
    for b in data:
        if b in (0x3D, 0x3E, 0x3C):
            out.append(0x3D)
            out.append(b & 0xEF)
        else:
            out.append(b)
    return bytes(out)


def sony_frame(payload: bytes, seq: int = 0) -> bytes:
    header = bytes([0x0C, seq & 0xFF]) + len(payload).to_bytes(4, "big") + payload
    checksum = sum(header) & 0xFF
    body = header + bytes([checksum])
    return b"\x3e" + sony_escape(body) + b"\x3c"


def sony_ncasm_payload(model: str, mode: str) -> bytes:
    if model == "sony-xm3":
        if mode == "anc":
            return bytes([0x68, 0x02, 0x01, 0x01, 0x00, 0x00, 0x00])
        elif mode == "transparency":
            return bytes([0x68, 0x02, 0x00, 0x00, 0x01, 0x00, 0x14])
        else:
            return bytes([0x68, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00])
    else:
        if mode == "anc":
            return bytes([0x68, 0x17, 0x01, 0x00, 0x00, 0x00])
        elif mode == "transparency":
            return bytes([0x68, 0x17, 0x01, 0x01, 0x00, 0x14])
        else:
            return bytes([0x68, 0x17, 0x00, 0x00, 0x00, 0x00])


def set_sony_anc(mac, model, mode):
    payload = sony_ncasm_payload(model, mode)
    frame = sony_frame(payload, seq=0)
    channels = (9, 8, 10, 7, 11, 12, 6, 5)
    last_err = "RFCOMM channel not found"
    for ch in channels:
        sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
        sock.settimeout(2.2)
        try:
            sock.connect((mac, ch))
            sock.send(frame)
            time.sleep(0.18)
            return True, ""
        except OSError as e:
            last_err = str(e)
        finally:
            try:
                sock.close()
            except Exception:
                pass
    return False, last_err


# ── CAPABILITY PROBE & CLI ──────────────────────────────────────────────────

def probe(mac, model, device_name=""):
    m = (model or "").lower()
    name = (device_name or "").lower()

    if m == "yandex-drops":
        tel = yandex_get_telemetry(mac) if mac else {}
        return {
            "ok": True,
            "supported": True,
            "protocol": "yandex-drops-att",
            "modes": ["anc", "off", "transparency", "adaptive"],
            "currentMode": tel.get("mode") or "",
            "batteryLeft": tel.get("batteryLeft", -1),
            "batteryRight": tel.get("batteryRight", -1),
            "batteryCase": tel.get("batteryCase", -1),
            "reason": "Yandex Drops Protobuf (BR/EDR GATT)",
        }

    if m == "airpods-max":
        return {
            "ok": True,
            "supported": True,
            "protocol": "aap-l2cap",
            "modes": ["anc", "off", "transparency"],
            "currentMode": "",
            "batteryLeft": -1,
            "batteryRight": -1,
            "batteryCase": -1,
            "reason": "Apple Accessory Protocol (L2CAP)",
        }

    if m == "airpods":
        if "pro" in name or "anc" in name or "max" in name or not name:
            return {
                "ok": True,
                "supported": True,
                "protocol": "aap-l2cap",
                "modes": ["anc", "off", "transparency"],
                "currentMode": "",
                "batteryLeft": -1,
                "batteryRight": -1,
                "batteryCase": -1,
                "reason": "Apple Accessory Protocol (L2CAP)",
            }
        return {
            "ok": True,
            "supported": False,
            "protocol": "",
            "modes": [],
            "currentMode": "",
            "batteryLeft": -1,
            "batteryRight": -1,
            "batteryCase": -1,
            "reason": "Обычные AirPods не оснащены активным шумоподавлением",
        }

    if m in ("sony-xm3", "sony-xm4", "sony-xm5"):
        return {
            "ok": True,
            "supported": True,
            "protocol": "sony-mdr-rfcomm",
            "modes": ["anc", "off", "transparency"],
            "currentMode": "",
            "batteryLeft": -1,
            "batteryRight": -1,
            "batteryCase": -1,
            "reason": "Sony MDR Protocol (RFCOMM)",
        }

    return {
        "ok": True,
        "supported": False,
        "protocol": "",
        "modes": [],
        "currentMode": "",
        "batteryLeft": -1,
        "batteryRight": -1,
        "batteryCase": -1,
        "reason": "Аппаратное управление ANC недоступно для этой модели",
    }


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "probe"

    if cmd == "probe":
        mac = args[1] if len(args) > 1 else ""
        model = args[2] if len(args) > 2 else ""
        name = args[3] if len(args) > 3 else ""
        print(json.dumps(probe(mac, model, name), ensure_ascii=False))
        return

    if cmd == "set" and len(args) >= 4:
        mac, model, mode = args[1], args[2], args[3]
        name = args[4] if len(args) > 4 else ""
        info = probe("", model, name)
        if not info.get("supported"):
            print(json.dumps({"ok": False, "mode": mode, "error": info.get("reason", "not supported")}, ensure_ascii=False))
            return
        if not mac:
            print(json.dumps({"ok": False, "mode": mode, "error": "no Bluetooth address"}, ensure_ascii=False))
            return

        if info["protocol"] == "yandex-drops-att":
            ok, detail = set_yandex_anc(mac, mode)
            print(json.dumps({
                "ok": ok,
                "mode": detail if ok else mode,
                "error": "" if ok else detail,
            }, ensure_ascii=False))
            return
        elif info["protocol"] == "aap-l2cap":
            ok, err = set_airpods_anc(mac, mode)
        elif info["protocol"] == "sony-mdr-rfcomm":
            ok, err = set_sony_anc(mac, model, mode)
        else:
            ok, err = False, "unsupported protocol"

        print(json.dumps({"ok": ok, "mode": mode, "error": err}, ensure_ascii=False))
        return

    print(json.dumps({"ok": False, "error": "usage: headphone_anc.py probe <mac> <model> [name] | set <mac> <model> <mode> [name]"}))
    sys.exit(1)


if __name__ == "__main__":
    main()
