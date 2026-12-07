"""Import a local file selected by the Cajlatland wallpaper dialog."""
import itertools
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
from urllib.parse import unquote, urlsplit

from theme_manager import IMAGE_EXTENSIONS, STATE_DIR, WALLPAPERS_DIR

SUPPORTED_LANGS = ("en", "ru", "fr", "de", "es")
MESSAGES = {
    "en": {
        "local_file": "Select a local file",
        "bad_image": "Select a PNG, JPEG or WebP image",
        "fallback": "Wallpaper",
        "failed": "Could not add wallpaper. {error}",
    },
    "ru": {
        "local_file": "Выберите локальный файл",
        "bad_image": "Выберите изображение PNG, JPEG или WebP",
        "fallback": "Обои",
        "failed": "Не удалось добавить обои. {error}",
    },
    "fr": {
        "local_file": "Sélectionnez un fichier local",
        "bad_image": "Sélectionnez une image PNG, JPEG ou WebP",
        "fallback": "Fond d'écran",
        "failed": "Impossible d'ajouter le fond d'écran. {error}",
    },
    "de": {
        "local_file": "Lokale Datei auswählen",
        "bad_image": "PNG-, JPEG- oder WebP-Bild auswählen",
        "fallback": "Hintergrundbild",
        "failed": "Hintergrundbild konnte nicht hinzugefügt werden. {error}",
    },
    "es": {
        "local_file": "Selecciona un archivo local",
        "bad_image": "Selecciona una imagen PNG, JPEG o WebP",
        "fallback": "Fondo",
        "failed": "No se pudo añadir el fondo de pantalla. {error}",
    },
}


def detect_language():
    settings_path = Path(STATE_DIR) / "settings.json"
    try:
        data = json.loads(settings_path.read_text(encoding="utf-8"))
        lang = str(data.get("language", "")).strip().lower()
        if lang in SUPPORTED_LANGS:
            return lang
    except (OSError, ValueError):
        pass
    for var in ("CAJLATLAND_LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"):
        raw = os.environ.get(var, "")
        code = raw.split(".")[0].split("_")[0].split("-")[0].lower()
        if code in SUPPORTED_LANGS:
            return code
    return "en"


def import_picture(url, strings=None):
    if strings is None:
        strings = MESSAGES[detect_language()]
    selected = urlsplit(url)
    if selected.scheme != "file" or selected.netloc not in ("", "localhost"):
        raise ValueError(strings["local_file"])
    source = Path(unquote(selected.path)).resolve(strict=True)
    if source.suffix.lower() not in IMAGE_EXTENSIONS or not source.is_file():
        raise ValueError(strings["bad_image"])
    library = Path(WALLPAPERS_DIR).resolve()
    if source.is_relative_to(library):
        return source
    legacy_folder = library / "Мои обои"
    folder = legacy_folder if legacy_folder.is_dir() else (library / "Custom")
    folder.mkdir(parents=True, exist_ok=True)
    name = source.stem.lstrip(".") or strings["fallback"]
    with tempfile.NamedTemporaryFile(dir=folder, prefix=".import-") as temp:
        with source.open("rb") as src:
            shutil.copyfileobj(src, temp)
        temp.flush()
        for number in itertools.count(1):
            suffix = "" if number == 1 else f" ({number})"
            target = folder / f"{name}{suffix}{source.suffix}"
            try:
                os.link(temp.name, target)
                return target
            except FileExistsError:
                continue


if __name__ == "__main__":
    strings = MESSAGES[detect_language()]
    try:
        print(import_picture(sys.argv[1], strings))
    except (ValueError, OSError) as error:
        print(strings["failed"].format(error=error), file=sys.stderr)
        sys.exit(1)
