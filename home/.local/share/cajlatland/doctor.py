#!/usr/bin/env python3
"""Inspect and recover the Cajlatland shell without a running QuickShell."""

import argparse
import fcntl
import hashlib
import json
import locale
import os
from pathlib import Path, PurePosixPath
import platform
import re
import shlex
import shutil
import stat
import subprocess
import tempfile
import time

SHELL_FILES = PurePosixPath(".config/quickshell")
VERSION = r"(?:v)?[0-9][0-9A-Za-z.+_-]{0,80}"
SUPPORTED_LANGS = ("en", "ru", "fr", "de", "es")

HEADINGS = {
    "en": "Cajlatland diagnostics",
    "ru": "Диагностика Cajlatland",
    "fr": "Diagnostics Cajlatland",
    "de": "Cajlatland-Diagnose",
    "es": "Diagnóstico de Cajlatland",
}

LABELS = {
    "ru": {
        "Cajlatland": "Cajlatland",
        "Hyprland": "Hyprland",
        "QuickShell": "QuickShell",
        "Panel": "Панель",
        "Shell files": "Файлы оболочки",
        "Switcher": "Switcher",
        "Screen sharing portal": "Портал демонстрации экрана",
        "Audio": "Звук",
        "Wi-Fi": "Wi-Fi",
        "Bluetooth": "Bluetooth",
    },
    "fr": {
        "Cajlatland": "Cajlatland",
        "Hyprland": "Hyprland",
        "QuickShell": "QuickShell",
        "Panel": "Panneau",
        "Shell files": "Fichiers du shell",
        "Switcher": "Switcher",
        "Screen sharing portal": "Portail de partage d'écran",
        "Audio": "Audio",
        "Wi-Fi": "Wi-Fi",
        "Bluetooth": "Bluetooth",
    },
    "de": {
        "Cajlatland": "Cajlatland",
        "Hyprland": "Hyprland",
        "QuickShell": "QuickShell",
        "Panel": "Leiste",
        "Shell files": "Shell-Dateien",
        "Switcher": "Switcher",
        "Screen sharing portal": "Bildschirmfreigabe-Portal",
        "Audio": "Audio",
        "Wi-Fi": "WLAN",
        "Bluetooth": "Bluetooth",
    },
    "es": {
        "Cajlatland": "Cajlatland",
        "Hyprland": "Hyprland",
        "QuickShell": "QuickShell",
        "Panel": "Panel",
        "Shell files": "Archivos del shell",
        "Switcher": "Switcher",
        "Screen sharing portal": "Portal de compartición de pantalla",
        "Audio": "Audio",
        "Wi-Fi": "Wi-Fi",
        "Bluetooth": "Bluetooth",
    },
}

