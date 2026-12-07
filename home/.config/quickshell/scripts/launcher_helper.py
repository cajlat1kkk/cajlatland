#!/usr/bin/env python3
"""Helper for Launcher modes: file search, unit/currency/color conversion, SSH hosts."""

import colorsys
import glob
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

CACHE_FILE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "cajlatland" / "rates.json"
CACHE_TTL = 6 * 3600

# Offline reference rates (to USD) used only as fallback when offline.
FALLBACK_USD = {
    "usd": 1.0,
    "eur": 1.08,
    "gbp": 1.27,
    "rub": 0.0105,
    "chf": 1.13,
    "jpy": 0.0066,
    "cny": 0.138,
    "cad": 0.71,
    "aud": 0.65,
    "pln": 0.25,
    "uah": 0.024,
    "kzt": 0.002,
    "try": 0.029,
    "btc": 95000.0,
    "eth": 3400.0,
    "sol": 190.0,
    "ton": 5.5,
}
COINGECKO_IDS = {
    "btc": "bitcoin",
    "eth": "ethereum",
    "sol": "solana",
    "ton": "the-open-network",
    "usdt": "tether",
    "doge": "dogecoin",
}

LINEAR_UNITS = {
    # length -> meters
    "mm": ("length", 0.001, "mm"),
    "cm": ("length", 0.01, "cm"),
    "m": ("length", 1.0, "m"),
    "km": ("length", 1000.0, "km"),
    "in": ("length", 0.0254, "in"),
    "inch": ("length", 0.0254, "in"),
    "inches": ("length", 0.0254, "in"),
    "ft": ("length", 0.3048, "ft"),
    "yd": ("length", 0.9144, "yd"),
    "mi": ("length", 1609.344, "mi"),
    # mass -> grams
    "mg": ("mass", 0.001, "mg"),
    "g": ("mass", 1.0, "g"),
    "kg": ("mass", 1000.0, "kg"),
    "t": ("mass", 1_000_000.0, "t"),
    "oz": ("mass", 28.349523125, "oz"),
    "lb": ("mass", 453.59237, "lb"),
    "lbs": ("mass", 453.59237, "lb"),
    # volume -> milliliters
    "ml": ("volume", 1.0, "ml"),
    "l": ("volume", 1000.0, "l"),
    "gal": ("volume", 3785.411784, "gal"),
    "floz": ("volume", 29.5735295625, "fl oz"),
    # speed -> m/s
    "mps": ("speed", 1.0, "m/s"),
    "m/s": ("speed", 1.0, "m/s"),
    "kmh": ("speed", 1.0 / 3.6, "km/h"),
    "km/h": ("speed", 1.0 / 3.6, "km/h"),
    "mph": ("speed", 0.44704, "mph"),
    "knots": ("speed", 0.514444, "kn"),
    "kn": ("speed", 0.514444, "kn"),
    # data -> bytes
    "b": ("data", 1.0, "B"),
    "kb": ("data", 1000.0, "KB"),
    "mb": ("data", 1000.0 ** 2, "MB"),
    "gb": ("data", 1000.0 ** 3, "GB"),
    "tb": ("data", 1000.0 ** 4, "TB"),
    "kib": ("data", 1024.0, "KiB"),
    "mib": ("data", 1024.0 ** 2, "MiB"),
    "gib": ("data", 1024.0 ** 3, "GiB"),
    "tib": ("data", 1024.0 ** 4, "TiB"),
    # time -> seconds
    "s": ("time", 1.0, "s"),
    "sec": ("time", 1.0, "s"),
    "min": ("time", 60.0, "min"),
    "h": ("time", 3600.0, "h"),
    "hr": ("time", 3600.0, "h"),
    "day": ("time", 86400.0, "d"),
    "days": ("time", 86400.0, "d"),
}


def format_num(value):
    if abs(value) >= 1000:
        text = f"{value:,.2f}"
    elif abs(value) >= 1:
        text = f"{value:.4f}".rstrip("0").rstrip(".")
    else:
        text = f"{value:.6f}".rstrip("0").rstrip(".")
    return text or "0"


