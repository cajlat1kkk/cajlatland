"""Modern Libadwaita interface for Cajlatland Switcher."""
import configparser
import json
import os
import sqlite3
import subprocess
import tempfile
import tomllib
from pathlib import Path

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk

import excluded

UNIT = "cajlatland-switcher.service"
REPO = "https://github.com/cajlat1kkk/cajlatland-switcher"
CAJLATLAND_REPO = "https://github.com/cajlat1kkk/cajlatland"
CONFIG_PATH = (
    Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    / "cajlatland-switcher"
    / "switcher.ini"
)
STATE_DB = (
    Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
    / "cajlatland-switcher"
    / "exceptions.sqlite3"
)
SHELL_SETTINGS = (
    Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
    / "quickshell"
    / "settings.json"
)
ENGINE_BIN = (
    Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    / "cajlatland-switcher"
    / "build"
    / "release"
    / "cajlatland-switcher"
)
ICON_PATH = Path(__file__).with_name("integration") / "cajlatland-switcher.svg"

try:
    with Path(__file__).with_name("Cargo.toml").open("rb") as manifest:
        VERSION = tomllib.load(manifest)["package"]["version"]
except FileNotFoundError:
    VERSION = "0.1.0"

LANGUAGES = [
    ("en", "EN", "English"),
    ("ru", "RU", "Русский"),
    ("fr", "FR", "Français"),
    ("de", "DE", "Deutsch"),
    ("es", "ES", "Español"),
]
SUPPORTED_LANGS = {code for code, _, _ in LANGUAGES}