MESSAGES = {
    "ru": {
        "Version not recorded": "Установленная версия не записана",
        "Program missing": "Программа не установлена",
        "No active session": "Активный сеанс не найден",
        "Choose a Hyprland session": "Запустите команду из нужного сеанса Hyprland",
        "Running": "Запущено",
        "Not running": "Не запущено",
        "Not installed": "Не установлено",
        "Failed": "Ошибка службы",
        "Service inactive": "Служба не запущена",
        "Service status unavailable": "Состояние службы недоступно",
        "Enabled": "Включено",
        "Disabled": "Выключено",
        "No controller or service unavailable": "Нет адаптера или служба недоступна",
        "Panel enabled": "Панель включена",
        "No outputs found": "QuickShell не видит подключённых экранов",
        "Configuration errors reported": "Hyprland сообщает об ошибках конфигурации",
        "Panel hidden in settings": "Панель скрыта в настройках",
        "Shell IPC did not answer": "QuickShell не ответил на запрос о панели",
        "Panel files complete": "Все установленные файлы оболочки на месте",
        "Missing shell files: {count}": "Отсутствуют файлы оболочки: {count}",
        "Install manifest unavailable": "Список установленных файлов недоступен",
        "Panel recovered": "Панель восстановлена",
        "Run repair as the desktop user": "Запустите восстановление от имени пользователя рабочего стола",
        "No matching copy for {count} files": "Для {count} файлов нет копии подходящей версии",
        "Could not restore {count} files": "Не удалось восстановить файлов: {count}",
        "Cannot recover without an active Hyprland session": "Для запуска панели нужен активный сеанс Hyprland",
        "Could not start QuickShell": "Не удалось запустить QuickShell",
        "Could not prove that the panel is enabled": "Не удалось подтвердить, что панель включена",
        "Restored files: {count}": "Восстановлено файлов: {count}",
        "To recover the panel: cajlatland doctor --repair-panel":
            "Для восстановления панели: cajlatland doctor --repair-panel",
    },
    "fr": {
        "Version not recorded": "Version installée non enregistrée",
        "Program missing": "Programme manquant",
        "No active session": "Aucune session active",
        "Choose a Hyprland session": "Exécutez la commande depuis une session Hyprland",
        "Running": "En cours d'exécution",
        "Not running": "Arrêté",
        "Not installed": "Non installé",
        "Failed": "Échec du service",
        "Service inactive": "Service inactif",
        "Service status unavailable": "État du service indisponible",
        "Enabled": "Activé",
        "Disabled": "Désactivé",
        "No controller or service unavailable": "Aucun adaptateur ou service indisponible",
        "Panel enabled": "Panneau activé",
        "No outputs found": "Aucun écran détecté par QuickShell",
        "Configuration errors reported": "Hyprland signale des erreurs de configuration",
        "Panel hidden in settings": "Panneau masqué dans les paramètres",
        "Shell IPC did not answer": "L'IPC du shell n'a pas répondu",
        "Panel files complete": "Tous les fichiers du shell sont présents",
        "Missing shell files: {count}": "Fichiers du shell manquants : {count}",
        "Install manifest unavailable": "Manifeste d'installation indisponible",
        "Panel recovered": "Panneau restauré",
        "Run repair as the desktop user": "Exécutez la réparation en tant qu'utilisateur de la session",
        "No matching copy for {count} files": "Aucune copie correspondante pour {count} fichiers",
        "Could not restore {count} files": "Impossible de restaurer {count} fichiers",
        "Cannot recover without an active Hyprland session": "Impossible de réparer sans session Hyprland active",
        "Could not start QuickShell": "Impossible de démarrer QuickShell",
        "Could not prove that the panel is enabled": "Impossible de confirmer que le panneau est activé",
        "Restored files: {count}": "Fichiers restaurés : {count}",
        "To recover the panel: cajlatland doctor --repair-panel":
            "Pour restaurer le panneau : cajlatland doctor --repair-panel",
    },
    "de": {
        "Version not recorded": "Installierte Version nicht erfasst",
        "Program missing": "Programm fehlt",
        "No active session": "Keine aktive Sitzung",
        "Choose a Hyprland session": "Befehl in der gewünschten Hyprland-Sitzung ausführen",
        "Running": "Läuft",
        "Not running": "Nicht aktiv",
        "Not installed": "Nicht installiert",
        "Failed": "Dienst fehlgeschlagen",
        "Service inactive": "Dienst inaktiv",
        "Service status unavailable": "Dienststatus nicht verfügbar",
        "Enabled": "Aktiviert",
        "Disabled": "Deaktiviert",
        "No controller or service unavailable": "Kein Adapter oder Dienst nicht verfügbar",
        "Panel enabled": "Leiste aktiviert",
        "No outputs found": "QuickShell erkennt keine Bildschirme",
        "Configuration errors reported": "Hyprland meldet Konfigurationsfehler",
        "Panel hidden in settings": "Leiste in den Einstellungen ausgeblendet",
        "Shell IPC did not answer": "Shell-IPC hat nicht geantwortet",
        "Panel files complete": "Alle Shell-Dateien sind vorhanden",
        "Missing shell files: {count}": "Fehlende Shell-Dateien: {count}",
        "Install manifest unavailable": "Installationsmanifest nicht verfügbar",
        "Panel recovered": "Leiste wiederhergestellt",
        "Run repair as the desktop user": "Reparatur als Desktop-Benutzer ausführen",
        "No matching copy for {count} files": "Keine passende Kopie für {count} Dateien",
        "Could not restore {count} files": "{count} Dateien konnten nicht wiederhergestellt werden",
        "Cannot recover without an active Hyprland session": "Wiederherstellung erfordert eine aktive Hyprland-Sitzung",
        "Could not start QuickShell": "QuickShell konnte nicht gestartet werden",
        "Could not prove that the panel is enabled": "Konnte nicht bestätigen, dass die Leiste aktiv ist",
        "Restored files: {count}": "Wiederhergestellte Dateien: {count}",
        "To recover the panel: cajlatland doctor --repair-panel":
            "Leiste wiederherstellen: cajlatland doctor --repair-panel",
    },
    "es": {
        "Version not recorded": "Versión instalada no registrada",
        "Program missing": "Programa no encontrado",
        "No active session": "No hay sesión activa",
        "Choose a Hyprland session": "Ejecuta el comando desde una sesión de Hyprland",
        "Running": "En ejecución",
        "Not running": "Detenido",
        "Not installed": "No instalado",
        "Failed": "Error del servicio",
        "Service inactive": "Servicio inactivo",
        "Service status unavailable": "Estado del servicio no disponible",
        "Enabled": "Activado",
        "Disabled": "Desactivado",
        "No controller or service unavailable": "Sin adaptador o servicio no disponible",
        "Panel enabled": "Panel activado",
        "No outputs found": "QuickShell no detecta pantallas conectadas",
        "Configuration errors reported": "Hyprland informa de errores de configuración",
        "Panel hidden in settings": "Panel oculto en los ajustes",
        "Shell IPC did not answer": "El IPC del shell no respondió",
        "Panel files complete": "Todos los archivos del shell están completos",
        "Missing shell files: {count}": "Faltan archivos del shell: {count}",
        "Install manifest unavailable": "Manifiesto de instalación no disponible",
        "Panel recovered": "Panel recuperado",
        "Run repair as the desktop user": "Ejecuta la reparación como el usuario del escritorio",
        "No matching copy for {count} files": "No hay copia coincidente para {count} archivos",
        "Could not restore {count} files": "No se pudieron restaurar {count} archivos",
        "Cannot recover without an active Hyprland session": "No se puede recuperar sin una sesión activa de Hyprland",
        "Could not start QuickShell": "No se pudo iniciar QuickShell",
        "Could not prove that the panel is enabled": "No se pudo confirmar que el panel esté activado",
        "Restored files: {count}": "Archivos restaurados: {count}",
        "To recover the panel: cajlatland doctor --repair-panel":
            "Para recuperar el panel: cajlatland doctor --repair-panel",
    },
}