def search_files(term, limit=20):
    home = Path.home()
    query = term.strip()
    if not query:
        return []
    limit = max(1, min(50, int(limit)))
    if shutil.which("fd"):
        try:
            res = subprocess.run(
                ["fd", "--max-results", str(limit), "--color", "never", "--", query, str(home)],
                capture_output=True, text=True, timeout=3, check=False,
            )
            if res.returncode in (0, 1):
                rows = []
                for line in res.stdout.splitlines():
                    p = Path(line.strip())
                    if not p.name:
                        continue
                    try:
                        rel_parent = str(p.parent.relative_to(home))
                        folder = "~" if rel_parent == "." else f"~/{rel_parent}"
                    except ValueError:
                        folder = str(p.parent)
                    rows.append({"path": str(p), "name": p.name, "folder": folder, "isDir": p.is_dir()})
                return rows[:limit]
        except (OSError, subprocess.SubprocessError):
            pass

    lowered = query.lower()
    skip = {".git", "node_modules", ".cache", "__pycache__", ".cargo", "target", ".local"}
    rows = []
    for root, dirs, files in os.walk(home):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d not in skip]
        rel = Path(root).relative_to(home)
        folder = "~" if str(rel) == "." else f"~/{rel}"
        for name in dirs + files:
            if lowered in name.lower():
                full = Path(root) / name
                rows.append({"path": str(full), "name": name, "folder": folder, "isDir": full.is_dir()})
                if len(rows) >= limit:
                    return rows
    return rows


def parse_ssh_file(path, seen_files, hosts):
    try:
        resolved = str(Path(path).expanduser().resolve())
    except OSError:
        return
    if resolved in seen_files or not os.path.isfile(resolved):
        return
    seen_files.add(resolved)
    current_hosts = []
    try:
        lines = Path(resolved).read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return
    for raw in lines:
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        parts = line.split(None, 1)
        if len(parts) != 2:
            continue
        key, val = parts[0].lower(), parts[1].strip()
        if key == "include":
            for pattern in val.split():
                inc = os.path.expanduser(pattern)
                if not os.path.isabs(inc):
                    inc = str(Path.home() / ".ssh" / inc)
                for match in sorted(glob.glob(inc)):
                    parse_ssh_file(match, seen_files, hosts)
        elif key == "host":
            current_hosts = [h for h in val.split() if "*" not in h and "?" not in h and not h.startswith("!")]
            for h in current_hosts:
                hosts.setdefault(h, {"host": h, "hostname": "", "user": ""})
        elif key == "hostname" and current_hosts:
            for h in current_hosts:
                hosts[h]["hostname"] = val
        elif key == "user" and current_hosts:
            for h in current_hosts:
                hosts[h]["user"] = val


def ssh_hosts():
    hosts = {}
    parse_ssh_file("~/.ssh/config", set(), hosts)
    return sorted(hosts.values(), key=lambda item: item["host"].lower())


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "cajlatland/1.0"})
    with urllib.request.urlopen(req, timeout=2.5) as resp:
        return json.loads(resp.read().decode("utf-8"))


def load_rates():
    try:
        if CACHE_FILE.is_file():
            cached = json.loads(CACHE_FILE.read_text(encoding="utf-8"))
            if time.time() - cached.get("ts", 0) < CACHE_TTL and isinstance(cached.get("usd"), dict):
                return cached["usd"], True
    except (OSError, ValueError):
        pass

    usd_rates = dict(FALLBACK_USD)
    live = False
    try:
        data = fetch_json("https://api.frankfurter.app/latest?from=USD")
        for cur, rate in (data.get("rates") or {}).items():
            if isinstance(rate, (int, float)) and rate > 0:
                usd_rates[cur.lower()] = 1.0 / float(rate)
        usd_rates["usd"] = 1.0
        live = True
    except (OSError, ValueError, urllib.error.URLError):
        pass

    try:
        ids = ",".join(COINGECKO_IDS.values())
        cg = fetch_json(f"https://api.coingecko.com/api/v3/simple/price?ids={ids}&vs_currencies=usd")
        for sym, cid in COINGECKO_IDS.items():
            price = (cg.get(cid) or {}).get("usd")
            if isinstance(price, (int, float)) and price > 0:
                usd_rates[sym] = float(price)
        live = True
    except (OSError, ValueError, urllib.error.URLError):
        pass

    if live:
        try:
            CACHE_FILE.parent.mkdir(parents=True, exist_ok=True)
            CACHE_FILE.write_text(json.dumps({"ts": time.time(), "usd": usd_rates}), encoding="utf-8")
        except OSError:
            pass
    return usd_rates, live