STRINGS = {
    "en": {
        "about_tip": "About",
        "about_comments": "Offline layout auto-switching (US ↔ Cyrillic) and careful typo correction for Hyprland with a full wordform lexicon and n-gram model.",
        "hero_sub": "Universal Hyprland input · US ↔ RU · 1.6M wordforms",
        "status_on": "● Active",
        "status_paused": "● Paused",
        "status_off": "● Off",
        "pause": "Pause",
        "resume": "Resume",
        "master_tip": "Enable or stop the service",
        "toast_enabled": "Auto-switching enabled",
        "toast_stopped": "Service stopped",
        "toast_resumed": "Auto-switching resumed",
        "toast_paused": "Auto-switching paused",
        "toast_pause_err": "Could not update pause state",
        "play_title": "Input test",
        "play_sub": "Type a word in the wrong layout and press Space — or click a sample below.",
        "clear": "Clear",
        "gestures_title": "Controls and quick undo",
        "g_switch_t": "Switch layout",
        "g_switch_s": "Short tap without holding",
        "g_double_t": "Undo or convert",
        "g_double_s": "Undoes replacement, or converts the last word / selection",
        "g_pause_t": "Pause auto-switching",
        "g_pause_s": "Temporarily pauses automatic replacements",
        "g_undo_t": "Undo + self-learning",
        "g_undo_s": "1st undo ignores for session, 2nd ignores permanently",
        "tab_overview": "Overview",
        "tab_settings": "Settings",
        "tab_exceptions": "Exceptions",
        "corr_title": "Auto-correction",
        "corr_desc": "The offline model checks both layouts when a word ends with Space.",
        "gest_title": "Shift gestures",
        "gest_desc": "Holding Shift for uppercase letters and shortcuts works normally.",
        "opt_layout_t": "Fix keyboard layout",
        "opt_layout_s": "US ↔ Cyrillic auto-switching with wordforms, n-grams and short-word lookback",
        "opt_typos_t": "Fix typos",
        "opt_typos_s": "Careful correction of obvious typos without breaking inflections or slang",
        "opt_single_t": "Single Shift — switch layout",
        "opt_single_s": "Instant layout toggle on a short tap",
        "opt_double_t": "Double Shift — undo and convert",
        "opt_double_s": "Undoes auto-replacement or converts the last word / selection",
        "opt_chord_t": "Both Shifts — pause auto-switching",
        "opt_chord_s": "Press left and right Shift together",
        "learn_title": "Self-learning",
        "learn_desc": "Undone words are stored locally as HMAC hashes (plain text is never saved).",
        "learn_row": "Learned exceptions",
        "reset": "Reset",
        "learn_empty": "List is empty — undone words will appear here automatically",
        "learn_counts": "Permanent words: {perm}  ·  Watching (1 undo): {pend}",
        "reset_heading": "Reset learned exceptions?",
        "reset_body": "All words learned after undoing auto-switching will be checked by the engine again.",
        "cancel": "Cancel",
        "toast_reset_ok": "Learned exceptions cleared",
        "toast_reset_err": "Could not clear learning database",
        "search_ph": "Search apps or type a Hyprland window class…",
        "exc_count": "Excluded: {n}",
        "exc_hint": "Turning a switch on disables auto-correction in that app. Changes apply immediately.",
        "exc_read_err": "Could not read exclusion list",
        "add_custom_t": "Add “{term}”",
        "add_custom_s": "Custom Hyprland window class",
        "add": "Add",
        "toast_added": "Added to exclusions: {val}",
        "toast_add_err": "Could not save exclusion",
        "running_badge": "Running",
        "locked_tip": "Protected by built-in rule (terminal or password manager)",
        "toast_save_err": "Could not save {name}",
    },
    "ru": {
        "about_tip": "О программе",
        "about_comments": "Локальное автопереключение раскладки (US ↔ ЙЦУКЕН) и осторожное исправление опечаток для Hyprland с полным словарём словоформ и n-граммами.",
        "hero_sub": "Универсальный ввод Hyprland · US ↔ RU · 1,6 млн словоформ",
        "status_on": "● Активен",
        "status_paused": "● На паузе",
        "status_off": "● Выключен",
        "pause": "Пауза",
        "resume": "Возобновить",
        "master_tip": "Включить или остановить службу",
        "toast_enabled": "Автопереключение включено",
        "toast_stopped": "Служба остановлена",
        "toast_resumed": "Автопереключение возобновлено",
        "toast_paused": "Автопереключение на паузе",
        "toast_pause_err": "Не удалось изменить состояние паузы",
        "play_title": "Проверка ввода",
        "play_sub": "Введите слово в чужой раскладке и нажмите Пробел — или кликните пример ниже.",
        "clear": "Очистить",
        "gestures_title": "Управление и быстрая отмена",
        "g_switch_t": "Сменить раскладку",
        "g_switch_s": "Короткое нажатие без удержания",
        "g_double_t": "Откат или перевод",
        "g_double_s": "Отменяет замену, либо переводит слово / выделение",
        "g_pause_t": "Пауза автопереключения",
        "g_pause_s": "Временно отключает автоматическую замену",
        "g_undo_t": "Отмена + самообучение",
        "g_undo_s": "1-я отмена — на сессию, 2-я — навсегда в исключения",
        "tab_overview": "Обзор",
        "tab_settings": "Настройки",
        "tab_exceptions": "Исключения",
        "corr_title": "Автокоррекция",
        "corr_desc": "Локальная модель проверяет обе раскладки по завершению слова пробелом.",
        "gest_title": "Жесты Shift",
        "gest_desc": "Обычное удержание Shift для заглавных букв и сочетаний клавиш не меняется.",
        "opt_layout_t": "Исправлять раскладку",
        "opt_layout_s": "Автопереключение US ↔ ЙЦУКЕН со словоформами, n-граммами и откатом коротких слов",
        "opt_typos_t": "Исправлять опечатки",
        "opt_typos_s": "Осторожная коррекция очевидных опечаток без порчи падежей и сленга",
        "opt_single_t": "Один Shift — смена раскладки",
        "opt_single_s": "Мгновенное переключение раскладки коротким нажатием",
        "opt_double_t": "Двойной Shift — откат и перевод",
        "opt_double_s": "Отменяет автозамену или переводит последнее слово / выделенный текст",
        "opt_chord_t": "Оба Shift — пауза автопереключения",
        "opt_chord_s": "Одновременное нажатие левого и правого Shift",
        "learn_title": "Самообучение",
        "learn_desc": "Отменённые слова хранятся локально в виде HMAC-хешей (открытый текст не сохраняется).",
        "learn_row": "Запомненные исключения",
        "reset": "Сбросить",
        "learn_empty": "Список пуст — отменённые слова появятся здесь автоматически",
        "learn_counts": "Постоянных слов: {perm}  ·  Наблюдается (1 отмена): {pend}",
        "reset_heading": "Сбросить обученные исключения?",
        "reset_body": "Все слова, запомненные после отмен автопереключения, снова начнут проверяться движком.",
        "cancel": "Отмена",
        "toast_reset_ok": "Обученные исключения сброшены",
        "toast_reset_err": "Не удалось очистить базу обучения",
        "search_ph": "Поиск приложения или ввод класса окна Hyprland…",
        "exc_count": "Исключено: {n}",
        "exc_hint": "Включённый переключатель отключает автокоррекцию в приложении. Изменения применяются сразу.",
        "exc_read_err": "Не удалось прочитать список исключений",
        "add_custom_t": "Добавить «{term}»",
        "add_custom_s": "Пользовательский класс окна Hyprland",
        "add": "Добавить",
        "toast_added": "Добавлено в исключения: {val}",
        "toast_add_err": "Не удалось сохранить исключение",
        "running_badge": "Открыто",
        "locked_tip": "Защищено системным правилом (терминал или менеджер паролей)",
        "toast_save_err": "Не удалось сохранить {name}",
    },
    "fr": {
        "about_tip": "À propos",
        "about_comments": "Changement automatique hors ligne (US ↔ Cyrillique) et correction prudente des fautes de frappe pour Hyprland avec lexique complet et n-grammes.",
        "hero_sub": "Saisie universelle Hyprland · US ↔ RU · 1,6 M formes",
        "status_on": "● Actif",
        "status_paused": "● En pause",
        "status_off": "● Désactivé",
        "pause": "Pause",
        "resume": "Reprendre",
        "master_tip": "Activer ou arrêter le service",
        "toast_enabled": "Changement automatique activé",
        "toast_stopped": "Service arrêté",
        "toast_resumed": "Changement automatique repris",
        "toast_paused": "Changement automatique en pause",
        "toast_pause_err": "Impossible de modifier l'état de pause",
        "play_title": "Test de saisie",
        "play_sub": "Tapez un mot dans la mauvaise disposition puis Espace — ou cliquez sur un exemple.",
        "clear": "Effacer",
        "gestures_title": "Contrôles et annulation rapide",
        "g_switch_t": "Changer de disposition",
        "g_switch_s": "Appui court sans maintenir",
        "g_double_t": "Annuler ou convertir",
        "g_double_s": "Annule le remplacement ou convertit le dernier mot / la sélection",
        "g_pause_t": "Mettre en pause",
        "g_pause_s": "Suspend temporairement le remplacement automatique",
        "g_undo_t": "Annulation + apprentissage",
        "g_undo_s": "1re annulation : session ; 2e : ignoré définitivement",
        "tab_overview": "Aperçu",
        "tab_settings": "Paramètres",
        "tab_exceptions": "Exceptions",
        "corr_title": "Correction automatique",
        "corr_desc": "Le modèle hors ligne vérifie les deux dispositions dès qu'un mot se termine par Espace.",
        "gest_title": "Gestes Maj",
        "gest_desc": "Maintenir Maj pour les majuscules et raccourcis reste inchangé.",
        "opt_layout_t": "Corriger la disposition",
        "opt_layout_s": "Conversion US ↔ Cyrillique avec formes fléchies, n-grammes et retour sur mots courts",
        "opt_typos_t": "Corriger les fautes de frappe",
        "opt_typos_s": "Correction prudente des fautes évidentes sans casser les flexions ni l'argot",
        "opt_single_t": "Un Maj — changer de disposition",
        "opt_single_s": "Basculement instantané sur un appui court",
        "opt_double_t": "Double Maj — annuler et convertir",
        "opt_double_s": "Annule le remplacement ou convertit le dernier mot / la sélection",
        "opt_chord_t": "Deux Maj — mettre en pause",
        "opt_chord_s": "Appui simultané sur Maj gauche et Maj droit",
        "learn_title": "Auto-apprentissage",
        "learn_desc": "Les mots annulés sont enregistrés localement en empreintes HMAC (aucun texte en clair).",
        "learn_row": "Exceptions apprises",
        "reset": "Réinitialiser",
        "learn_empty": "Liste vide — les mots annulés apparaîtront ici automatiquement",
        "learn_counts": "Mots permanents : {perm}  ·  En observation (1 annulation) : {pend}",
        "reset_heading": "Réinitialiser les exceptions apprises ?",
        "reset_body": "Tous les mots mémorisés après annulation seront de nouveau vérifiés par le moteur.",
        "cancel": "Annuler",
        "toast_reset_ok": "Exceptions apprises effacées",
        "toast_reset_err": "Impossible de vider la base d'apprentissage",
        "search_ph": "Rechercher une application ou une classe Hyprland…",
        "exc_count": "Exclues : {n}",
        "exc_hint": "Activer un interrupteur désactive la correction dans cette application. Effet immédiat.",
        "exc_read_err": "Impossible de lire la liste d'exclusions",
        "add_custom_t": "Ajouter « {term} »",
        "add_custom_s": "Classe de fenêtre Hyprland personnalisée",
        "add": "Ajouter",
        "toast_added": "Ajouté aux exclusions : {val}",
        "toast_add_err": "Impossible d'enregistrer l'exclusion",
        "running_badge": "Ouvert",
        "locked_tip": "Protégé par règle système (terminal ou gestionnaire de mots de passe)",
        "toast_save_err": "Impossible d'enregistrer {name}",
    },
    "de": {
        "about_tip": "Über",
        "about_comments": "Lokaler automatischer Layoutwechsel (US ↔ Kyrillisch) und behutsame Tippfehlerkorrektur für Hyprland mit Wortformen-Lexikon und N-Grammen.",
        "hero_sub": "Universelle Hyprland-Eingabe · US ↔ RU · 1,6 Mio. Wortformen",
        "status_on": "● Aktiv",
        "status_paused": "● Pausiert",
        "status_off": "● Aus",
        "pause": "Pause",
        "resume": "Fortsetzen",
        "master_tip": "Dienst aktivieren oder stoppen",
        "toast_enabled": "Automatisches Umschalten aktiviert",
        "toast_stopped": "Dienst gestoppt",
        "toast_resumed": "Automatisches Umschalten fortgesetzt",
        "toast_paused": "Automatisches Umschalten pausiert",
        "toast_pause_err": "Pausenstatus konnte nicht geändert werden",
        "play_title": "Eingabetest",
        "play_sub": "Tippe ein Wort im falschen Layout und drücke die Leertaste — oder wähle ein Beispiel.",
        "clear": "Leeren",
        "gestures_title": "Steuerung und schnelles Rückgängigmachen",
        "g_switch_t": "Layout wechseln",
        "g_switch_s": "Kurzer Tipp ohne Halten",
        "g_double_t": "Rückgängig oder umwandeln",
        "g_double_s": "Macht Ersetzung rückgängig oder wandelt das letzte Wort / die Auswahl um",
        "g_pause_t": "Automatik pausieren",
        "g_pause_s": "Pausiert automatische Ersetzungen vorübergehend",
        "g_undo_t": "Rückgängig + Lernen",
        "g_undo_s": "1. Rückgängig: Sitzung · 2. Rückgängig: dauerhaft ignoriert",
        "tab_overview": "Übersicht",
        "tab_settings": "Einstellungen",
        "tab_exceptions": "Ausnahmen",
        "corr_title": "Autokorrektur",
        "corr_desc": "Das Offline-Modell prüft beide Layouts, sobald ein Wort mit der Leertaste endet.",
        "gest_title": "Umschalttasten-Gesten",
        "gest_desc": "Halten der Umschalttaste für Großbuchstaben und Kürzel bleibt unverändert.",
        "opt_layout_t": "Tastaturlayout korrigieren",
        "opt_layout_s": "US ↔ Kyrillisch mit Wortformen, N-Grammen und Kurzwort-Rückblick",
        "opt_typos_t": "Tippfehler korrigieren",
        "opt_typos_s": "Behutsame Korrektur eindeutiger Tippfehler ohne Beugungen oder Slang zu zerstören",
        "opt_single_t": "Einmal Umschalt — Layout wechseln",
        "opt_single_s": "Sofortiger Layoutwechsel durch kurzes Antippen",
        "opt_double_t": "Doppel-Umschalt — rückgängig & umwandeln",
        "opt_double_s": "Macht Ersetzung rückgängig oder wandelt das letzte Wort / die Auswahl um",
        "opt_chord_t": "Beide Umschalt — Automatik pausieren",
        "opt_chord_s": "Linke und rechte Umschalttaste gleichzeitig drücken",
        "learn_title": "Selbstlernen",
        "learn_desc": "Rückgängig gemachte Wörter werden lokal als HMAC-Hashes gespeichert (kein Klartext).",
        "learn_row": "Gelernte Ausnahmen",
        "reset": "Zurücksetzen",
        "learn_empty": "Liste ist leer — rückgängig gemachte Wörter erscheinen hier automatisch",
        "learn_counts": "Dauerhafte Wörter: {perm}  ·  Beobachtet (1× rückgängig): {pend}",
        "reset_heading": "Gelernte Ausnahmen zurücksetzen?",
        "reset_body": "Alle nach dem Rückgängigmachen gelernten Wörter werden wieder geprüft.",
        "cancel": "Abbrechen",
        "toast_reset_ok": "Gelernte Ausnahmen gelöscht",
        "toast_reset_err": "Lerndatenbank konnte nicht geleert werden",
        "search_ph": "App suchen oder Hyprland-Fensterklasse eingeben…",
        "exc_count": "Ausgenommen: {n}",
        "exc_hint": "Ein aktivierter Schalter deaktiviert die Autokorrektur in dieser App sofort.",
        "exc_read_err": "Ausnahmeliste konnte nicht gelesen werden",
        "add_custom_t": "„{term}“ hinzufügen",
        "add_custom_s": "Benutzerdefinierte Hyprland-Fensterklasse",
        "add": "Hinzufügen",
        "toast_added": "Zu Ausnahmen hinzugefügt: {val}",
        "toast_add_err": "Ausnahme konnte nicht gespeichert werden",
        "running_badge": "Läuft",
        "locked_tip": "Durch Systemregel geschützt (Terminal oder Passwortmanager)",
        "toast_save_err": "{name} konnte nicht gespeichert werden",
    },
    "es": {
        "about_tip": "Acerca de",
        "about_comments": "Cambio automático sin conexión (US ↔ Cirílico) y corrección cuidadosa de erratas para Hyprland con léxico completo y modelo de n-gramas.",
        "hero_sub": "Entrada universal Hyprland · US ↔ RU · 1,6 M formas",
        "status_on": "● Activo",
        "status_paused": "● En pausa",
        "status_off": "● Desactivado",
        "pause": "Pausa",
        "resume": "Reanudar",
        "master_tip": "Activar o detener el servicio",
        "toast_enabled": "Cambio automático activado",
        "toast_stopped": "Servicio detenido",
        "toast_resumed": "Cambio automático reanudado",
        "toast_paused": "Cambio automático en pausa",
        "toast_pause_err": "No se pudo cambiar el estado de pausa",
        "play_title": "Prueba de entrada",
        "play_sub": "Escribe una palabra con la distribución equivocada y pulsa Espacio — o elige un ejemplo.",
        "clear": "Limpiar",
        "gestures_title": "Controles y deshacer rápido",
        "g_switch_t": "Cambiar distribución",
        "g_switch_s": "Toque corto sin mantener pulsado",
        "g_double_t": "Deshacer o convertir",
        "g_double_s": "Deshace el reemplazo o convierte la última palabra / selección",
        "g_pause_t": "Pausar cambio automático",
        "g_pause_s": "Pausa temporalmente las sustituciones automáticas",
        "g_undo_t": "Deshacer + aprendizaje",
        "g_undo_s": "1.er deshacer: sesión · 2.º: ignorado permanentemente",
        "tab_overview": "Resumen",
        "tab_settings": "Ajustes",
        "tab_exceptions": "Excepciones",
        "corr_title": "Autocorrección",
        "corr_desc": "El modelo local comprueba ambas distribuciones al terminar una palabra con Espacio.",
        "gest_title": "Gestos con Mayús",
        "gest_desc": "Mantener Mayús para mayúsculas y atajos sigue funcionando igual.",
        "opt_layout_t": "Corregir distribución",
        "opt_layout_s": "Cambio US ↔ Cirílico con formas flexivas, n-gramas y revisión de palabras cortas",
        "opt_typos_t": "Corregir erratas",
        "opt_typos_s": "Corrección cuidadosa de erratas obvias sin alterar flexiones ni jerga",
        "opt_single_t": "Un Mayús — cambiar distribución",
        "opt_single_s": "Cambio instantáneo con un toque corto",
        "opt_double_t": "Doble Mayús — deshacer y convertir",
        "opt_double_s": "Deshace la sustitución o convierte la última palabra / selección",
        "opt_chord_t": "Ambos Mayús — pausar cambio automático",
        "opt_chord_s": "Pulsar Mayús izquierdo y derecho a la vez",
        "learn_title": "Autoaprendizaje",
        "learn_desc": "Las palabras deshechas se guardan localmente como hashes HMAC (nunca texto plano).",
        "learn_row": "Excepciones aprendidas",
        "reset": "Restablecer",
        "learn_empty": "Lista vacía — las palabras deshechas aparecerán aquí automáticamente",
        "learn_counts": "Palabras permanentes: {perm}  ·  En observación (1 deshacer): {pend}",
        "reset_heading": "¿Restablecer las excepciones aprendidas?",
        "reset_body": "Todas las palabras aprendidas tras deshacer volverán a comprobarse.",
        "cancel": "Cancelar",
        "toast_reset_ok": "Excepciones aprendidas borradas",
        "toast_reset_err": "No se pudo limpiar la base de aprendizaje",
        "search_ph": "Buscar aplicación o escribir clase de ventana Hyprland…",
        "exc_count": "Excluidas: {n}",
        "exc_hint": "Activar el interruptor desactiva la autocorrección en esa aplicación al instante.",
        "exc_read_err": "No se pudo leer la lista de exclusiones",
        "add_custom_t": "Añadir «{term}»",
        "add_custom_s": "Clase de ventana Hyprland personalizada",
        "add": "Añadir",
        "toast_added": "Añadido a exclusiones: {val}",
        "toast_add_err": "No se pudo guardar la exclusión",
        "running_badge": "Abierta",
        "locked_tip": "Protegido por regla del sistema (terminal o gestor de contraseñas)",
        "toast_save_err": "No se pudo guardar {name}",
    },
}