def detect_language():
    state_root = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    settings_file = state_root / "quickshell" / "settings.json"
    try:
        lang = str(json.loads(settings_file.read_text(encoding="utf-8")).get("language", "")).strip().lower()
        if lang in SUPPORTED_LANGS:
            return lang
    except (OSError, ValueError):
        pass
    for var in ("LC_ALL", "LC_MESSAGES", "LANG"):
        raw = os.environ.get(var, "")
        code = raw.split(".")[0].split("_")[0].split("-")[0].lower()
        if code in SUPPORTED_LANGS:
            return code
    default_language = locale.getlocale()[0] or ""
    code = default_language.split("_")[0].lower()
    return code if code in SUPPORTED_LANGS else "en"


def run(*command, env=None, timeout=2, binary=False):
    try:
        return subprocess.run(command, env=env, timeout=timeout, capture_output=True,
                              text=not binary, errors=None if binary else "replace", check=False)
    except (OSError, subprocess.SubprocessError):
        return None


def result_text(result):
    return result.stdout.strip() if result is not None and result.returncode == 0 else ""


def json_output(result, expected):
    try:
        parsed = json.loads(result_text(result))
    except ValueError:
        return expected()
    return parsed if isinstance(parsed, expected) else expected()


def read_lines(path):
    try:
        return path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeError):
        return []