def convert_color(expr):
    s = expr.strip()
    m_hex = re.fullmatch(r"#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})", s)
    if m_hex and (s.startswith("#") or len(m_hex.group(1)) == 6):
        hx = m_hex.group(1)
        if len(hx) == 3:
            hx = "".join(c * 2 for c in hx)
        r, g, b = int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16)
        h, l, sat = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        return [
            {"result": f"rgb({r}, {g}, {b})", "detail": f"#{hx.upper()}"},
            {"result": f"hsl({round(h * 360)}, {round(sat * 100)}%, {round(l * 100)}%)", "detail": f"#{hx.upper()}"},
        ]
    m_rgb = re.fullmatch(r"rgb\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*\)", s, re.I)
    if m_rgb:
        r, g, b = [max(0, min(255, int(v))) for v in m_rgb.groups()]
        hx = f"#{r:02X}{g:02X}{b:02X}"
        h, l, sat = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        return [
            {"result": hx, "detail": f"rgb({r}, {g}, {b})"},
            {"result": f"hsl({round(h * 360)}, {round(sat * 100)}%, {round(l * 100)}%)", "detail": hx},
        ]
    return None


def convert_expr(expr):
    s = expr.strip()
    if not s:
        return []
    color_rows = convert_color(s)
    if color_rows is not None:
        return color_rows

    m = re.fullmatch(r"(-?\d+(?:[.,]\d+)?)\s*([a-zA-Z/°]+)\s+(?:to|in|->|=)\s+([a-zA-Z/°]+)", s, re.I)
    if not m:
        return []
    amount = float(m.group(1).replace(",", "."))
    src = m.group(2).lower().lstrip("°")
    dst = m.group(3).lower().lstrip("°")

    if src in ("c", "f", "k") and dst in ("c", "f", "k"):
        c = amount if src == "c" else ((amount - 32.0) * 5.0 / 9.0 if src == "f" else amount - 273.15)
        out = c if dst == "c" else (c * 9.0 / 5.0 + 32.0 if dst == "f" else c + 273.15)
        unit_sym = {"c": "°C", "f": "°F", "k": "K"}
        return [{"result": f"{format_num(out)} {unit_sym[dst]}",
                 "detail": f"{format_num(amount)} {unit_sym[src]}"}]

    if src in LINEAR_UNITS and dst in LINEAR_UNITS:
        cat_a, mul_a, label_a = LINEAR_UNITS[src]
        cat_b, mul_b, label_b = LINEAR_UNITS[dst]
        if cat_a == cat_b:
            out = amount * mul_a / mul_b
            return [{"result": f"{format_num(out)} {label_b}",
                     "detail": f"{format_num(amount)} {label_a}"}]

    rates, live = load_rates()
    if src in rates and dst in rates:
        out = amount * rates[src] / rates[dst]
        tag = "live" if live else "cached"
        return [{"result": f"{format_num(out)} {dst.upper()}",
                 "detail": f"{format_num(amount)} {src.upper()} · {tag}"}]
    return []


def main():
    action = sys.argv[1] if len(sys.argv) > 1 else ""
    if action == "files":
        term = sys.argv[2] if len(sys.argv) > 2 else ""
        limit = sys.argv[3] if len(sys.argv) > 3 else "20"
        print(json.dumps(search_files(term, limit), ensure_ascii=False))
    elif action == "ssh":
        print(json.dumps(ssh_hosts(), ensure_ascii=False))
    elif action == "convert":
        expr = " ".join(sys.argv[2:])
        print(json.dumps(convert_expr(expr), ensure_ascii=False))
    else:
        print("[]")


if __name__ == "__main__":
    main()