CSS = b"""
.hero-card {
    background-color: @card_bg_color;
    border: 1px solid alpha(@borders, 0.85);
    border-radius: 16px;
    padding: 18px 20px;
    transition: border-color 180ms ease, background-color 180ms ease;
}
.hero-card.state-on {
    border-color: alpha(@success_color, 0.48);
    background-image: linear-gradient(
        135deg,
        alpha(@success_color, 0.08),
        alpha(@card_bg_color, 0.0) 58%
    );
}
.hero-card.state-paused {
    border-color: alpha(@warning_color, 0.50);
    background-image: linear-gradient(
        135deg,
        alpha(@warning_color, 0.09),
        alpha(@card_bg_color, 0.0) 58%
    );
}
.hero-title {
    font-size: 19px;
    font-weight: 700;
    letter-spacing: -0.2px;
}
.hero-sub {
    font-size: 12.5px;
    opacity: 0.72;
}
.status-pill {
    border-radius: 999px;
    padding: 3px 10px;
    font-size: 11.5px;
    font-weight: 700;
}
.status-pill.state-on {
    background-color: alpha(@success_color, 0.16);
    color: @success_color;
}
.status-pill.state-paused {
    background-color: alpha(@warning_color, 0.18);
    color: @warning_color;
}
.status-pill.state-off {
    background-color: alpha(@window_fg_color, 0.10);
    color: alpha(@window_fg_color, 0.65);
}
.playground-box {
    background-color: alpha(@window_bg_color, 0.72);
    border: 1px solid alpha(@borders, 0.8);
    border-radius: 12px;
    transition: border-color 150ms ease;
}
.playground-box:focus-within {
    border-color: @accent_color;
}
.playground-box textview,
.playground-box textview text {
    background-color: transparent;
    color: @window_fg_color;
    font-size: 14px;
}
.demo-chip {
    border-radius: 999px;
    padding: 3px 11px;
    min-height: 26px;
    font-size: 12px;
    font-family: monospace;
    background-color: alpha(@window_fg_color, 0.07);
    border: 1px solid alpha(@borders, 0.55);
}
.demo-chip:hover {
    background-color: alpha(@accent_color, 0.18);
    border-color: alpha(@accent_color, 0.6);
}
.preview-banner {
    background-color: alpha(@accent_color, 0.12);
    border: 1px solid alpha(@accent_color, 0.32);
    border-radius: 10px;
    padding: 8px 12px;
    font-size: 13px;
}
.keycap {
    background-color: alpha(@window_fg_color, 0.08);
    border: 1px solid alpha(@borders, 0.9);
    border-bottom-width: 2px;
    border-radius: 7px;
    padding: 2px 9px;
    font-family: monospace;
    font-size: 12px;
    font-weight: 700;
}
.app-running-badge {
    background-color: alpha(@accent_color, 0.16);
    color: @accent_color;
    border-radius: 999px;
    padding: 2px 8px;
    font-size: 11px;
    font-weight: 600;
}
.count-badge {
    background-color: alpha(@window_fg_color, 0.09);
    border-radius: 999px;
    padding: 3px 10px;
    font-size: 12px;
    font-weight: 600;
}
.section-card {
    background-color: @card_bg_color;
    border: 1px solid alpha(@borders, 0.75);
    border-radius: 14px;
    padding: 14px 16px;
}
"""


