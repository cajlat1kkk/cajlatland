"""Cajlatland's liquid surface, desktop actions, and 7-Zip integration for Nautilus."""

import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, GObject, Gtk, Nautilus

EXTENSION_DIR = Path(__file__).resolve().parent
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "quickshell"
SETTINGS_FILE = STATE_DIR / "settings.json"
STATE_FILE = STATE_DIR / "state.json"

ARCHIVE_SUFFIXES = (
    ".7z", ".zip", ".rar", ".tar", ".gz", ".tgz", ".xz", ".txz", ".bz2", ".tbz2", ".zst", ".tzst", ".iso"
)
IMAGE_SUFFIXES = (".png", ".jpg", ".jpeg", ".webp", ".avif", ".bmp")
TERMINAL_EDITORS = ("nvim", "vim", "vi", "nano", "hx", "helix", "micro", "emacs")

GROUNDS_DARK = {
    "classic": ((13, 12, 11), "none", 0),
    "glass": ((20, 18, 16), "blur(16px)", 0.06),
    "liquid": ((16, 15, 13), "blur(24px)", 0.10),
}
GROUNDS_LIGHT = {
    "classic": ((245, 242, 238), "none", 0),
    "glass": ((236, 231, 225), "blur(16px)", 0.08),
    "liquid": ((245, 242, 238), "blur(24px)", 0.12),
}
SUPPORTED_LANGS = ("en", "ru", "fr", "de", "es")
STRINGS = {
    "en": {
        "appearance": "Appearance settings…",
        "compress": "Compress to .{kind}",
        "extract_here": "Extract here",
        "extract_folder": "Extract to folder",
        "open_terminal": "Open in Kitty",
        "open_editor": "Open in Editor",
        "copy_path": "Copy path",
        "set_wallpaper": "Set as wallpaper",
        "set_lock_wallpaper": "Set as lock screen",
    },
    "ru": {
        "appearance": "Параметры оформления…",
        "compress": "Сжать в .{kind}",
        "extract_here": "Распаковать сюда",
        "extract_folder": "Распаковать в папку",
        "open_terminal": "Открыть в Kitty",
        "open_editor": "Открыть в редакторе",
        "copy_path": "Копировать путь",
        "set_wallpaper": "Установить как обои",
        "set_lock_wallpaper": "Установить на экран блокировки",
    },
    "fr": {
        "appearance": "Paramètres d'apparence…",
        "compress": "Compresser en .{kind}",
        "extract_here": "Extraire ici",
        "extract_folder": "Extraire dans un dossier",
        "open_terminal": "Ouvrir dans Kitty",
        "open_editor": "Ouvrir dans l'éditeur",
        "copy_path": "Copier le chemin",
        "set_wallpaper": "Définir comme fond d'écran",
        "set_lock_wallpaper": "Définir sur l'écran de verrouillage",
    },
    "de": {
        "appearance": "Darstellungseinstellungen…",
        "compress": "In .{kind} komprimieren",
        "extract_here": "Hier entpacken",
        "extract_folder": "In Ordner entpacken",
        "open_terminal": "In Kitty öffnen",
        "open_editor": "Im Editor öffnen",
        "copy_path": "Pfad kopieren",
        "set_wallpaper": "Als Hintergrundbild festlegen",
        "set_lock_wallpaper": "Für Sperrbildschirm festlegen",
    },
    "es": {
        "appearance": "Ajustes de apariencia…",
        "compress": "Comprimir en .{kind}",
        "extract_here": "Extraer aquí",
        "extract_folder": "Extraer en una carpeta",
        "open_terminal": "Abrir en Kitty",
        "open_editor": "Abrir en el editor",
        "copy_path": "Copiar ruta",
        "set_wallpaper": "Establecer como fondo",
        "set_lock_wallpaper": "Establecer en pantalla de bloqueo",
    },
}


def current_language():
    try:
        data = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
        lang = str(data.get("language", "")).strip().lower()
        if lang in SUPPORTED_LANGS:
            return lang
    except (OSError, ValueError):
        pass
    for raw in (*GLib.get_language_names(), os.environ.get("LC_ALL", ""), os.environ.get("LANG", "")):
        code = raw.split(".")[0].split("_")[0].split("-")[0].lower()
        if code in SUPPORTED_LANGS:
            return code
    return "en"


def is_light_theme():
    try:
        state = json.loads(STATE_FILE.read_text(encoding="utf-8"))
        return isinstance(state, dict) and state.get("activeTheme") in ("catppuccin_latte", "graphite_light")
    except (OSError, ValueError):
        return False


def appearance(settings):
    style = settings.get("fileManagerGround", "liquid")
    if not isinstance(style, str) or style not in GROUNDS_DARK:
        style = "liquid"
    opacity = settings.get("fileManagerOpacity", 72)
    if type(opacity) is not int:
        opacity = 72
    return style, max(50, min(95, opacity)), settings.get("fileManagerSidebarShade") is not False, is_light_theme()