def detect_hardware():
    def read_sys(path):
        try:
            return Path(path).read_text(encoding="utf-8", errors="ignore").strip()
        except OSError:
            return ""

    gpus = []
    for card in sorted(Path("/sys/class/drm").glob("card[0-9]/device/vendor")):
        vendor = read_sys(card).lower()
        name = {"0x10de": "nvidia", "0x8086": "intel", "0x1002": "amd"}.get(vendor)
        if name and name not in gpus:
            gpus.append(name)

    dmi = " ".join(read_sys(p).lower() for p in (
        "/sys/class/dmi/id/sys_vendor",
        "/sys/class/dmi/id/product_name",
        "/sys/class/dmi/id/board_vendor",
        "/sys/hypervisor/type",
    ))
    is_vm = any(m in dmi for m in ("qemu", "kvm", "virtualbox", "innotek", "vmware", "bochs", "parallels", "xen", "hyper-v"))
    has_battery = any(
        Path(f"/sys/class/power_supply/{name}/capacity").exists()
        for name in ("BAT0", "BAT1", "BAT2", "BATT", "macsmc-battery", "qcom-battmgr-bat")
    )
    touchpad = False
    for cap in Path("/sys/class/input").glob("event*/device/name"):
        if "touchpad" in read_sys(cap).lower() or "trackpad" in read_sys(cap).lower():
            touchpad = True
            break

    wall = "awww" if shutil.which("awww") else ("swww" if shutil.which("swww") else "")
    return {
        "arch": platform.machine(),
        "form_factor": "vm" if is_vm else ("laptop" if has_battery else "desktop"),
        "vm": is_vm,
        "gpu": gpus,
        "battery": has_battery,
        "touchpad": touchpad,
        "wallpaper_daemon": wall,
    }


def checksum(data):
    return hashlib.sha256(data).hexdigest()