def detect_language():
    try:
        data = json.loads(SHELL_SETTINGS.read_text(encoding="utf-8"))
        lang = str(data.get("language", "")).strip().lower()[:2]
        if lang in SUPPORTED_LANGS:
            return lang
    except (OSError, ValueError):
        pass
    for var in ("LC_ALL", "LC_MESSAGES", "LANG"):
        val = os.environ.get(var, "").strip().lower()[:2]
        if val in SUPPORTED_LANGS:
            return val
    return "en"


def preferences():
    cfg = configparser.ConfigParser()
    keys = ("enabled", "layout", "typos", "single", "double", "chord")
    try:
        cfg.read(CONFIG_PATH)
        return {k: cfg.getboolean("Switcher", k, fallback=True) for k in keys}
    except (ValueError, configparser.Error):
        return {k: (k != "enabled") for k in keys}


def save_preferences(values):
    cfg = configparser.ConfigParser()
    cfg["Switcher"] = {k: str(v).lower() for k, v in values.items()}
    CONFIG_PATH.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=CONFIG_PATH.parent, delete=False, encoding="utf-8") as f:
        cfg.write(f, space_around_delimiters=False)
    os.replace(f.name, CONFIG_PATH)


def pause_file():
    return Path(GLib.get_user_runtime_dir()) / "cajlatland-switcher.paused"