def build_css(template, style, opacity, shade_sidebar, light):
    table = GROUNDS_LIGHT if light else GROUNDS_DARK
    (red, green, blue), blur, edge = table[style]
    classic = style == "classic"
    opacity = 1.0 if classic else opacity / 100
    if light:
        sidebar = "rgba(236, 231, 225, 0.96)" if classic else "rgba(236, 231, 225, 0.72)"
        text, muted, popover = "#1A1816", "#5C5650", "#FFFFFF"
        border, hover = "rgba(20, 18, 16, 0.08)", "rgba(20, 18, 16, 0.05)"
        accent, accent_text = "#C88D5D", "#FFFFFF"
    else:
        sidebar = "rgba(26, 24, 22, 0.96)" if classic else "rgba(20, 18, 16, 0.66)"
        text, muted, popover = "#EDE8E3", "#9A938C", "#1D1A17"
        border, hover = "rgba(255, 255, 255, 0.06)", "rgba(255, 255, 255, 0.04)"
        accent, accent_text = "#E8B98A", "#141210"
    return (template
            .replace("CAJLATLAND_GROUND", f"rgba({red}, {green}, {blue}, {opacity})")
            .replace("CAJLATLAND_SIDEBAR", sidebar if shade_sidebar else "transparent")
            .replace("CAJLATLAND_BLUR", blur)
            .replace("CAJLATLAND_EDGE", str(edge))
            .replace("CAJLATLAND_TEXT", text)
            .replace("CAJLATLAND_MUTED", muted)
            .replace("CAJLATLAND_POPOVER", popover)
            .replace("CAJLATLAND_BORDER", border)
            .replace("CAJLATLAND_HOVER", hover)
            .replace("CAJLATLAND_ACCENT_TEXT", accent_text)
            .replace("CAJLATLAND_ACCENT", accent))


def find_editor():
    for env_name in ("VISUAL", "EDITOR"):
        raw = os.environ.get(env_name, "").strip()
        if raw:
            parts = shlex.split(raw)
            if parts and shutil.which(parts[0]):
                return parts
    for candidate in ("code", "zed", "codium", "kate", "gnome-text-editor", "nvim", "vim", "nano"):
        if shutil.which(candidate):
            return [candidate]
    return None


def is_archive(path):
    lower = path.lower()
    return any(lower.endswith(suffix) for suffix in ARCHIVE_SUFFIXES)


def is_image(path):
    return Path(path).suffix.lower() in IMAGE_SUFFIXES


