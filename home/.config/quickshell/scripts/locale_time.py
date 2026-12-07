#!/usr/bin/env python3

# ╭──────────────────────────────────────────────────────────────────────────╮
# │                                                                          │
# │   L O C A L E   &   T I M E                                              │
# │   system locale, timezone and NTP · read and change                      │
# │                                                                          │
# │   github.com/cajlat1kkk/cajlatland                                       │
# │                                                                          │
# ╰──────────────────────────────────────────────────────────────────────────╯

"""Read and change the system locale, timezone and NTP synchronization.

Uses timedatectl and localectl when available (falling back to reading
/etc/localtime and /etc/locale.conf), with pkexec for privileged changes.

    get                    JSON state
    set-locale <locale>    set system LANG
    set-timezone <tz>      set system timezone
    set-ntp <true|false>   toggle network time synchronization
    set-time <YYYY-MM-DD HH:MM[:SS]>  set system date and time (when NTP is off)
"""

import json
import os
import re
import shutil
import subprocess
import sys

SUPPORTED_LANGS = ("en", "ru", "fr", "de", "es")

TIMEZONES = [
    ("UTC", "", {
        "en": "UTC", "ru": "UTC", "fr": "UTC", "de": "UTC", "es": "UTC",
    }),
    ("Europe/London", "UTC+0", {
        "en": "London", "ru": "Лондон", "fr": "Londres", "de": "London", "es": "Londres",
    }),
    ("Europe/Paris", "UTC+1", {
        "en": "Paris", "ru": "Париж", "fr": "Paris", "de": "Paris", "es": "París",
    }),
    ("Europe/Berlin", "UTC+1", {
        "en": "Berlin", "ru": "Берлин", "fr": "Berlin", "de": "Berlin", "es": "Berlín",
    }),
    ("Europe/Madrid", "UTC+1", {
        "en": "Madrid", "ru": "Мадрид", "fr": "Madrid", "de": "Madrid", "es": "Madrid",
    }),
    ("Europe/Kaliningrad", "UTC+2", {
        "en": "Kaliningrad", "ru": "Калининград", "fr": "Kaliningrad", "de": "Kaliningrad", "es": "Kaliningrado",
    }),
    ("Europe/Moscow", "UTC+3", {
        "en": "Moscow", "ru": "Москва", "fr": "Moscou", "de": "Moskau", "es": "Moscú",
    }),
    ("Europe/Samara", "UTC+4", {
        "en": "Samara", "ru": "Самара", "fr": "Samara", "de": "Samara", "es": "Samara",
    }),
    ("Asia/Yekaterinburg", "UTC+5", {
        "en": "Yekaterinburg", "ru": "Екатеринбург", "fr": "Iekaterinbourg", "de": "Jekaterinburg", "es": "Ekaterimburgo",
    }),
    ("Asia/Omsk", "UTC+6", {
        "en": "Omsk", "ru": "Омск", "fr": "Omsk", "de": "Omsk", "es": "Omsk",
    }),
    ("Asia/Novosibirsk", "UTC+7", {
        "en": "Novosibirsk", "ru": "Новосибирск", "fr": "Novossibirsk", "de": "Nowosibirsk", "es": "Novosibirsk",
    }),
    ("Asia/Krasnoyarsk", "UTC+7", {
        "en": "Krasnoyarsk", "ru": "Красноярск", "fr": "Krasnoïarsk", "de": "Krasnojarsk", "es": "Krasnoyarsk",
    }),
    ("Asia/Irkutsk", "UTC+8", {
        "en": "Irkutsk", "ru": "Иркутск", "fr": "Irkoutsk", "de": "Irkutsk", "es": "Irkutsk",
    }),
    ("Asia/Yakutsk", "UTC+9", {
        "en": "Yakutsk", "ru": "Якутск", "fr": "Iakoutsk", "de": "Jakutsk", "es": "Yakutsk",
    }),
    ("Asia/Tokyo", "UTC+9", {
        "en": "Tokyo", "ru": "Токио", "fr": "Tokyo", "de": "Tokio", "es": "Tokio",
    }),
    ("Asia/Vladivostok", "UTC+10", {
        "en": "Vladivostok", "ru": "Владивосток", "fr": "Vladivostok", "de": "Wladiwostok", "es": "Vladivostok",
    }),
    ("Asia/Magadan", "UTC+11", {
        "en": "Magadan", "ru": "Магадан", "fr": "Magadan", "de": "Magadan", "es": "Magadán",
    }),
    ("Asia/Kamchatka", "UTC+12", {
        "en": "Kamchatka", "ru": "Камчатка", "fr": "Kamtchatka", "de": "Kamtschatka", "es": "Kamchatka",
    }),
    ("America/New_York", "UTC-5", {
        "en": "New York", "ru": "Нью-Йорк", "fr": "New York", "de": "New York", "es": "Nueva York",
    }),
    ("America/Los_Angeles", "UTC-8", {
        "en": "Los Angeles", "ru": "Лос-Анджелес", "fr": "Los Angeles", "de": "Los Angeles", "es": "Los Ángeles",
    }),
]