def is_paused():
    return pause_file().exists()


def learned_stats():
    if not STATE_DB.exists():
        return 0, 0
    try:
        with sqlite3.connect(STATE_DB) as conn:
            tables = {
                row[0]
                for row in conn.execute(
                    "SELECT name FROM sqlite_master WHERE type='table'"
                ).fetchall()
            }
            permanent = (
                conn.execute("SELECT COUNT(*) FROM ignored").fetchone()[0]
                if "ignored" in tables
                else 0
            )
            pending = (
                conn.execute("SELECT COUNT(*) FROM rejections WHERE count < 2").fetchone()[0]
                if "rejections" in tables
                else 0
            )
            return permanent, pending
    except sqlite3.Error:
        return 0, 0


def clear_learned():
    if not STATE_DB.exists():
        return
    with sqlite3.connect(STATE_DB) as conn:
        for table in ("ignored", "rejections"):
            conn.execute(
                f"DELETE FROM {table}"
                if conn.execute(
                    "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", (table,)
                ).fetchone()
                else "SELECT 1"
            )


def preview_engine(sample):
    if not ENGINE_BIN.is_file():
        return None
    try:
        out = subprocess.check_output(
            [str(ENGINE_BIN), "correct"],
            input=sample,
            text=True,
            timeout=0.5,
        )
        return out
    except (OSError, subprocess.SubprocessError):
        return None


def make_keycap(text):
    lbl = Gtk.Label(label=text, css_classes=["keycap"])
    lbl.set_valign(Gtk.Align.CENTER)
    return lbl