class CajlatlandFiles(GObject.GObject, Nautilus.MenuProvider):
    def __init__(self):
        super().__init__()
        self.display = Gdk.Display.get_default()
        if self.display is not None:
            self.css = Gtk.CssProvider()
            self.template = (EXTENSION_DIR / "cajlatland-liquid.css").read_text(encoding="utf-8")
            self.applied = None
            self.refresh_id = 0
            Gtk.StyleContext.add_provider_for_display(self.display, self.css, Gtk.STYLE_PROVIDER_PRIORITY_USER + 1)
            self.reload_appearance()
            try:
                self.monitor = Gio.File.new_for_path(str(STATE_DIR)).monitor_directory(
                    Gio.FileMonitorFlags.WATCH_MOVES, None
                )
                self.monitor.connect("changed", self.settings_changed)
            except GLib.Error:
                self.monitor = None

    def settings_changed(self, _monitor, file, other_file, _event):
        watched = {SETTINGS_FILE.name, STATE_FILE.name}
        if not any(path and path.get_basename() in watched for path in (file, other_file)):
            return
        if not self.refresh_id:
            self.refresh_id = GLib.timeout_add(80, self.reload_appearance)

    def reload_appearance(self):
        self.refresh_id = 0
        try:
            settings = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
        except FileNotFoundError:
            settings = {}
        except (OSError, ValueError):
            return GLib.SOURCE_REMOVE
        current = appearance(settings if isinstance(settings, dict) else {})
        if current != self.applied:
            light = current[3]
            Adw.StyleManager.get_for_display(self.display).set_color_scheme(
                Adw.ColorScheme.PREFER_LIGHT if light else Adw.ColorScheme.FORCE_DARK
            )
            self.css.load_from_string(build_css(self.template, *current))
            self.applied = current
        return GLib.SOURCE_REMOVE

    def get_background_items(self, folder):
        strings = STRINGS[current_language()]
        items = []
        folder_path = folder.get_location().get_path() if folder and folder.get_location() else None
        if folder_path and shutil.which("kitty"):
            term_item = Nautilus.MenuItem(
                name="CajlatlandFiles::BackgroundKitty",
                label=strings["open_terminal"],
            )
            term_item.connect("activate", self.open_kitty, folder_path)
            items.append(term_item)
        if shutil.which("qs"):
            entry = Nautilus.MenuItem(
                name="CajlatlandFiles::Appearance",
                label=strings["appearance"],
            )
            entry.connect("activate", self.open_appearance)
            items.append(entry)
        return items

    def open_appearance(self, _entry):
        subprocess.Popen(["qs", "ipc", "call", "settings", "fileManager"], start_new_session=True)

    def open_kitty(self, _entry, directory):
        subprocess.Popen(["kitty", "--directory", directory], start_new_session=True)

    def open_editor(self, _entry, editor_cmd, paths):
        base = Path(editor_cmd[0]).name
        if base in TERMINAL_EDITORS and shutil.which("kitty"):
            cmd = ["kitty", "-e", *editor_cmd, *paths]
        else:
            cmd = [*editor_cmd, *paths]
        subprocess.Popen(cmd, start_new_session=True)

    def copy_paths(self, _entry, paths):
        text = "\n".join(paths)
        proc = subprocess.Popen(["wl-copy"], stdin=subprocess.PIPE, start_new_session=True)
        if proc.stdin:
            proc.stdin.write(text.encode("utf-8"))
            proc.stdin.close()

    def set_desktop_wallpaper(self, _entry, path):
        subprocess.Popen(["qs", "ipc", "call", "wallpaper", "set", path], start_new_session=True)

    def set_lock_wallpaper(self, _entry, path):
        try:
            STATE_DIR.mkdir(parents=True, exist_ok=True)
            data = {}
            if SETTINGS_FILE.is_file():
                parsed = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
                if isinstance(parsed, dict):
                    data = parsed
            data["lockWallpaper"] = path
            data["lockMusicGround"] = "wallpaper"
            fd, tmp_name = tempfile.mkstemp(dir=STATE_DIR, prefix=".settings-", suffix=".json")
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(data, handle, indent=2, ensure_ascii=False)
                handle.write("\n")
            os.replace(tmp_name, SETTINGS_FILE)
        except (OSError, ValueError):
            pass

    def get_file_items(self, files):
        paths = [file.get_location().get_path() for file in files if file.get_location()]
        if not paths or not all(paths):
            return []
        strings = STRINGS[current_language()]
        items = []

        if len(paths) == 1 and os.path.isdir(paths[0]) and shutil.which("kitty"):
            term_item = Nautilus.MenuItem(
                name="CajlatlandFiles::DirKitty",
                label=strings["open_terminal"],
            )
            term_item.connect("activate", self.open_kitty, paths[0])
            items.append(term_item)

        if all(os.path.isfile(p) for p in paths):
            editor_cmd = find_editor()
            if editor_cmd:
                editor_item = Nautilus.MenuItem(
                    name="CajlatlandFiles::OpenEditor",
                    label=strings["open_editor"],
                )
                editor_item.connect("activate", self.open_editor, editor_cmd, paths)
                items.append(editor_item)

        if len(paths) == 1 and os.path.isfile(paths[0]) and is_image(paths[0]):
            if shutil.which("qs"):
                wall_item = Nautilus.MenuItem(
                    name="CajlatlandFiles::SetWallpaper",
                    label=strings["set_wallpaper"],
                )
                wall_item.connect("activate", self.set_desktop_wallpaper, paths[0])
                items.append(wall_item)
            lock_item = Nautilus.MenuItem(
                name="CajlatlandFiles::SetLockWallpaper",
                label=strings["set_lock_wallpaper"],
            )
            lock_item.connect("activate", self.set_lock_wallpaper, paths[0])
            items.append(lock_item)

        if shutil.which("wl-copy"):
            copy_item = Nautilus.MenuItem(
                name="CajlatlandFiles::CopyPath",
                label=strings["copy_path"],
            )
            copy_item.connect("activate", self.copy_paths, paths)
            items.append(copy_item)

        parents = {Path(path).parent for path in paths}
        if len(parents) == 1 and all(Path(path).name for path in paths) and shutil.which("7z"):
            menu = Nautilus.Menu()
            root = Nautilus.MenuItem(name="CajlatlandFiles::7Zip", label="7-Zip")
            root.set_submenu(menu)
            for kind in ("7z", "zip"):
                entry = Nautilus.MenuItem(
                    name=f"CajlatlandFiles::{kind}",
                    label=strings["compress"].format(kind=kind),
                )
                entry.connect("activate", self.archive, kind, paths)
                menu.append_item(entry)
            if len(paths) == 1 and os.path.isfile(paths[0]) and is_archive(paths[0]):
                for mode, key in (("extract-here", "extract_here"), ("extract-folder", "extract_folder")):
                    ext_item = Nautilus.MenuItem(
                        name=f"CajlatlandFiles::{mode}",
                        label=strings[key],
                    )
                    ext_item.connect("activate", self.archive, mode, paths)
                    menu.append_item(ext_item)
            items.append(root)

        return items

    def archive(self, _entry, kind, paths):
        subprocess.Popen(
            ["/usr/bin/python3", str(EXTENSION_DIR / "cajlatland-archive"), kind, *paths],
            start_new_session=True,
        )