LOCALES = [
    {"id": "en_US.UTF-8", "label": "English (en_US.UTF-8)"},
    {"id": "ru_RU.UTF-8", "label": "Русский (ru_RU.UTF-8)"},
    {"id": "fr_FR.UTF-8", "label": "Français (fr_FR.UTF-8)"},
    {"id": "de_DE.UTF-8", "label": "Deutsch (de_DE.UTF-8)"},
    {"id": "es_ES.UTF-8", "label": "Español (es_ES.UTF-8)"},
]

ERRORS = {
    "en": {
        "not_generated": "Locale {loc} is not generated (enable it in /etc/locale.gen and run locale-gen)",
        "no_localectl": "localectl not found",
        "no_timedatectl": "timedatectl not found",
        "bad_stamp": "Expected YYYY-MM-DD HH:MM:SS",
    },
    "ru": {
        "not_generated": "Локаль {loc} не сгенерирована (включите её в /etc/locale.gen и выполните locale-gen)",
        "no_localectl": "localectl не найден",
        "no_timedatectl": "timedatectl не найден",
        "bad_stamp": "Ожидается формат ГГГГ-ММ-ДД ЧЧ:ММ:СС",
    },
    "fr": {
        "not_generated": "La locale {loc} n'est pas générée (activez-la dans /etc/locale.gen puis exécutez locale-gen)",
        "no_localectl": "localectl introuvable",
        "no_timedatectl": "timedatectl introuvable",
        "bad_stamp": "Format attendu : AAAA-MM-JJ HH:MM:SS",
    },
    "de": {
        "not_generated": "Locale {loc} ist nicht generiert (in /etc/locale.gen aktivieren und locale-gen ausführen)",
        "no_localectl": "localectl nicht gefunden",
        "no_timedatectl": "timedatectl nicht gefunden",
        "bad_stamp": "Erwartet: JJJJ-MM-TT HH:MM:SS",
    },
    "es": {
        "not_generated": "La configuración regional {loc} no está generada (actívala en /etc/locale.gen y ejecuta locale-gen)",
        "no_localectl": "localectl no encontrado",
        "no_timedatectl": "timedatectl no encontrado",
        "bad_stamp": "Se esperaba AAAA-MM-DD HH:MM:SS",
    },
}


def detect_language():
    env_lang = os.environ.get("CAJLATLAND_LANGUAGE", "").strip().lower()
    if env_lang in SUPPORTED_LANGS:
        return env_lang
    state_dir = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    settings_file = os.path.join(state_dir, "quickshell", "settings.json")
    try:
        with open(settings_file, encoding="utf-8") as handle:
            lang = str(json.load(handle).get("language", "")).strip().lower()
            if lang in SUPPORTED_LANGS:
                return lang
    except (OSError, ValueError):
        pass
    for var in ("LC_ALL", "LC_MESSAGES", "LANG"):
        raw = os.environ.get(var, "")
        code = raw.split(".")[0].split("_")[0].split("-")[0].lower()
        if code in SUPPORTED_LANGS:
            return code
    return "en"


def localized_timezones(lang, current_tz):
    items = []
    seen = set()
    for tz_id, offset, names in TIMEZONES:
        city = names.get(lang, names["en"])
        label = f"{city} ({offset})" if offset else city
        items.append({"id": tz_id, "label": label})
        seen.add(tz_id)
    if current_tz and current_tz not in seen:
        items.insert(0, {"id": current_tz, "label": current_tz})
    return items