def build_window(app):
    existing = app.get_active_window()
    if existing:
        existing.present()
        return

    values = preferences()
    lang = detect_language()
    tr = STRINGS.get(lang, STRINGS["en"])

    css = Gtk.CssProvider()
    css.load_from_data(CSS)
    Gtk.StyleContext.add_provider_for_display(
        Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
    )

    win = Adw.ApplicationWindow(application=app, title="Cajlatland Switcher")
    win.set_icon_name("cajlatland-switcher")
    win.set_default_size(700, 610)
    win.set_size_request(520, 480)

    toast_overlay = Adw.ToastOverlay()
    win.set_content(toast_overlay)

    toolbar_view = Adw.ToolbarView()
    toast_overlay.set_child(toolbar_view)

    def show_toast(msg):
        toast = Adw.Toast.new(msg)
        toast.set_timeout(2)
        toast_overlay.add_toast(toast)

    # Header bar with ViewSwitcher + About button
    header = Adw.HeaderBar()
    stack = Adw.ViewStack()
    switcher = Adw.ViewSwitcher(stack=stack, policy=Adw.ViewSwitcherPolicy.WIDE)
    header.set_title_widget(switcher)

    about_btn = Gtk.Button(
        icon_name="help-about-symbolic",
        tooltip_text=tr["about_tip"],
    )
    header.pack_end(about_btn)
    toolbar_view.add_top_bar(header)
    toolbar_view.set_content(stack)

    def open_about(*_):
        dlg = Adw.AboutDialog(
            application_name="Cajlatland Switcher",
            application_icon="cajlatland-switcher",
            developer_name="cajlat1kk",
            version=VERSION,
            comments=tr["about_comments"],
            website=REPO,
            issue_url=REPO + "/issues",
            license_type=Gtk.License.MIT_X11,
        )
        dlg.add_link("Cajlatland", CAJLATLAND_REPO)
        dlg.add_link("GitHub · @cajlat1kkk", "https://github.com/cajlat1kkk")
        dlg.add_link("Telegram · @IlyShalaev", "https://t.me/IlyShalaev")
        dlg.add_link("VK · ilyshalaev", "https://vk.ru/ilyshalaev")
        dlg.present(win)

    about_btn.connect("clicked", open_about)

    # ═══════════════════════════════════════════════════════════════════════
    # TAB 1: OVERVIEW
    # ═══════════════════════════════════════════════════════════════════════
    overview_scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER)
    overview_clamp = Adw.Clamp(
        maximum_size=640,
        margin_top=20,
        margin_bottom=24,
        margin_start=18,
        margin_end=18,
    )
    overview_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
    overview_clamp.set_child(overview_box)
    overview_scroll.set_child(overview_clamp)

    # Hero status card
    hero_card = Gtk.Box(spacing=16, css_classes=["hero-card"])
    hero_icon = Gtk.Image(icon_name="cajlatland-switcher", pixel_size=52)
    hero_icon.set_valign(Gtk.Align.CENTER)
    hero_card.append(hero_icon)

    hero_text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5, hexpand=True)
    hero_text.set_valign(Gtk.Align.CENTER)
    title_row = Gtk.Box(spacing=10)
    title_row.append(Gtk.Label(label="Cajlatland Switcher", xalign=0, css_classes=["hero-title"]))
    status_pill = Gtk.Label(label=tr["status_on"], css_classes=["status-pill"])
    status_pill.set_valign(Gtk.Align.CENTER)
    title_row.append(status_pill)
    hero_text.append(title_row)
    hero_sub = Gtk.Label(
        label=tr["hero_sub"],
        xalign=0,
        wrap=True,
        css_classes=["hero-sub"],
    )
    hero_text.append(hero_sub)
    hero_card.append(hero_text)

    hero_controls = Gtk.Box(spacing=10)
    hero_controls.set_valign(Gtk.Align.CENTER)
    pause_btn = Gtk.Button(label=tr["pause"], css_classes=["pill"])
    pause_btn.set_valign(Gtk.Align.CENTER)
    master_switch = Gtk.Switch(valign=Gtk.Align.CENTER)
    master_switch.set_tooltip_text(tr["master_tip"])
    hero_controls.append(pause_btn)
    hero_controls.append(master_switch)
    hero_card.append(hero_controls)
    overview_box.append(hero_card)

    syncing_state = [False]

    def on_master_toggled(widget, _pspec):
        if syncing_state[0]:
            return
        want = widget.get_active()
        values["enabled"] = want
        save_preferences(values)
        if not want and is_paused():
            try:
                pause_file().unlink()
            except OSError:
                pass
        subprocess.Popen(["systemctl", "--user", "restart" if want else "stop", UNIT])
        show_toast(tr["toast_enabled"] if want else tr["toast_stopped"])
        GLib.timeout_add(350, lambda: (refresh_status(), False)[1])

    def on_pause_clicked(*_):
        pf = pause_file()
        try:
            if pf.exists():
                pf.unlink()
                show_toast(tr["toast_resumed"])
            else:
                pf.write_text("1", encoding="utf-8")
                show_toast(tr["toast_paused"])
        except OSError:
            show_toast(tr["toast_pause_err"])
        refresh_status()

    master_switch.connect("notify::active", on_master_toggled)
    pause_btn.connect("clicked", on_pause_clicked)

    # Interactive playground card
    play_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["section-card"])
    play_header = Gtk.Box(spacing=8)
    play_title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
    play_title_box.append(Gtk.Label(label=tr["play_title"], xalign=0, css_classes=["heading"]))
    play_title_box.append(
        Gtk.Label(
            label=tr["play_sub"],
            xalign=0,
            wrap=True,
            css_classes=["dim-label", "caption"],
        )
    )
    play_header.append(play_title_box)
    clear_btn = Gtk.Button(label=tr["clear"], css_classes=["flat"])
    clear_btn.set_valign(Gtk.Align.CENTER)
    play_header.append(clear_btn)
    play_card.append(play_header)

    field = Gtk.TextView(
        wrap_mode=Gtk.WrapMode.WORD_CHAR,
        left_margin=12,
        right_margin=12,
        top_margin=10,
        bottom_margin=10,
    )
    play_scroll = Gtk.ScrolledWindow(
        min_content_height=88,
        css_classes=["playground-box"],
    )
    play_scroll.set_child(field)
    play_card.append(play_scroll)

    preview_box = Gtk.Box(spacing=8, css_classes=["preview-banner"])
    preview_box.set_visible(False)
    preview_label = Gtk.Label(xalign=0, wrap=True, hexpand=True)
    preview_box.append(Gtk.Image(icon_name="emblem-ok-symbolic"))
    preview_box.append(preview_label)
    play_card.append(preview_box)

    chips_flow = Gtk.FlowBox(
        selection_mode=Gtk.SelectionMode.NONE,
        column_spacing=6,
        row_spacing=6,
        max_children_per_line=8,
        homogeneous=False,
    )
    for sample in ("ghbdtn", "z yt pyf.", "xnj,s", "hf,jnf.", "gk.c", "руддщ цщкдв", "привте"):
        chip = Gtk.Button(label=sample, css_classes=["demo-chip"])

        def on_chip(_btn, text=sample):
            res = preview_engine(text)
            if res is not None:
                preview_label.set_markup(
                    f"<tt>{GLib.markup_escape_text(text)}</tt>  →  <b>{GLib.markup_escape_text(res)}</b>"
                )
                preview_box.set_visible(True)
            field.get_buffer().set_text(text)
            field.grab_focus()

        chip.connect("clicked", on_chip)
        chips_flow.append(chip)
    play_card.append(chips_flow)

    def on_clear(*_):
        field.get_buffer().set_text("")
        preview_box.set_visible(False)
        field.grab_focus()

    clear_btn.connect("clicked", on_clear)
    overview_box.append(play_card)

    # Gestures & Undo cheatsheet group
    gestures_group = Adw.PreferencesGroup(title=tr["gestures_title"])
    for title, subtitle, keys in (
        (tr["g_switch_t"], tr["g_switch_s"], ["Shift"]),
        (tr["g_double_t"], tr["g_double_s"], ["Shift ×2"]),
        (tr["g_pause_t"], tr["g_pause_s"], ["L Shift", "R Shift"]),
        (tr["g_undo_t"], tr["g_undo_s"], ["Esc", "Backspace ×2"]),
    ):
        row = Adw.ActionRow(title=title, subtitle=subtitle)
        key_box = Gtk.Box(spacing=6)
        key_box.set_valign(Gtk.Align.CENTER)
        for k in keys:
            key_box.append(make_keycap(k))
        row.add_suffix(key_box)
        gestures_group.add(row)
    overview_box.append(gestures_group)

    p_overview = stack.add_titled(overview_scroll, "overview", tr["tab_overview"])
    p_overview.set_icon_name("input-keyboard-symbolic")

    # ═══════════════════════════════════════════════════════════════════════
    # TAB 2: SETTINGS
    # ═══════════════════════════════════════════════════════════════════════
    settings_page = Adw.PreferencesPage()

    corr_group = Adw.PreferencesGroup(title=tr["corr_title"], description=tr["corr_desc"])
    gest_group = Adw.PreferencesGroup(title=tr["gest_title"], description=tr["gest_desc"])

    def bind_switch(group, key, title, subtitle):
        row = Adw.SwitchRow(title=title, subtitle=subtitle, active=values[key])

        def on_changed(widget, _pspec):
            values[key] = widget.get_active()
            save_preferences(values)

        row.connect("notify::active", on_changed)
        group.add(row)
        return row

    bind_switch(corr_group, "layout", tr["opt_layout_t"], tr["opt_layout_s"])
    bind_switch(corr_group, "typos", tr["opt_typos_t"], tr["opt_typos_s"])
    bind_switch(gest_group, "single", tr["opt_single_t"], tr["opt_single_s"])
    bind_switch(gest_group, "double", tr["opt_double_t"], tr["opt_double_s"])
    bind_switch(gest_group, "chord", tr["opt_chord_t"], tr["opt_chord_s"])

    learn_group = Adw.PreferencesGroup(title=tr["learn_title"], description=tr["learn_desc"])
    learn_row = Adw.ActionRow(title=tr["learn_row"])
    reset_learn_btn = Gtk.Button(
        label=tr["reset"],
        css_classes=["destructive-action", "pill"],
        valign=Gtk.Align.CENTER,
    )
    learn_row.add_suffix(reset_learn_btn)
    learn_group.add(learn_row)

    def refresh_learned():
        perm, pend = learned_stats()
        if perm == 0 and pend == 0:
            learn_row.set_subtitle(tr["learn_empty"])
            reset_learn_btn.set_sensitive(False)
        else:
            learn_row.set_subtitle(tr["learn_counts"].format(perm=perm, pend=pend))
            reset_learn_btn.set_sensitive(True)

    def on_reset_learned(*_):
        dlg = Adw.AlertDialog(heading=tr["reset_heading"], body=tr["reset_body"])
        dlg.add_response("cancel", tr["cancel"])
        dlg.add_response("reset", tr["reset"])
        dlg.set_response_appearance("reset", Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.set_default_response("cancel")
        dlg.set_close_response("cancel")

        def on_resp(_d, response):
            if response == "reset":
                try:
                    clear_learned()
                    show_toast(tr["toast_reset_ok"])
                except sqlite3.Error:
                    show_toast(tr["toast_reset_err"])
                refresh_learned()

        dlg.connect("response", on_resp)
        dlg.present(win)

    reset_learn_btn.connect("clicked", on_reset_learned)
    refresh_learned()

    settings_page.add(corr_group)
    settings_page.add(gest_group)
    settings_page.add(learn_group)

    p_settings = stack.add_titled(settings_page, "settings", tr["tab_settings"])
    p_settings.set_icon_name("emblem-system-symbolic")

    # ═══════════════════════════════════════════════════════════════════════
    # TAB 3: EXCEPTIONS
    # ═══════════════════════════════════════════════════════════════════════
    exc_scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER)
    exc_clamp = Adw.Clamp(
        maximum_size=640,
        margin_top=18,
        margin_bottom=24,
        margin_start=18,
        margin_end=18,
    )
    exc_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
    exc_clamp.set_child(exc_box)
    exc_scroll.set_child(exc_clamp)

    search_bar = Gtk.Box(spacing=10)
    search_entry = Gtk.SearchEntry(placeholder_text=tr["search_ph"], hexpand=True)
    exc_count_badge = Gtk.Label(label=tr["exc_count"].format(n=0), css_classes=["count-badge"])
    exc_count_badge.set_valign(Gtk.Align.CENTER)
    search_bar.append(search_entry)
    search_bar.append(exc_count_badge)
    exc_box.append(search_bar)

    exc_hint = Gtk.Label(
        label=tr["exc_hint"],
        xalign=0,
        wrap=True,
        css_classes=["dim-label", "caption"],
    )
    exc_box.append(exc_hint)

    apps_listbox = Gtk.ListBox(
        selection_mode=Gtk.SelectionMode.NONE,
        css_classes=["boxed-list"],
    )
    exc_box.append(apps_listbox)

    catalog = {}
    icons = {}
    running_classes = set()

    def populate_catalog():
        catalog.clear()
        icons.clear()
        running_classes.clear()
        for item in Gio.AppInfo.get_all():
            if item.get_nodisplay():
                continue
            ident = item.get_id()
            if not ident:
                continue
            wm = getattr(item, "get_startup_wm_class", lambda: None)()
            key = (wm or ident.removesuffix(".desktop")).casefold()
            catalog[key] = item.get_display_name()
            if item.get_icon():
                icons[key] = item.get_icon()
        catalog.update(excluded.default_labels(lang))
        try:
            clients = json.loads(subprocess.check_output(["hyprctl", "-j", "clients"], timeout=1))
            for w in clients:
                cls = w.get("class")
                if cls:
                    k = cls.casefold()
                    running_classes.add(k)
                    catalog.setdefault(k, cls)
        except (ValueError, OSError, subprocess.SubprocessError):
            pass

    def render_exceptions(*_):
        while child := apps_listbox.get_first_child():
            apps_listbox.remove(child)
        try:
            items = excluded.load()
        except (OSError, ValueError):
            show_toast(tr["exc_read_err"])
            return
        enabled_set = {k.casefold() for k in items}
        exc_count_badge.set_text(tr["exc_count"].format(n=len(enabled_set)))

        names = {**{k.casefold(): k for k in items}, **catalog}
        term = search_entry.get_text().strip().casefold()
        matches = [
            (key, name)
            for key, name in names.items()
            if term in (key + " " + name).casefold()
        ]
        custom_add = term and not any(c.isspace() for c in term) and term not in names

        matches.sort(
            key=lambda pair: (
                0 if pair[0] in enabled_set else (1 if pair[0] in running_classes else 2),
                pair[1].casefold(),
            )
        )

        if custom_add:
            add_row = Adw.ActionRow(
                title=tr["add_custom_t"].format(term=term),
                subtitle=tr["add_custom_s"],
                activatable=True,
            )
            add_row.add_prefix(Gtk.Image(icon_name="list-add-symbolic", pixel_size=24))
            add_btn = Gtk.Button(label=tr["add"], css_classes=["suggested-action", "pill"], valign=Gtk.Align.CENTER)

            def do_add(*_, val=term):
                try:
                    saved = [i for i in excluded.load() if i.casefold() != val]
                    saved.append(val)
                    excluded.store(saved)
                    show_toast(tr["toast_added"].format(val=val))
                    search_entry.set_text("")
                    render_exceptions()
                except (OSError, ValueError):
                    show_toast(tr["toast_add_err"])

            add_btn.connect("clicked", do_add)
            add_row.connect("activated", do_add)
            add_row.add_suffix(add_btn)
            apps_listbox.append(add_row)

        for key, name in matches:
            locked = excluded.protected(key) or (
                key != "jetbrains-*"
                and key.startswith("jetbrains-")
                and "jetbrains-*" in enabled_set
            )
            row = Adw.ActionRow(title=name, subtitle=key)
            if key in icons:
                img = Gtk.Image.new_from_gicon(icons[key])
                img.set_pixel_size(28)
            else:
                img = Gtk.Image(
                    icon_name="security-high-symbolic" if locked else "application-x-executable-symbolic",
                    pixel_size=24,
                )
            row.add_prefix(img)

            if key in running_classes:
                row.add_suffix(
                    Gtk.Label(
                        label=tr["running_badge"],
                        css_classes=["app-running-badge"],
                        valign=Gtk.Align.CENTER,
                    )
                )
            if locked:
                lock_ico = Gtk.Image(
                    icon_name="changes-prevent-symbolic",
                    tooltip_text=tr["locked_tip"],
                    valign=Gtk.Align.CENTER,
                )
                lock_ico.add_css_class("dim-label")
                row.add_suffix(lock_ico)

            sw = Gtk.Switch(
                active=locked or key in enabled_set,
                sensitive=not locked,
                valign=Gtk.Align.CENTER,
            )

            def on_toggle(widget, _pspec, val=key, disp=name):
                try:
                    saved = [i for i in excluded.load() if i.casefold() != val]
                    if widget.get_active():
                        saved.append(val)
                    excluded.store(saved)
                    exc_count_badge.set_text(tr["exc_count"].format(n=len(saved)))
                    if val == "jetbrains-*":
                        GLib.idle_add(render_exceptions)
                except (OSError, ValueError):
                    show_toast(tr["toast_save_err"].format(name=disp))
                    GLib.idle_add(render_exceptions)

            sw.connect("notify::active", on_toggle)
            row.add_suffix(sw)
            apps_listbox.append(row)

    search_timer = [0]

    def on_search_changed(*_):
        if search_timer[0]:
            GLib.source_remove(search_timer[0])

        def run_search():
            search_timer[0] = 0
            render_exceptions()
            return False

        search_timer[0] = GLib.timeout_add(100, run_search)

    search_entry.connect("search-changed", on_search_changed)

    def on_tab_changed(_stack, _pspec):
        name = stack.get_visible_child_name()
        if name == "exceptions":
            populate_catalog()
            render_exceptions()
        elif name == "settings":
            refresh_learned()

    stack.connect("notify::visible-child-name", on_tab_changed)

    p_exc = stack.add_titled(exc_scroll, "exceptions", tr["tab_exceptions"])
    p_exc.set_icon_name("application-x-executable-symbolic")

    # ═══════════════════════════════════════════════════════════════════════
    # LIVE STATUS REFRESH (NON-BLOCKING ASYNC SUBPROCESS)
    # ═══════════════════════════════════════════════════════════════════════
    status_in_flight = [False]
    window_closed = [False]

    def apply_status(running):
        if window_closed[0]:
            return
        paused = running and is_paused()
        syncing_state[0] = True
        master_switch.set_active(running)
        syncing_state[0] = False

        for cls in ("state-on", "state-paused", "state-off"):
            hero_card.remove_css_class(cls)
            status_pill.remove_css_class(cls)

        if not running:
            hero_card.add_css_class("state-off")
            status_pill.add_css_class("state-off")
            status_pill.set_text(tr["status_off"])
            pause_btn.set_sensitive(False)
            pause_btn.set_label(tr["pause"])
        elif paused:
            hero_card.add_css_class("state-paused")
            status_pill.add_css_class("state-paused")
            status_pill.set_text(tr["status_paused"])
            pause_btn.set_sensitive(True)
            pause_btn.set_label(tr["resume"])
        else:
            hero_card.add_css_class("state-on")
            status_pill.add_css_class("state-on")
            status_pill.set_text(tr["status_on"])
            pause_btn.set_sensitive(True)
            pause_btn.set_label(tr["pause"])

    def refresh_status():
        if window_closed[0] or status_in_flight[0]:
            return True
        status_in_flight[0] = True
        try:
            proc = Gio.Subprocess.new(
                ["systemctl", "--user", "is-active", "--quiet", UNIT],
                Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_SILENCE,
            )
        except GLib.Error:
            status_in_flight[0] = False
            apply_status(False)
            return True

        def on_done(p, res):
            status_in_flight[0] = False
            try:
                p.wait_finish(res)
                running = p.get_successful()
            except GLib.Error:
                running = False
            apply_status(running)

        proc.wait_async(None, on_done)
        return True

    refresh_status()
    timer = GLib.timeout_add_seconds(3, refresh_status)

    def on_close(*_):
        window_closed[0] = True
        GLib.source_remove(timer)
        if search_timer[0]:
            GLib.source_remove(search_timer[0])
            search_timer[0] = 0
        return False

    win.connect("close-request", on_close)
    win.present()


def main():
    app = Adw.Application(application_id="org.cajlatland.Switcher")
    app.connect("activate", build_window)
    app.run([])


if __name__ == "__main__":
    main()