class Doctor:
    def __init__(self, language):
        self.language = language if language in SUPPORTED_LANGS else "en"
        self.home = Path.home().resolve()
        state = os.environ.get("XDG_STATE_HOME") or self.home / ".local/state"
        self.state = Path(state) / "cajlatland"
        self.versions = read_lines(self.state / "version")
        self.config = self.home / SHELL_FILES / "shell.qml"
        self.env = os.environ.copy()
        runtime = self.env.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        if os.path.isdir(runtime):
            self.env["XDG_RUNTIME_DIR"] = runtime
        self.instance, self.multiple = self.find_session()

    def translate(self, message, **values):
        table = MESSAGES.get(self.language, {})
        localized = table.get(message, message)
        return localized.format(**values)

    def find_session(self):
        instances = json_output(run("hyprctl", "-j", "instances", env=self.env), list)
        valid = [item for item in instances if isinstance(item, dict)
                 and isinstance(item.get("instance"), str) and isinstance(item.get("wl_socket"), str)
                 and item["instance"] and item["wl_socket"]]
        signature = self.env.get("HYPRLAND_INSTANCE_SIGNATURE")
        display = self.env.get("WAYLAND_DISPLAY")
        if signature:
            valid = [item for item in valid if item["instance"] == signature]
        elif display:
            valid = [item for item in valid if item["wl_socket"] == display]
        if len(valid) != 1:
            return "", len(valid) > 1
        self.env.update(HYPRLAND_INSTANCE_SIGNATURE=valid[0]["instance"],
                        WAYLAND_DISPLAY=valid[0]["wl_socket"])
        return valid[0]["instance"], False

    def ipc(self, target, verb):
        return json_output(run("qs", "ipc", "-p", str(self.config), "call", target, verb,
                               env=self.env), dict)

    def shell_running(self):
        return bool(json_output(run("qs", "list", "-p", str(self.config), "-j", env=self.env), list))

    def manifest(self):
        files = {}
        for line in read_lines(self.state / "home.manifest"):
            digest, _, name = line.partition("\t")
            rel = PurePosixPath(name)
            if (not re.fullmatch(r"[a-f0-9]{64}", digest) or ".." in rel.parts
                    or SHELL_FILES not in rel.parents):
                continue
            files[rel] = digest
        return files

    def missing(self, files):
        return {rel: digest for rel, digest in files.items() if not (self.home / rel).is_file()}

    def report(self):
        rows = []
        labels = LABELS.get(self.language, {})

        def add(name, status, message, version="", **values):
            rows.append({"name": labels.get(name, name),
                         "status": status, "message": self.translate(message, **values),
                         "version": version})

        def service(name, unit, user):
            scope = ("--user",) if user else ()
            values = dict(line.split("=", 1) for line in result_text(run(
                "systemctl", *scope, "show", "-p", "LoadState", "-p", "ActiveState", unit,
                env=self.env)).splitlines() if "=" in line)
            if values.get("LoadState") == "not-found":
                add(name, "info", "Not installed")
            elif values.get("ActiveState") == "active":
                add(name, "ok", "Running")
            elif values.get("ActiveState") == "failed":
                add(name, "warning", "Failed")
            elif values.get("ActiveState"):
                add(name, "info", "Service inactive")
            else:
                add(name, "info", "Service status unavailable")

        installed = self.versions[0] if self.versions and re.fullmatch(VERSION, self.versions[0]) else ""
        add("Cajlatland", "ok" if installed else "info", "" if installed else "Version not recorded", installed)
        if self.instance:
            info = json_output(run("hyprctl", "-i", self.instance, "-j", "version", env=self.env), dict)
            version = info.get("tag") or info.get("version")
            version = version if isinstance(version, str) and re.fullmatch(VERSION, version) else ""
            errors = result_text(run("hyprctl", "-i", self.instance, "configerrors", env=self.env))
            add("Hyprland", "warning" if errors else "ok",
                "Configuration errors reported" if errors else "Running", version)
        else:
            add("Hyprland", "warning", "Choose a Hyprland session" if self.multiple else "No active session")
        version = re.search(rf"\bQuickshell\s+({VERSION})(?=\s|$)", result_text(run("qs", "--version")))
        running = bool(self.instance and self.shell_running())
        add("QuickShell", "ok" if running else "warning",
            "Running" if running else "Not running" if shutil.which("qs") else "Program missing",
            version.group(1) if version else "")
        files = self.manifest()
        missing = len(self.missing(files)) + int(SHELL_FILES / "shell.qml" not in files and not self.config.is_file())
        if missing:
            add("Shell files", "warning", "Missing shell files: {count}", count=missing)
        else:
            add("Shell files", "ok" if files else "info",
                "Panel files complete" if files else "Install manifest unavailable")
        panel = self.ipc("bar", "state") if running else {}
        if panel.get("ready") is True and isinstance(panel.get("hidden"), bool):
            hidden = panel["hidden"]
            no_outputs = panel.get("outputs") == 0
            add("Panel", "warning" if hidden or no_outputs else "ok",
                "No outputs found" if no_outputs else "Panel hidden in settings" if hidden else "Panel enabled")
        else:
            add("Panel", "info" if running else "warning",
                "Shell IPC did not answer" if running else "Not running")

        service("Switcher", "cajlatland-switcher.service", True)
        service("Screen sharing portal", "xdg-desktop-portal-hyprland.service", True)
        service("Audio", "pipewire.service", True)
        wifi = result_text(run("nmcli", "-t", "-f", "WIFI", "general"))
        if wifi in ("enabled", "disabled"):
            add("Wi-Fi", "ok" if wifi == "enabled" else "info", "Enabled" if wifi == "enabled" else "Disabled")
        else:
            service("Wi-Fi", "NetworkManager.service", False)
        power = re.search(r"^\s*Powered:\s+(yes|no)\s*$", result_text(run("bluetoothctl", "show")), re.M)
        if power:
            add("Bluetooth", "ok" if power[1] == "yes" else "info", "Enabled" if power[1] == "yes" else "Disabled")
        else:
            add("Bluetooth", "info", "No controller or service unavailable")

        # Keep command output, display/host identifiers, profile names and paths
        # out of support reports. Only version tokens and these fixed messages leave.
        heading = HEADINGS.get(self.language, HEADINGS["en"])
        report = "\n".join([heading] + [
            " · ".join(row[key] for key in ("name", "version", "message") if row[key]) for row in rows
        ])
        return {"ok": True, "checks": rows, "report": report,
                "hardware": detect_hardware(),
                "needsRepair": bool(missing or not running or panel.get("hidden") is True)}

    def find_copy(self, rel, digest):
        repo = Path(self.versions[2]) if len(self.versions) > 2 and self.versions[2] else None
        if repo is not None and repo.is_absolute():
            copy = self.match_file(repo / "home" / rel, digest)
            if copy:
                return copy
            tree = self.versions[3] if len(self.versions) > 3 else ""
            if re.fullmatch(r"[a-f0-9]{40,64}", tree):
                name = f"home/{rel}"
                obj = run("git", "-C", str(repo), "show", f"{tree}:{name}", binary=True)
                if obj is not None and obj.returncode == 0 and checksum(obj.stdout) == digest:
                    mode = result_text(run("git", "-C", str(repo), "ls-tree", tree, "--", name))
                    return obj.stdout, 0o755 if mode.startswith("100755 ") else 0o644
        for backup in sorted((self.state / "backups").glob("*"), reverse=True):
            copy = self.match_file(backup / "home" / rel, digest)
            if copy:
                return copy
        return None

    @staticmethod
    def match_file(path, digest):
        try:
            if not path.is_file() or path.is_symlink():
                return None
            data = path.read_bytes()
            if checksum(data) == digest:
                return data, 0o755 if path.stat().st_mode & stat.S_IXUSR else 0o644
        except OSError:
            pass
        return None

    def restore_missing(self):
        if not (self.state / "home.manifest").is_file():
            return 0, 0, 0
        try:
            with (self.state / "manifest.lock").open("a") as lock:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return self.restore_files()
        except OSError:
            return 0, 0, 1

    def restore_files(self):
        restored = unavailable = failed = 0
        for rel, digest in self.missing(self.manifest()).items():
            target = self.home / rel
            try:
                # Do not replace existing entries (including broken symlinks)
                # or restore through a directory symlink.
                if target.is_symlink() or target.parent.resolve() != target.parent:
                    failed += 1
                    continue
                copy = self.find_copy(rel, digest)
                if copy is None:
                    unavailable += 1
                    continue
                data, mode = copy
                target.parent.mkdir(parents=True, exist_ok=True)
                with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".cajlatland-repair-") as temp:
                    temp.write(data)
                    temp.flush()
                    os.fchmod(temp.fileno(), mode)
                    try:
                        os.link(temp.name, target)
                    except FileExistsError:
                        if not target.is_file() or target.is_symlink():
                            failed += 1
                    else:
                        restored += 1
            except (OSError, RuntimeError):
                failed += 1
        return restored, unavailable, failed

    def repair_panel(self):
        def error(message, restored=0, **values):
            return {"ok": False, "error": self.translate(message, **values), "restored": restored}

        if os.getuid() == 0:
            return error("Run repair as the desktop user")
        restored, unavailable, failed = self.restore_missing()
        if failed:
            return error("Could not restore {count} files", restored, count=failed)
        if unavailable:
            return error("No matching copy for {count} files", restored, count=unavailable)
        if not self.config.is_file():
            return error("Install manifest unavailable", restored)
        if not self.instance:
            return error("Cannot recover without an active Hyprland session", restored)
        if not shutil.which("qs"):
            return error("Program missing", restored)

        if not self.shell_running():
            command = shlex.join(["qs", "-n", "-d", "-p", str(self.config)])
            result = run("hyprctl", "-i", self.instance, "dispatch",
                         f"hl.dsp.exec_cmd({json.dumps(command, ensure_ascii=False)})", env=self.env)
            if result_text(result) != "ok":
                return error("Could not start QuickShell", restored)
        elif restored:
            run("qs", "ipc", "-p", str(self.config), "call", "shell", "reload", env=self.env)

        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            panel = self.ipc("bar", "state")
            if panel.get("ready") is True:
                if panel.get("hidden") is False and panel.get("outputs") != 0:
                    return {"ok": True, "message": self.translate("Panel recovered"), "restored": restored}
                if panel.get("hidden") is True:
                    self.ipc("bar", "show")
            time.sleep(0.25)
        return error("Could not prove that the panel is enabled", restored)


def main():
    parser = argparse.ArgumentParser(prog="cajlatland doctor")
    parser.add_argument("--json", action="store_true", help="print machine-readable diagnostics")
    parser.add_argument("--repair-panel", action="store_true", help="restore missing files and show the panel")
    parser.add_argument("--language", choices=SUPPORTED_LANGS)
    options = parser.parse_args()
    doctor = Doctor(options.language or detect_language())
    result = doctor.repair_panel() if options.repair_panel else doctor.report()
    if options.json:
        print(json.dumps(result, ensure_ascii=False))
    elif options.repair_panel:
        print(result.get("message") or result["error"])
        print(doctor.translate("Restored files: {count}", count=result.get("restored", 0)))
    else:
        print(result["report"])
        if result["needsRepair"]:
            print(doctor.translate("To recover the panel: cajlatland doctor --repair-panel"))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