def locale_generated(loc):
    if not shutil.which("locale"):
        return True
    try:
        res = subprocess.run(["locale", "-a"], capture_output=True, text=True, timeout=3, check=False)
        if res.returncode != 0:
            return True
    except (OSError, subprocess.SubprocessError):
        return True
    target = loc.replace(".UTF-8", ".utf8").lower()
    available = {line.strip().replace(".UTF-8", ".utf8").lower() for line in res.stdout.splitlines() if line.strip()}
    return target in available


def get_locale():
    if os.path.exists("/etc/locale.conf"):
        try:
            with open("/etc/locale.conf", encoding="utf-8") as handle:
                for line in handle:
                    if line.startswith("LANG="):
                        return line.strip().split("=", 1)[1].strip("\"'")
        except OSError:
            pass
    return os.environ.get("LANG", "en_US.UTF-8")


def get_timezone():
    if os.path.islink("/etc/localtime"):
        try:
            target = os.readlink("/etc/localtime")
            if "zoneinfo/" in target:
                return target.split("zoneinfo/")[-1]
        except OSError:
            pass
    if os.path.exists("/etc/timezone"):
        try:
            with open("/etc/timezone", encoding="utf-8") as handle:
                tz = handle.read().strip()
                if tz:
                    return tz
        except OSError:
            pass
    return "UTC"


def get_ntp():
    if shutil.which("timedatectl"):
        try:
            result = subprocess.run(
                ["timedatectl", "show", "-p", "NTP", "--value"],
                capture_output=True, text=True, timeout=3, check=False,
            )
            if result.returncode == 0:
                return result.stdout.strip().lower() == "yes"
        except (OSError, subprocess.SubprocessError):
            pass
    return True


def state(error="", lang="en"):
    tz = get_timezone()
    return {
        "locale": get_locale(),
        "availableLocales": LOCALES,
        "timezone": tz,
        "ntp": get_ntp(),
        "timezones": localized_timezones(lang, tz),
        "error": error,
    }


def run_privileged(cmd):
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=15, check=False)
        if res.returncode == 0:
            return ""
        if shutil.which("pkexec"):
            res2 = subprocess.run(["pkexec"] + cmd, capture_output=True, text=True, timeout=60, check=False)
            if res2.returncode == 0:
                return ""
            return (res2.stderr or res2.stdout or "Failed").strip()
        return (res.stderr or res.stdout or "Failed").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return str(exc)


def main():
    lang = detect_language()
    errs = ERRORS[lang]
    action = sys.argv[1] if len(sys.argv) > 1 else "get"
    error = ""

    if action == "get":
        pass
    elif action == "set-locale" and len(sys.argv) >= 3:
        loc = sys.argv[2]
        if not locale_generated(loc):
            error = errs["not_generated"].format(loc=loc)
        elif shutil.which("localectl"):
            error = run_privileged(["localectl", "set-locale", f"LANG={loc}"])
        else:
            error = errs["no_localectl"]
    elif action == "set-timezone" and len(sys.argv) >= 3:
        tz = sys.argv[2]
        if shutil.which("timedatectl"):
            error = run_privileged(["timedatectl", "set-timezone", tz])
        else:
            error = errs["no_timedatectl"]
    elif action == "set-ntp" and len(sys.argv) >= 3:
        val = "true" if sys.argv[2].lower() in ("true", "1", "yes") else "false"
        if shutil.which("timedatectl"):
            error = run_privileged(["timedatectl", "set-ntp", val])
        else:
            error = errs["no_timedatectl"]
    elif action == "set-time" and len(sys.argv) >= 3:
        stamp = sys.argv[2].strip()
        if not re.match(r"^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}(:\d{2})?$", stamp):
            error = errs["bad_stamp"]
        elif shutil.which("timedatectl"):
            error = run_privileged(["timedatectl", "set-time", stamp])
        else:
            error = errs["no_timedatectl"]
    else:
        sys.stderr.write("Usage: locale_time.py [get | set-locale <loc> | set-timezone <tz> | set-ntp <bool> | set-time <stamp>]\n")
        sys.exit(1)

    print(json.dumps(state(error, lang), ensure_ascii=False))


if __name__ == "__main__":
    main()
