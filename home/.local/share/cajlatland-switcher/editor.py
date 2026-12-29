"""Clean macOS-inspired Libadwaita preferences interface for Cajlatland Switcher."""
import configparser
import json
import os
import re
import sqlite3
import subprocess
import tempfile
import tomllib
from pathlib import Path

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Adw", "1")
gi.require_version("Pango", "1.0")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk, Pango

import excluded

UNIT = "cajlatland-switcher.service"
REPO = "https://github.com/cajlat1kkk/cajlatland-switcher"
CAJLATLAND_REPO = "https://github.com/cajlat1kkk/cajlatland"
CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "cajlatland-switcher"
CONFIG_PATH = CONFIG_DIR / "switcher.ini"
USER_DICT_PATH = CONFIG_DIR / "user-dictionary.tsv"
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
HYPR_INPUT_LUA = (
    Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    / "hypr"
    / "custom"
    / "input.lua"
)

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

LAYOUT_OPTIONS = [
    ("us", "English (QWERTY)"),
    ("ru", "Русский (ЙЦУКЕН)"),
    ("fr", "Français (AZERTY)"),
    ("de", "Deutsch (QWERTZ)"),
    ("es", "Español (QWERTY)"),
]
LAYOUT_CODES = [code for code, _ in LAYOUT_OPTIONS]
ENGINE_CODES = ["lite", "lm"]

DEMO_SAMPLES = {
    frozenset(("us", "ru")): ("ghbdtn", "ghtdtn", "поlтвердите", "одеть куртку", "я е знаю"),
    frozenset(("us", "de")): ("f[r", "k;nnen", "gro-", "'ndern", "deustch"),
    frozenset(("us", "fr")): ("frqn9qis", "d2j0", "2cole", "tr7s", "qvec"),
    frozenset(("us", "es")): ("espa;ol", "ni;o", "ma;ana", "a;o", "se;or"),
    frozenset(("de", "ru")): ("ghbdtn", "рфддщ", "вфтлу", "пгеут", "лжттут"),
    frozenset(("fr", "ru")): ("ghbdtn", "ищтощгк", "жуксш", "акйт9йшы", "в2о0"),
    frozenset(("es", "ru")): ("ghbdtn", "рщдф", "пкфсшфы", "уызфжщд", "тшжщ"),
    frozenset(("fr", "de")): ("qvec", "d2j0", "2cole", "kmnnen", "ùndern"),
    frozenset(("fr", "es")): ("qvec", "2cole", "espqmol", "nimq", "semor"),
    frozenset(("de", "es")): ("kñnnen", "gro'", "espaöol", "niöo", "maöana"),
}

STRINGS = {
    "en": {
        "about": "About",
        "about_comments": "Offline keyboard layout auto-switching and typo correction for Hyprland.",
        "nav_general": "General",
        "nav_languages": "Languages",
        "nav_shortcuts": "Shortcuts",
        "nav_dictionary": "Dictionary",
        "nav_learning": "Learning",
        "nav_apps": "Apps",
        "status_on": "Active",
        "status_paused": "Paused",
        "status_off": "Off",
        "sec_service": "Auto-switching",
        "opt_enabled_t": "Enable Switcher",
        "opt_enabled_on": "Active · {pair}",
        "opt_enabled_paused": "Paused · {pair}",
        "opt_enabled_off": "Service stopped",
        "opt_pause_t": "Pause temporarily",
        "opt_pause_s": "Suspend automatic replacements without stopping the service",
        "toast_enabled": "Switcher enabled",
        "toast_stopped": "Switcher stopped",
        "toast_resumed": "Resumed",
        "toast_paused": "Paused",
        "toast_pause_err": "Could not update pause state",
        "sec_test": "Test input",
        "test_desc": "Type in the wrong layout and press Space, or pick a sample below.",
        "clear": "Clear",
        "sec_layouts": "Keyboard layouts",
        "layouts_desc": "Hyprland keyboard layouts sync automatically when changed.",
        "opt_primary_t": "Primary layout",
        "opt_secondary_t": "Secondary layout",
        "toast_pair_set": "Layouts set to {pair}",
        "sec_correction": "Text correction",
        "opt_engine_t": "Correction engine",
        "engine_lite": "Lightweight (fast)",
        "engine_lm": "Context LM (smart)",
        "opt_engine_lite_s": "Instant offline engine for layout, typos, caps, spacing and grammar",
        "opt_engine_lm_s": "Adds phrase context, second-look fixes and optional commas",
        "toast_engine_set": "Engine: {mode}",
        "opt_layout_t": "Fix keyboard layout",
        "opt_layout_s": "Automatically convert words between {pair}",
        "opt_typos_t": "Fix typos",
        "opt_typos_s": "Carefully correct obvious spelling mistakes",
        "opt_mixed_t": "Mixed layout & Caps",
        "opt_mixed_s": "Repairs mixed Cyrillic/Latin words and Shift slips (ПРивет)",
        "opt_spacing_t": "Spacing, hyphens & duplicates",
        "opt_spacing_s": "Joins split words, separates glued words and fixes hyphens",
        "opt_grammar_t": "Grammar fixes",
        "opt_grammar_s": "Careful fixes for common non-standard word forms",
        "opt_commas_t": "Context commas",
        "opt_commas_s": "Adds high-confidence commas in Context LM mode",
        "sec_shift": "Shift keys",
        "shift_desc": "Holding Shift for capital letters and shortcuts stays unchanged.",
        "opt_single_t": "Switch layout",
        "opt_single_s": "Short tap on Shift",
        "opt_double_t": "Undo or convert last word",
        "opt_double_s": "Double tap on Shift",
        "opt_chord_t": "Pause auto-switching",
        "opt_chord_s": "Press both Shift keys together",
        "sec_undo": "Quick undo",
        "undo_row_t": "Undo last replacement",
        "undo_row_s": "Reverts text and remembers the word as an exception",
        "sec_dict_add": "Inspect & edit word",
        "dict_add_desc": "See how the model reads a word and override it. Changes apply immediately.",
        "dict_word_ph": "Word (e.g. typo, slang or abbreviation)",
        "dict_repl_ph": "Replace with (leave empty to keep as-is)",
        "dict_btn_keep": "Keep as-is",
        "dict_btn_save": "Save replacement",
        "dict_ai_will_fix": "Model: {verdict} · Now replaces with “{res}”",
        "dict_ai_will_keep": "Model: {verdict} · Now leaves unchanged",
        "dict_ai_gib": "wrong layout ({pct}%)",
        "dict_ai_lang": "{lang} ({pct}%)",
        "sec_dict_list": "Your dictionary",
        "dict_search_ph": "Search saved words",
        "dict_count": "{n} entries",
        "dict_empty_t": "No custom words yet",
        "dict_empty_s": "Add words above to protect slang or define custom replacements.",
        "dict_rule_keep": "Keep as-is",
        "dict_rule_repl": "Replace automatically",
        "dict_edit_heading": "Edit entry",
        "dict_edit_save": "Save",
        "dict_toast_saved": "Saved to dictionary: {word}",
        "dict_toast_deleted": "Removed from dictionary: {word}",
        "dict_toast_err": "Could not update dictionary",
        "sec_adapt": "Adaptive model",
        "adapt_desc": "Everything stays on this device. Only salted numeric weights are stored, never plain text.",
        "opt_ai_t": "Word forms and endings",
        "opt_ai_s": "Recognizes inflections, endings and new words across all 5 languages",
        "opt_ai_learn_t": "Learn from actions",
        "opt_ai_learn_s": "Adapts from accepted fixes, undos and Shift×2",
        "sec_stats": "Activity",
        "stat_steps": "Learning updates",
        "stat_accuracy": "Acceptance rate",
        "stat_exceptions": "Learned exceptions",
        "stat_watching": "Watching (1 undo): {n}",
        "reset_btn": "Reset learning data…",
        "reset_heading": "Reset learning data?",
        "reset_body": "Learned exceptions and personal adaptation weights will be cleared.",
        "cancel": "Cancel",
        "reset": "Reset",
        "toast_reset_ok": "Learning data cleared",
        "toast_reset_err": "Could not clear learning data",
        "search_ph": "Filter apps or enter a window class",
        "exc_count": "{n} excluded",
        "exc_hint": "Turn on a switch to disable auto-switching in that app.",
        "exc_read_err": "Could not read exclusion list",
        "add_custom_t": "Exclude “{term}”",
        "add_custom_s": "Custom Hyprland window class",
        "add": "Add",
        "toast_added": "Excluded {val}",
        "toast_add_err": "Could not save exclusion",
        "running_tip": "Currently open",
        "locked_tip": "Protected by built-in rule (terminal or password manager)",
        "toast_save_err": "Could not save {name}",
    },
    "ru": {
        "about": "О программе",
        "about_comments": "Локальное автопереключение раскладки и исправление опечаток для Hyprland.",
        "nav_general": "Основные",
        "nav_languages": "Языки",
        "nav_shortcuts": "Клавиши",
        "nav_dictionary": "Словарь",
        "nav_learning": "Обучение",
        "nav_apps": "Приложения",
        "status_on": "Активен",
        "status_paused": "Пауза",
        "status_off": "Выключен",
        "sec_service": "Автопереключение",
        "opt_enabled_t": "Включить Switcher",
        "opt_enabled_on": "Активен · {pair}",
        "opt_enabled_paused": "На паузе · {pair}",
        "opt_enabled_off": "Служба остановлена",
        "opt_pause_t": "Временная пауза",
        "opt_pause_s": "Приостановить автозамены без остановки службы",
        "toast_enabled": "Switcher включён",
        "toast_stopped": "Switcher остановлен",
        "toast_resumed": "Автопереключение возобновлено",
        "toast_paused": "Автопереключение на паузе",
        "toast_pause_err": "Не удалось изменить состояние паузы",
        "sec_test": "Проверка ввода",
        "test_desc": "Наберите слово в чужой раскладке и нажмите Пробел или выберите пример.",
        "clear": "Очистить",
        "sec_layouts": "Раскладки клавиатуры",
        "layouts_desc": "При изменении раскладки Hyprland синхронизируются автоматически.",
        "opt_primary_t": "Основной язык",
        "opt_secondary_t": "Вторая раскладка",
        "toast_pair_set": "Раскладки: {pair}",
        "sec_correction": "Исправление текста",
        "opt_engine_t": "Движок исправлений",
        "engine_lite": "Лёгкий (быстрый)",
        "engine_lm": "Контекстная LM (умный)",
        "opt_engine_lite_s": "Мгновенный офлайн-движок: раскладка, опечатки, Caps, пробелы и грамматика",
        "opt_engine_lm_s": "Учитывает контекст фразы, «второй взгляд» и запятые",
        "toast_engine_set": "Движок: {mode}",
        "opt_layout_t": "Исправлять раскладку",
        "opt_layout_s": "Автоматический перевод слов в паре {pair}",
        "opt_typos_t": "Исправлять опечатки",
        "opt_typos_s": "Осторожная коррекция явных ошибок набора",
        "opt_mixed_t": "Смешанная раскладка и Caps",
        "opt_mixed_s": "Чинит смешение букв в слове и залипший Shift (ПРивет)",
        "opt_spacing_t": "Пробелы, дефисы и повторы",
        "opt_spacing_s": "Склеивает разорванные слова, делит слипшиеся и ставит дефисы",
        "opt_grammar_t": "Правки грамматики",
        "opt_grammar_s": "Осторожные исправления частых разговорных ошибок",
        "opt_commas_t": "Запятые по контексту",
        "opt_commas_s": "Ставит очевидные запятые в режиме Контекстной LM",
        "sec_shift": "Клавиши Shift",
        "shift_desc": "Обычное удержание Shift для заглавных букв и сочетаний не меняется.",
        "opt_single_t": "Сменить раскладку",
        "opt_single_s": "Короткое нажатие Shift",
        "opt_double_t": "Откат или перевод слова",
        "opt_double_s": "Двойное нажатие Shift",
        "opt_chord_t": "Пауза автопереключения",
        "opt_chord_s": "Оба Shift одновременно",
        "sec_undo": "Быстрая отмена",
        "undo_row_t": "Отменить последнюю замену",
        "undo_row_s": "Возвращает исходный текст и запоминает слово как исключение",
        "sec_dict_add": "Проверить и поправить слово",
        "dict_add_desc": "Посмотрите, как модель понимает слово, и задайте своё правило. Применяется сразу.",
        "dict_word_ph": "Слово (например, сленг, опечатка или сокращение)",
        "dict_repl_ph": "На что исправлять (пусто — оставлять как есть)",
        "dict_btn_keep": "Не трогать",
        "dict_btn_save": "Сохранить замену",
        "dict_ai_will_fix": "Модель: {verdict} · Сейчас заменит на «{res}»",
        "dict_ai_will_keep": "Модель: {verdict} · Сейчас оставит как есть",
        "dict_ai_gib": "чужая раскладка ({pct}%)",
        "dict_ai_lang": "{lang} ({pct}%)",
        "sec_dict_list": "Пользовательский словарь",
        "dict_search_ph": "Поиск по словарю",
        "dict_count": "Записей: {n}",
        "dict_empty_t": "Словарь пока пуст",
        "dict_empty_s": "Добавьте слово выше, чтобы защитить его от правок или задать свою замену.",
        "dict_rule_keep": "Оставлять как есть",
        "dict_rule_repl": "Автозамена",
        "dict_edit_heading": "Изменить запись",
        "dict_edit_save": "Сохранить",
        "dict_toast_saved": "Сохранено в словарь: {word}",
        "dict_toast_deleted": "Удалено из словаря: {word}",
        "dict_toast_err": "Не удалось обновить словарь",
        "sec_adapt": "Адаптация",
        "adapt_desc": "Все данные остаются на устройстве. Сохраняются только числовые веса с солью, без текста.",
        "opt_ai_t": "Формулировки и окончания слов",
        "opt_ai_s": "Распознаёт склонения, окончания и новые слова на всех 5 языках",
        "opt_ai_learn_t": "Обучаться на действиях",
        "opt_ai_learn_s": "Учитывает принятые замены, отмены и Shift×2",
        "sec_stats": "Статистика",
        "stat_steps": "Шагов обучения",
        "stat_accuracy": "Точность",
        "stat_exceptions": "Запомненных исключений",
        "stat_watching": "Под наблюдением (1 отмена): {n}",
        "reset_btn": "Сбросить данные обучения…",
        "reset_heading": "Сбросить данные обучения?",
        "reset_body": "Запомненные исключения и личные веса адаптации будут очищены.",
        "cancel": "Отмена",
        "reset": "Сбросить",
        "toast_reset_ok": "Данные обучения сброшены",
        "toast_reset_err": "Не удалось очистить данные обучения",
        "search_ph": "Поиск приложения или класса окна",
        "exc_count": "Исключено: {n}",
        "exc_hint": "Включённый переключатель отключает автозамену в выбранном приложении.",
        "exc_read_err": "Не удалось прочитать список исключений",
        "add_custom_t": "Исключить «{term}»",
        "add_custom_s": "Класс окна Hyprland",
        "add": "Добавить",
        "toast_added": "Исключено: {val}",
        "toast_add_err": "Не удалось сохранить исключение",
        "running_tip": "Приложение открыто",
        "locked_tip": "Защищено системным правилом (терминал или менеджер паролей)",
        "toast_save_err": "Не удалось сохранить {name}",
    },
    "fr": {
        "about": "À propos",
        "about_comments": "Changement de disposition et correction de frappe hors ligne pour Hyprland.",
        "nav_general": "Général",
        "nav_languages": "Langues",
        "nav_shortcuts": "Raccourcis",
        "nav_dictionary": "Dictionnaire",
        "nav_learning": "Apprentissage",
        "nav_apps": "Apps",
        "status_on": "Actif",
        "status_paused": "Pause",
        "status_off": "Désactivé",
        "sec_service": "Basculement automatique",
        "opt_enabled_t": "Activer Switcher",
        "opt_enabled_on": "Actif · {pair}",
        "opt_enabled_paused": "En pause · {pair}",
        "opt_enabled_off": "Service arrêté",
        "opt_pause_t": "Mettre en pause",
        "opt_pause_s": "Suspendre les remplacements sans arrêter le service",
        "toast_enabled": "Switcher activé",
        "toast_stopped": "Switcher arrêté",
        "toast_resumed": "Repris",
        "toast_paused": "En pause",
        "toast_pause_err": "Impossible de modifier l'état de pause",
        "sec_test": "Test de saisie",
        "test_desc": "Tapez dans la mauvaise disposition puis Espace, ou choisissez un exemple.",
        "clear": "Effacer",
        "sec_layouts": "Dispositions clavier",
        "layouts_desc": "Les dispositions Hyprland se synchronisent automatiquement.",
        "opt_primary_t": "Disposition principale",
        "opt_secondary_t": "Seconde disposition",
        "toast_pair_set": "Dispositions : {pair}",
        "sec_correction": "Correction du texte",
        "opt_engine_t": "Moteur de correction",
        "engine_lite": "Léger (rapide)",
        "engine_lm": "LM contextuel (intelligent)",
        "opt_engine_lite_s": "Moteur hors ligne instantané : disposition, fautes, majuscules, espaces et grammaire",
        "opt_engine_lm_s": "Ajoute le contexte de phrase, le second regard et les virgules",
        "toast_engine_set": "Moteur : {mode}",
        "opt_layout_t": "Corriger la disposition",
        "opt_layout_s": "Conversion automatique pour {pair}",
        "opt_typos_t": "Corriger les fautes",
        "opt_typos_s": "Correction prudente des fautes évidentes",
        "opt_mixed_t": "Disposition mixte et Maj",
        "opt_mixed_s": "Répare les mots mixtes et les erreurs de Maj (ПРивет)",
        "opt_spacing_t": "Espaces, traits d'union et doublons",
        "opt_spacing_s": "Réunit les mots coupés, sépare les mots collés et ajoute les traits d'union",
        "opt_grammar_t": "Corrections grammaticales",
        "opt_grammar_s": "Correction prudente des formulations non standard courantes",
        "opt_commas_t": "Virgules contextuelles",
        "opt_commas_s": "Ajoute les virgules évidentes en mode LM contextuel",
        "sec_shift": "Touches Maj",
        "shift_desc": "Maintenir Maj pour les majuscules et raccourcis reste inchangé.",
        "opt_single_t": "Changer de disposition",
        "opt_single_s": "Appui court sur Maj",
        "opt_double_t": "Annuler ou convertir",
        "opt_double_s": "Double appui sur Maj",
        "opt_chord_t": "Mettre en pause",
        "opt_chord_s": "Appui simultané sur les deux Maj",
        "sec_undo": "Annulation rapide",
        "undo_row_t": "Annuler le dernier remplacement",
        "undo_row_s": "Restaure le texte et mémorise le mot comme exception",
        "sec_dict_add": "Vérifier et modifier un mot",
        "dict_add_desc": "Voyez comment le modèle lit un mot et définissez votre règle. Effet immédiat.",
        "dict_word_ph": "Mot (argot, faute ou abréviation)",
        "dict_repl_ph": "Remplacer par (vide pour garder tel quel)",
        "dict_btn_keep": "Ne pas toucher",
        "dict_btn_save": "Enregistrer",
        "dict_ai_will_fix": "Modèle : {verdict} · Remplace par « {res} »",
        "dict_ai_will_keep": "Modèle : {verdict} · Laisse tel quel",
        "dict_ai_gib": "mauvaise disposition ({pct}%)",
        "dict_ai_lang": "{lang} ({pct}%)",
        "sec_dict_list": "Votre dictionnaire",
        "dict_search_ph": "Rechercher dans le dictionnaire",
        "dict_count": "{n} entrées",
        "dict_empty_t": "Aucune règle personnalisée",
        "dict_empty_s": "Ajoutez un mot ci-dessus pour le protéger ou définir un remplacement.",
        "dict_rule_keep": "Garder tel quel",
        "dict_rule_repl": "Remplacement auto",
        "dict_edit_heading": "Modifier l'entrée",
        "dict_edit_save": "Enregistrer",
        "dict_toast_saved": "Enregistré : {word}",
        "dict_toast_deleted": "Supprimé : {word}",
        "dict_toast_err": "Impossible de mettre à jour le dictionnaire",
        "sec_adapt": "Modèle adaptatif",
        "adapt_desc": "Tout reste local. Seuls des poids numériques salés sont enregistrés, jamais de texte.",
        "opt_ai_t": "Formes et terminaisons",
        "opt_ai_s": "Reconnaît flexions, terminaisons et nouveaux mots dans les 5 langues",
        "opt_ai_learn_t": "Apprendre de vos actions",
        "opt_ai_learn_s": "S'adapte aux validations, annulations et Maj×2",
        "sec_stats": "Activité",
        "stat_steps": "Mises à jour",
        "stat_accuracy": "Taux d'acceptation",
        "stat_exceptions": "Exceptions apprises",
        "stat_watching": "En observation (1 annulation) : {n}",
        "reset_btn": "Réinitialiser les données…",
        "reset_heading": "Réinitialiser les données d'apprentissage ?",
        "reset_body": "Les exceptions apprises et les poids d'adaptation personnels seront effacés.",
        "cancel": "Annuler",
        "reset": "Réinitialiser",
        "toast_reset_ok": "Données d'apprentissage effacées",
        "toast_reset_err": "Impossible d'effacer les données",
        "search_ph": "Filtrer les applications ou saisir une classe",
        "exc_count": "{n} exclues",
        "exc_hint": "Activez un interrupteur pour désactiver le remplacement dans cette app.",
        "exc_read_err": "Impossible de lire les exclusions",
        "add_custom_t": "Exclure « {term} »",
        "add_custom_s": "Classe de fenêtre Hyprland",
        "add": "Ajouter",
        "toast_added": "Exclu : {val}",
        "toast_add_err": "Impossible d'enregistrer l'exclusion",
        "running_tip": "Ouverte actuellement",
        "locked_tip": "Protégé par règle système (terminal ou gestionnaire de mots de passe)",
        "toast_save_err": "Impossible d'enregistrer {name}",
    },
    "de": {
        "about": "Über",
        "about_comments": "Lokaler Tastaturlayout-Wechsel und Tippfehlerkorrektur für Hyprland.",
        "nav_general": "Allgemein",
        "nav_languages": "Sprachen",
        "nav_shortcuts": "Kurzbefehle",
        "nav_dictionary": "Wörterbuch",
        "nav_learning": "Lernen",
        "nav_apps": "Apps",
        "status_on": "Aktiv",
        "status_paused": "Pause",
        "status_off": "Aus",
        "sec_service": "Automatik",
        "opt_enabled_t": "Switcher aktivieren",
        "opt_enabled_on": "Aktiv · {pair}",
        "opt_enabled_paused": "Pausiert · {pair}",
        "opt_enabled_off": "Dienst gestoppt",
        "opt_pause_t": "Vorübergehend pausieren",
        "opt_pause_s": "Ersetzungen pausieren, ohne den Dienst zu beenden",
        "toast_enabled": "Switcher aktiviert",
        "toast_stopped": "Switcher gestoppt",
        "toast_resumed": "Fortgesetzt",
        "toast_paused": "Pausiert",
        "toast_pause_err": "Pausenstatus konnte nicht geändert werden",
        "sec_test": "Eingabetest",
        "test_desc": "Im falschen Layout tippen und Leertaste drücken oder ein Beispiel wählen.",
        "clear": "Leeren",
        "sec_layouts": "Tastaturlayouts",
        "layouts_desc": "Hyprland-Layouts werden automatisch synchronisiert.",
        "opt_primary_t": "Hauptsprache",
        "opt_secondary_t": "Zweites Layout",
        "toast_pair_set": "Layouts: {pair}",
        "sec_correction": "Textkorrektur",
        "opt_engine_t": "Korrektur-Engine",
        "engine_lite": "Leicht (schnell)",
        "engine_lm": "Kontext-LM (smart)",
        "opt_engine_lite_s": "Sofortige Offline-Engine für Layout, Tippfehler, Großschreibung, Abstände und Grammatik",
        "opt_engine_lm_s": "Ergänzt Satzkontext, Rückblick-Korrektur und optionale Kommas",
        "toast_engine_set": "Engine: {mode}",
        "opt_layout_t": "Layout korrigieren",
        "opt_layout_s": "Automatische Umwandlung für {pair}",
        "opt_typos_t": "Tippfehler korrigieren",
        "opt_typos_s": "Behutsame Korrektur eindeutiger Tippfehler",
        "opt_mixed_t": "Gemischtes Layout & Caps",
        "opt_mixed_s": "Korrigiert gemischte Wörter und Shift-Ausrutscher (ПРивет)",
        "opt_spacing_t": "Leerzeichen, Bindestriche & Doppelungen",
        "opt_spacing_s": "Fügt getrennte Wörter zusammen, trennt verklebte und setzt Bindestriche",
        "opt_grammar_t": "Grammatikkorrekturen",
        "opt_grammar_s": "Behutsame Korrektur häufiger umgangssprachlicher Formen",
        "opt_commas_t": "Kontext-Kommas",
        "opt_commas_s": "Setzt eindeutige Kommas im Kontext-LM-Modus",
        "sec_shift": "Umschalttasten",
        "shift_desc": "Halten der Umschalttaste für Großbuchstaben bleibt unverändert.",
        "opt_single_t": "Layout wechseln",
        "opt_single_s": "Umschalttaste kurz antippen",
        "opt_double_t": "Rückgängig oder umwandeln",
        "opt_double_s": "Umschalttaste zweimal tippen",
        "opt_chord_t": "Automatik pausieren",
        "opt_chord_s": "Beide Umschalttasten gleichzeitig",
        "sec_undo": "Rückgängig",
        "undo_row_t": "Letzte Ersetzung rückgängig machen",
        "undo_row_s": "Stellt den Text wieder her und merkt das Wort als Ausnahme",
        "sec_dict_add": "Wort prüfen und anpassen",
        "dict_add_desc": "Sieh, wie das Modell ein Wort bewertet, und lege eigene Regeln fest.",
        "dict_word_ph": "Wort (z. B. Slang, Tippfehler oder Kürzel)",
        "dict_repl_ph": "Ersetzen durch (leer lassen zum Behalten)",
        "dict_btn_keep": "Unverändert",
        "dict_btn_save": "Speichern",
        "dict_ai_will_fix": "Modell: {verdict} · Ersetzt durch „{res}“",
        "dict_ai_will_keep": "Modell: {verdict} · Bleibt unverändert",
        "dict_ai_gib": "falsches Layout ({pct}%)",
        "dict_ai_lang": "{lang} ({pct}%)",
        "sec_dict_list": "Eigenes Wörterbuch",
        "dict_search_ph": "Wörterbuch durchsuchen",
        "dict_count": "{n} Einträge",
        "dict_empty_t": "Noch keine Einträge",
        "dict_empty_s": "Füge oben ein Wort hinzu, um es zu schützen oder automatisch zu ersetzen.",
        "dict_rule_keep": "Unverändert lassen",
        "dict_rule_repl": "Automatisch ersetzen",
        "dict_edit_heading": "Eintrag bearbeiten",
        "dict_edit_save": "Speichern",
        "dict_toast_saved": "Gespeichert: {word}",
        "dict_toast_deleted": "Entfernt: {word}",
        "dict_toast_err": "Wörterbuch konnte nicht aktualisiert werden",
        "sec_adapt": "Anpassung",
        "adapt_desc": "Alle Daten bleiben lokal. Es werden nur gesalzene Gewichte gespeichert, kein Klartext.",
        "opt_ai_t": "Wortformen und Endungen",
        "opt_ai_s": "Erkennt Beugungen, Endungen und neue Wörter in allen 5 Sprachen",
        "opt_ai_learn_t": "Aus Aktionen lernen",
        "opt_ai_learn_s": "Lernt aus bestätigten Wechseln, Rückgängig und Umschalt×2",
        "sec_stats": "Aktivität",
        "stat_steps": "Lernschritte",
        "stat_accuracy": "Trefferquote",
        "stat_exceptions": "Gelernte Ausnahmen",
        "stat_watching": "Beobachtet (1× rückgängig): {n}",
        "reset_btn": "Lerndaten zurücksetzen…",
        "reset_heading": "Lerndaten zurücksetzen?",
        "reset_body": "Gelernte Ausnahmen und persönliche Anpassungsgewichte werden gelöscht.",
        "cancel": "Abbrechen",
        "reset": "Zurücksetzen",
        "toast_reset_ok": "Lerndaten gelöscht",
        "toast_reset_err": "Lerndaten konnten nicht gelöscht werden",
        "search_ph": "Apps filtern oder Fensterklasse eingeben",
        "exc_count": "{n} ausgenommen",
        "exc_hint": "Aktiviere einen Schalter, um die Automatik in dieser App auszuschalten.",
        "exc_read_err": "Ausnahmen konnten nicht gelesen werden",
        "add_custom_t": "„{term}“ ausschließen",
        "add_custom_s": "Hyprland-Fensterklasse",
        "add": "Hinzufügen",
        "toast_added": "Ausgeschlossen: {val}",
        "toast_add_err": "Ausnahme konnte nicht gespeichert werden",
        "running_tip": "Derzeit geöffnet",
        "locked_tip": "Durch Systemregel geschützt (Terminal oder Passwortmanager)",
        "toast_save_err": "{name} konnte nicht gespeichert werden",
    },
    "es": {
        "about": "Acerca de",
        "about_comments": "Cambio automático de distribución y corrección de erratas sin conexión para Hyprland.",
        "nav_general": "General",
        "nav_languages": "Idiomas",
        "nav_shortcuts": "Atajos",
        "nav_dictionary": "Diccionario",
        "nav_learning": "Aprendizaje",
        "nav_apps": "Apps",
        "status_on": "Activo",
        "status_paused": "Pausa",
        "status_off": "Desactivado",
        "sec_service": "Cambio automático",
        "opt_enabled_t": "Activar Switcher",
        "opt_enabled_on": "Activo · {pair}",
        "opt_enabled_paused": "En pausa · {pair}",
        "opt_enabled_off": "Servicio detenido",
        "opt_pause_t": "Pausar temporalmente",
        "opt_pause_s": "Suspender sustituciones sin detener el servicio",
        "toast_enabled": "Switcher activado",
        "toast_stopped": "Switcher detenido",
        "toast_resumed": "Reanudado",
        "toast_paused": "En pausa",
        "toast_pause_err": "No se pudo cambiar el estado de pausa",
        "sec_test": "Prueba de entrada",
        "test_desc": "Escribe con la distribución equivocada y pulsa Espacio o elige un ejemplo.",
        "clear": "Limpiar",
        "sec_layouts": "Distribuciones",
        "layouts_desc": "Las distribuciones de Hyprland se sincronizan automáticamente.",
        "opt_primary_t": "Idioma principal",
        "opt_secondary_t": "Segunda distribución",
        "toast_pair_set": "Distribuciones: {pair}",
        "sec_correction": "Corrección de texto",
        "opt_engine_t": "Motor de corrección",
        "engine_lite": "Ligero (rápido)",
        "engine_lm": "LM contextual (inteligente)",
        "opt_engine_lite_s": "Motor sin conexión instantáneo: distribución, erratas, mayúsculas, espacios y gramática",
        "opt_engine_lm_s": "Añade contexto de frase, revisión retrospectiva y comas opcionales",
        "toast_engine_set": "Motor: {mode}",
        "opt_layout_t": "Corregir distribución",
        "opt_layout_s": "Conversión automática para {pair}",
        "opt_typos_t": "Corregir erratas",
        "opt_typos_s": "Corrección cuidadosa de errores evidentes",
        "opt_mixed_t": "Distribución mixta y Mayús",
        "opt_mixed_s": "Repara palabras mezcladas y fallos de Mayús (ПРивет)",
        "opt_spacing_t": "Espacios, guiones y duplicados",
        "opt_spacing_s": "Une palabras partidas, separa pegadas y corrige guiones",
        "opt_grammar_t": "Correcciones gramaticales",
        "opt_grammar_s": "Corrección cuidadosa de formas coloquiales frecuentes",
        "opt_commas_t": "Comas contextuales",
        "opt_commas_s": "Inserta comas claras en modo LM contextual",
        "sec_shift": "Teclas Mayús",
        "shift_desc": "Mantener Mayús para mayúsculas y atajos sigue igual.",
        "opt_single_t": "Cambiar distribución",
        "opt_single_s": "Toque corto en Mayús",
        "opt_double_t": "Deshacer o convertir",
        "opt_double_s": "Doble toque en Mayús",
        "opt_chord_t": "Pausar cambio automático",
        "opt_chord_s": "Pulsar ambos Mayús a la vez",
        "sec_undo": "Deshacer rápido",
        "undo_row_t": "Deshacer el último reemplazo",
        "undo_row_s": "Restaura el texto y recuerda la palabra como excepción",
        "sec_dict_add": "Inspeccionar y corregir palabra",
        "dict_add_desc": "Comprueba cómo interpreta el modelo una palabra y define tu propia regla.",
        "dict_word_ph": "Palabra (jerga, errata o abreviatura)",
        "dict_repl_ph": "Reemplazar por (vacío para dejar igual)",
        "dict_btn_keep": "Dejar igual",
        "dict_btn_save": "Guardar cambio",
        "dict_ai_will_fix": "Modelo: {verdict} · Ahora cambia a «{res}»",
        "dict_ai_will_keep": "Modelo: {verdict} · Ahora no la cambia",
        "dict_ai_gib": "otra distribución ({pct}%)",
        "dict_ai_lang": "{lang} ({pct}%)",
        "sec_dict_list": "Tu diccionario",
        "dict_search_ph": "Buscar palabras guardadas",
        "dict_count": "{n} entradas",
        "dict_empty_t": "Aún no hay entradas",
        "dict_empty_s": "Añade una palabra arriba para protegerla o definir un reemplazo.",
        "dict_rule_keep": "Dejar sin cambios",
        "dict_rule_repl": "Reemplazo automático",
        "dict_edit_heading": "Editar entrada",
        "dict_edit_save": "Guardar",
        "dict_toast_saved": "Guardado en diccionario: {word}",
        "dict_toast_deleted": "Eliminado del diccionario: {word}",
        "dict_toast_err": "No se pudo actualizar el diccionario",
        "sec_adapt": "Adaptación",
        "adapt_desc": "Todo queda en este equipo. Solo se guardan pesos numéricos con sal, nunca texto plano.",
        "opt_ai_t": "Formas y terminaciones",
        "opt_ai_s": "Reconoce flexiones, terminaciones y palabras nuevas en los 5 idiomas",
        "opt_ai_learn_t": "Aprender de tus acciones",
        "opt_ai_learn_s": "Se adapta a cambios aceptados, deshacer y Mayús×2",
        "sec_stats": "Actividad",
        "stat_steps": "Pasos de aprendizaje",
        "stat_accuracy": "Precisión",
        "stat_exceptions": "Excepciones aprendidas",
        "stat_watching": "En observación (1 deshacer): {n}",
        "reset_btn": "Restablecer datos de aprendizaje…",
        "reset_heading": "¿Restablecer los datos de aprendizaje?",
        "reset_body": "Se borrarán las excepciones aprendidas y los pesos personales.",
        "cancel": "Cancelar",
        "reset": "Restablecer",
        "toast_reset_ok": "Datos de aprendizaje borrados",
        "toast_reset_err": "No se pudieron borrar los datos",
        "search_ph": "Filtrar apps o escribir clase de ventana",
        "exc_count": "{n} excluidas",
        "exc_hint": "Activa un interruptor para desactivar las sustituciones en esa app.",
        "exc_read_err": "No se pudo leer la lista de exclusiones",
        "add_custom_t": "Excluir «{term}»",
        "add_custom_s": "Clase de ventana Hyprland",
        "add": "Añadir",
        "toast_added": "Excluido: {val}",
        "toast_add_err": "No se pudo guardar la exclusión",
        "running_tip": "Abierta ahora",
        "locked_tip": "Protegido por regla del sistema (terminal o gestor de contraseñas)",
        "toast_save_err": "No se pudo guardar {name}",
    },
}


CSS = b"""
/* Graphite Studio fallback theme on Libadwaita */
window, .background {
    background-color: #11100E;
    color: #EDE8E3;
}
.apple-sidebar-pane {
    background-color: #0D0C0B;
    border-right: 1px solid rgba(255, 255, 255, 0.06);
}
.apple-sidebar-top {
    padding: 12px 14px 10px 14px;
    min-height: 46px;
}
.apple-brand-name {
    font-size: 13px;
    font-weight: 700;
    letter-spacing: -0.2px;
    color: #EDE8E3;
}
.apple-brand-status {
    font-size: 11px;
    color: #9A938C;
}
.status-dot {
    min-width: 7px;
    min-height: 7px;
    border-radius: 999px;
}
.status-dot.state-on {
    background-color: #7BAE7F;
}
.status-dot.state-paused {
    background-color: #D9B26F;
}
.status-dot.state-off {
    background-color: #6B6560;
}

list.apple-nav {
    background-color: transparent;
    padding: 4px 10px;
}
list.apple-nav > row {
    border-radius: 999px;
    padding: 0 12px;
    margin: 2px 0;
    min-height: 36px;
    color: #9A938C;
    transition: background-color 110ms ease, color 110ms ease;
}
list.apple-nav > row:hover {
    background-color: rgba(255, 255, 255, 0.04);
    color: #EDE8E3;
}
list.apple-nav > row:selected {
    background-color: #E8B98A;
    color: #141210;
}
list.apple-nav > row:selected label {
    color: #141210;
    font-weight: 600;
}
list.apple-nav > row:selected image {
    color: #141210;
}

.nav-tile {
    min-width: 22px;
    min-height: 22px;
    border-radius: 999px;
    color: #EDE8E3;
}
.nav-tile image {
    color: #EDE8E3;
}
.tile-blue   { background-color: #545D6B; }
.tile-indigo { background-color: #65586E; }
.tile-orange { background-color: #785A50; }
.tile-pink   { background-color: #6E585E; }
.tile-green  { background-color: #4F635B; }
.tile-slate  { background-color: #6E624F; }

.apple-nav-label {
    font-size: 13px;
}

.apple-sidebar-footer {
    padding: 8px 10px 10px 10px;
}
button.apple-about-btn {
    border-radius: 999px;
    padding: 6px 12px;
    font-size: 12px;
    color: #9A938C;
    background: transparent;
}
button.apple-about-btn:hover {
    color: #EDE8E3;
    background-color: rgba(255, 255, 255, 0.04);
}

.apple-page-title {
    font-size: 14px;
    font-weight: 600;
    letter-spacing: -0.1px;
    color: #EDE8E3;
}

/* Inset grouped cards (14px radius, quiet hairline border) */
list.boxed-list {
    background-color: #1A1816;
    border-radius: 14px;
    border: 1px solid rgba(255, 255, 255, 0.06);
    box-shadow: none;
}
list.boxed-list > row {
    min-height: 46px;
    background-color: transparent;
    color: #EDE8E3;
}
list.boxed-list > row:not(:first-child) {
    border-top: 1px solid rgba(255, 255, 255, 0.06);
}

.apple-shortcut {
    font-size: 12px;
    font-weight: 600;
    letter-spacing: 0.4px;
    color: #9A938C;
    background-color: #211E1B;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 999px;
    padding: 2px 10px;
}

.apple-stat-val {
    font-size: 13px;
    font-weight: 600;
    font-variant-numeric: tabular-nums;
    color: #EDE8E3;
}

.apple-input-box {
    background-color: #1A1816;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 12px;
    transition: border-color 140ms ease;
}
.apple-input-box:focus-within {
    border-color: #E8B98A;
}
.apple-input-box textview,
.apple-input-box textview text {
    background-color: transparent;
    color: #EDE8E3;
    font-size: 13px;
}

button.apple-sample {
    background-color: #211E1B;
    border: 1px solid rgba(255, 255, 255, 0.06);
    box-shadow: none;
    padding: 3px 10px;
    min-height: 24px;
    border-radius: 999px;
    font-family: monospace;
    font-size: 12px;
    color: #9A938C;
}
button.apple-sample:hover {
    color: #EDE8E3;
    border-color: rgba(232, 185, 138, 0.34);
    background-color: rgba(232, 185, 138, 0.14);
}

.apple-preview-line {
    font-size: 12px;
    color: #E8B98A;
    padding: 2px 2px 0 2px;
}

button.apple-destructive-link {
    background: transparent;
    border: 1px solid rgba(212, 106, 106, 0.25);
    box-shadow: none;
    color: #D46A6A;
    font-size: 13px;
    font-weight: 500;
    padding: 6px 14px;
    border-radius: 999px;
}
button.apple-destructive-link:hover {
    background-color: rgba(212, 106, 106, 0.12);
}
button.apple-destructive-link:disabled {
    opacity: 0.36;
}

.running-dot {
    min-width: 6px;
    min-height: 6px;
    border-radius: 999px;
    background-color: #7BAE7F;
    margin-right: 4px;
}

.apple-search {
    background-color: #211E1B;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 999px;
    min-height: 34px;
    color: #EDE8E3;
}
.apple-search:focus-within {
    border-color: #E8B98A;
}
.apple-muted-meta {
    font-size: 11px;
    color: #6B6560;
    font-variant-numeric: tabular-nums;
}
.apple-dict-form {
    background-color: #1A1816;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 14px;
    padding: 14px;
}
.apple-dict-entry {
    background-color: #211E1B;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 999px;
    min-height: 34px;
    color: #EDE8E3;
}
.apple-dict-entry:focus-within {
    border-color: #E8B98A;
}
button.apple-action-btn {
    border-radius: 999px;
    padding: 6px 14px;
    min-height: 30px;
    font-size: 12px;
    font-weight: 600;
    background-color: #211E1B;
    color: #EDE8E3;
    border: 1px solid rgba(255, 255, 255, 0.06);
}
button.apple-action-btn:hover {
    background-color: rgba(255, 255, 255, 0.06);
}
button.suggested-action {
    border-radius: 999px;
    background-color: #E8B98A;
    color: #141210;
    font-weight: 600;
    border: none;
}
button.suggested-action:hover {
    background-color: #D9A479;
}
switch {
    background-color: #211E1B;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 999px;
}
switch:checked {
    background-color: #E8B98A;
    border-color: #E8B98A;
}
switch slider {
    background-color: #EDE8E3;
    border-radius: 999px;
}
switch:checked slider {
    background-color: #141210;
}
popover > contents {
    background-color: #1D1A17;
    border: 1px solid rgba(255, 255, 255, 0.06);
    border-radius: 10px;
    color: #EDE8E3;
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


def _norm_layout(code, fallback):
    code = (code or "").strip().lower()
    if code == "en":
        code = "us"
    return code if code in LAYOUT_CODES else fallback


def format_pair(primary, secondary):
    return f"{primary.upper()} ↔ {secondary.upper()}"


def preferences():
    cfg = configparser.ConfigParser()
    keys = (
        "enabled",
        "layout",
        "typos",
        "single",
        "double",
        "chord",
        "ai",
        "ai_learning",
        "mixed_caps",
        "spacing",
        "grammar",
        "commas",
    )
    try:
        cfg.read(CONFIG_PATH)
        out = {k: cfg.getboolean("Switcher", k, fallback=True) for k in keys}
        raw_p = cfg.get("Switcher", "primary", fallback=cfg.get("Switcher", "latin", fallback="us"))
        raw_s = cfg.get("Switcher", "secondary", fallback="ru")
        raw_eng = cfg.get("Switcher", "engine", fallback="lm").strip().lower()
    except (ValueError, configparser.Error):
        out = {k: (k != "enabled") for k in keys}
        raw_p, raw_s, raw_eng = "us", "ru", "lm"
    p = _norm_layout(raw_p, "us")
    s = _norm_layout(raw_s, "ru")
    if p == s:
        s = "us" if p == "ru" else "ru"
    out["primary"] = p
    out["secondary"] = s
    out["engine"] = raw_eng if raw_eng in ENGINE_CODES else "lm"
    return out


def save_preferences(values):
    cfg = configparser.ConfigParser()
    section = {}
    for k, v in values.items():
        section[k] = str(v).lower() if isinstance(v, bool) else str(v)
    cfg["Switcher"] = section
    CONFIG_PATH.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=CONFIG_PATH.parent, delete=False, encoding="utf-8") as f:
        cfg.write(f, space_around_delimiters=False)
    os.replace(f.name, CONFIG_PATH)


def load_user_dict():
    entries = {}
    if not USER_DICT_PATH.is_file():
        return entries
    try:
        for raw in USER_DICT_PATH.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if "\t" in line:
                src, dst = line.split("\t", 1)
                src = src.strip().lower()
                dst = dst.strip()
                if src:
                    entries[src] = "" if (not dst or dst.lower() == src) else dst
            else:
                entries[line.lower()] = ""
    except OSError:
        pass
    return entries


def save_user_dict(entries):
    CONFIG_DIR.mkdir(mode=0o700, parents=True, exist_ok=True)
    lines = ["# Cajlatland Switcher user dictionary (word  OR  word<TAB>replacement)"]
    for word in sorted(entries.keys()):
        repl = entries[word].strip()
        if repl and repl.lower() != word:
            lines.append(f"{word}\t{repl}")
        else:
            lines.append(word)
    content = "\n".join(lines) + "\n"
    with tempfile.NamedTemporaryFile(mode="w", dir=CONFIG_DIR, delete=False, encoding="utf-8") as f:
        f.write(content)
    os.chmod(f.name, 0o600)
    os.replace(f.name, USER_DICT_PATH)


def teach_ai(signal, orig, repl, primary="us", secondary="ru"):
    if not ENGINE_BIN.is_file() or not orig:
        return
    try:
        subprocess.Popen(
            [str(ENGINE_BIN), "ai-teach", str(signal), orig, repl or orig, primary, secondary],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError:
        pass


def inspect_ai(word):
    if not ENGINE_BIN.is_file() or not word:
        return None
    try:
        out = subprocess.check_output(
            [str(ENGINE_BIN), "ai-inspect", word],
            text=True,
            timeout=0.5,
        )
        return json.loads(out)
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def apply_hypr_layouts(primary, secondary):
    layouts = f"{primary},{secondary}"
    try:
        subprocess.Popen(
            ["hyprctl", "keyword", "input:kb_layout", layouts],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError:
        pass
    try:
        if HYPR_INPUT_LUA.is_file():
            content = HYPR_INPUT_LUA.read_text(encoding="utf-8")
            updated, count = re.subn(
                r'(kb_layout\s*=\s*")[^"]+(")',
                rf"\g<1>{layouts}\g<2>",
                content,
                count=1,
            )
            if count and updated != content:
                with tempfile.NamedTemporaryFile(
                    mode="w", dir=HYPR_INPUT_LUA.parent, delete=False, encoding="utf-8"
                ) as f:
                    f.write(updated)
                os.replace(f.name, HYPR_INPUT_LUA)
    except OSError:
        pass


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
    if STATE_DB.exists():
        with sqlite3.connect(STATE_DB) as conn:
            for table in ("ignored", "rejections"):
                conn.execute(
                    f"DELETE FROM {table}"
                    if conn.execute(
                        "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", (table,)
                    ).fetchone()
                    else "SELECT 1"
                )
    ai_bin = STATE_DB.with_name("ai_model.bin")
    if ENGINE_BIN.is_file():
        try:
            subprocess.run(
                [str(ENGINE_BIN), "ai-reset"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=1.0,
            )
            return
        except (OSError, subprocess.SubprocessError):
            pass
    try:
        if ai_bin.exists():
            ai_bin.unlink()
    except OSError:
        pass


def ai_stats():
    if not ENGINE_BIN.is_file():
        return None
    try:
        out = subprocess.check_output(
            [str(ENGINE_BIN), "ai-stats"],
            text=True,
            timeout=0.6,
        )
        return json.loads(out)
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def preview_engine(sample, primary="us", secondary="ru", values=None):
    if not ENGINE_BIN.is_file():
        return None
    cmd = [str(ENGINE_BIN), "correct", "--primary", primary, "--secondary", secondary]
    if values:
        eng = values.get("engine", "lm")
        cmd += ["--engine", eng]
        if eng == "lm" and values.get("commas", True):
            cmd.append("--commas")
        if not values.get("mixed_caps", True):
            cmd.append("--no-mixed-caps")
        if not values.get("spacing", True):
            cmd.append("--no-spacing")
        if not values.get("grammar", True):
            cmd.append("--no-grammar")
    try:
        out = subprocess.check_output(
            cmd,
            input=sample,
            text=True,
            timeout=0.5,
        )
        return out
    except (OSError, subprocess.SubprocessError):
        return None


def make_nav_row(page_id, icon_name, tile_class, label_text):
    row = Gtk.ListBoxRow()
    row.page_id = page_id
    box = Gtk.Box(
        orientation=Gtk.Orientation.HORIZONTAL,
        spacing=10,
        hexpand=True,
        valign=Gtk.Align.CENTER,
    )
    tile = Gtk.CenterBox(
        css_classes=["nav-tile", tile_class],
        halign=Gtk.Align.CENTER,
        valign=Gtk.Align.CENTER,
        hexpand=False,
        vexpand=False,
    )
    tile.set_size_request(22, 22)
    ico = Gtk.Image(
        icon_name=icon_name,
        pixel_size=13,
        halign=Gtk.Align.CENTER,
        valign=Gtk.Align.CENTER,
        hexpand=False,
        vexpand=False,
    )
    tile.set_center_widget(ico)
    lbl = Gtk.Label(
        label=label_text,
        xalign=0,
        hexpand=True,
        valign=Gtk.Align.CENTER,
        single_line_mode=True,
        ellipsize=Pango.EllipsizeMode.END,
        css_classes=["apple-nav-label"],
    )
    box.append(tile)
    box.append(lbl)
    row.set_child(box)
    return row


def make_shortcut_label(text):
    lbl = Gtk.Label(label=text, css_classes=["apple-shortcut"])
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

    win = Adw.ApplicationWindow(application=app, title="Switcher")
    win.set_icon_name("cajlatland-switcher")
    win.set_default_size(780, 560)
    win.set_size_request(640, 440)

    toast_overlay = Adw.ToastOverlay()
    win.set_content(toast_overlay)

    def show_toast(msg):
        toast = Adw.Toast.new(msg)
        toast.set_timeout(2)
        toast_overlay.add_toast(toast)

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

    # ═══════════════════════════════════════════════════════════════════════
    # TWO-PANE MACOS SYSTEM SETTINGS SPLIT VIEW
    # ═══════════════════════════════════════════════════════════════════════
    split = Adw.NavigationSplitView(
        min_sidebar_width=216,
        max_sidebar_width=236,
        sidebar_width_fraction=0.28,
    )
    toast_overlay.set_child(split)

    # --- Left Sidebar (single-line flush header + crisp 1-line nav tabs) ---
    sidebar_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, css_classes=["apple-sidebar-pane"])

    top_handle = Gtk.WindowHandle()
    brand = Gtk.Box(spacing=9, css_classes=["apple-sidebar-top"], valign=Gtk.Align.CENTER)
    brand_ico = Gtk.Image(icon_name="cajlatland-switcher", pixel_size=24, valign=Gtk.Align.CENTER)
    brand.append(brand_ico)
    brand.append(
        Gtk.Label(
            label="Switcher",
            xalign=0,
            hexpand=True,
            single_line_mode=True,
            css_classes=["apple-brand-name"],
            valign=Gtk.Align.CENTER,
        )
    )
    status_dot = Gtk.Box(css_classes=["status-dot", "state-off"], valign=Gtk.Align.CENTER)
    status_text = Gtk.Label(
        label=tr["status_off"],
        single_line_mode=True,
        css_classes=["apple-brand-status"],
        valign=Gtk.Align.CENTER,
    )
    brand.append(status_dot)
    brand.append(status_text)
    top_handle.set_child(brand)
    sidebar_box.append(top_handle)

    nav_list = Gtk.ListBox(
        selection_mode=Gtk.SelectionMode.SINGLE,
        css_classes=["apple-nav"],
        vexpand=True,
    )
    nav_items = [
        ("general", "input-keyboard-symbolic", "tile-blue", tr["nav_general"]),
        ("languages", "preferences-desktop-locale-symbolic", "tile-indigo", tr["nav_languages"]),
        ("shortcuts", "preferences-desktop-keyboard-shortcuts-symbolic", "tile-orange", tr["nav_shortcuts"]),
        ("dictionary", "accessories-dictionary-symbolic", "tile-pink", tr["nav_dictionary"]),
        ("learning", "emblem-default-symbolic", "tile-green", tr["nav_learning"]),
        ("apps", "view-grid-symbolic", "tile-slate", tr["nav_apps"]),
    ]
    nav_titles = {pid: title for pid, _, _, title in nav_items}
    nav_rows = {}
    for pid, ico, tile_cls, title in nav_items:
        row = make_nav_row(pid, ico, tile_cls, title)
        nav_rows[pid] = row
        nav_list.append(row)
    sidebar_box.append(nav_list)

    sidebar_footer = Gtk.Box(css_classes=["apple-sidebar-footer"])
    about_btn = Gtk.Button(css_classes=["flat", "apple-about-btn"], hexpand=True)
    about_inner = Gtk.Box(spacing=8, valign=Gtk.Align.CENTER)
    about_inner.append(Gtk.Image(icon_name="help-about-symbolic", pixel_size=14, valign=Gtk.Align.CENTER))
    about_inner.append(Gtk.Label(label=tr["about"], xalign=0, single_line_mode=True, valign=Gtk.Align.CENTER))
    about_btn.set_child(about_inner)
    about_btn.connect("clicked", open_about)
    sidebar_footer.append(about_btn)
    sidebar_box.append(sidebar_footer)

    sidebar_page = Adw.NavigationPage.new(sidebar_box, "Switcher")
    split.set_sidebar(sidebar_page)

    # --- Right Content Pane ---
    content_toolbar = Adw.ToolbarView()
    content_header = Adw.HeaderBar()
    content_title = Gtk.Label(label=tr["nav_general"], css_classes=["apple-page-title"])
    content_header.set_title_widget(content_title)
    content_toolbar.add_top_bar(content_header)

    stack = Gtk.Stack(
        transition_type=Gtk.StackTransitionType.CROSSFADE,
        transition_duration=110,
    )
    content_toolbar.set_content(stack)
    content_page = Adw.NavigationPage.new(content_toolbar, tr["nav_general"])
    split.set_content(content_page)

    def bind_switch(group, key, title, subtitle="", prefix_widget=None):
        row = Adw.SwitchRow(title=title, subtitle=subtitle, active=values[key])
        if prefix_widget is not None:
            row.add_suffix(prefix_widget)

        def on_changed(widget, _pspec):
            values[key] = widget.get_active()
            save_preferences(values)

        row.connect("notify::active", on_changed)
        group.add(row)
        return row

    # ═══════════════════════════════════════════════════════════════════════
    # PAGE 1: GENERAL
    # ═══════════════════════════════════════════════════════════════════════
    general_page = Adw.PreferencesPage()

    service_group = Adw.PreferencesGroup(title=tr["sec_service"])
    enabled_row = Adw.SwitchRow(
        title=tr["opt_enabled_t"],
        subtitle=tr["opt_enabled_off"],
        active=values["enabled"],
    )
    pause_row = Adw.SwitchRow(
        title=tr["opt_pause_t"],
        subtitle=tr["opt_pause_s"],
        active=is_paused(),
        sensitive=values["enabled"],
    )
    service_group.add(enabled_row)
    service_group.add(pause_row)
    general_page.add(service_group)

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

    def on_pause_toggled(widget, _pspec):
        if syncing_state[0]:
            return
        pf = pause_file()
        want_pause = widget.get_active()
        try:
            if want_pause:
                pf.write_text("1", encoding="utf-8")
                show_toast(tr["toast_paused"])
            elif pf.exists():
                pf.unlink()
                show_toast(tr["toast_resumed"])
        except OSError:
            show_toast(tr["toast_pause_err"])
        refresh_status()

    enabled_row.connect("notify::active", on_master_toggled)
    pause_row.connect("notify::active", on_pause_toggled)

    test_group = Adw.PreferencesGroup(title=tr["sec_test"], description=tr["test_desc"])
    clear_btn = Gtk.Button(label=tr["clear"], css_classes=["flat"])
    clear_btn.set_valign(Gtk.Align.CENTER)
    test_group.set_header_suffix(clear_btn)

    test_wrap = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
    field = Gtk.TextView(
        wrap_mode=Gtk.WrapMode.WORD_CHAR,
        left_margin=12,
        right_margin=12,
        top_margin=10,
        bottom_margin=10,
    )
    field_scroll = Gtk.ScrolledWindow(
        min_content_height=82,
        css_classes=["apple-input-box"],
    )
    field_scroll.set_child(field)
    test_wrap.append(field_scroll)

    preview_label = Gtk.Label(xalign=0, wrap=True, css_classes=["apple-preview-line"])
    preview_label.set_visible(False)
    test_wrap.append(preview_label)

    samples_flow = Gtk.FlowBox(
        selection_mode=Gtk.SelectionMode.NONE,
        column_spacing=4,
        row_spacing=2,
        max_children_per_line=8,
        homogeneous=False,
    )

    def rebuild_samples():
        while child := samples_flow.get_first_child():
            samples_flow.remove(child)
        samples = DEMO_SAMPLES.get(
            frozenset((values["primary"], values["secondary"])),
            DEMO_SAMPLES[frozenset(("us", "ru"))],
        )
        for sample in samples:
            btn = Gtk.Button(label=sample, css_classes=["apple-sample"])

            def on_sample(_b, text=sample):
                res = preview_engine(text, values["primary"], values["secondary"], values)
                if res is not None:
                    preview_label.set_markup(
                        f"<tt>{GLib.markup_escape_text(text)}</tt>  →  <b>{GLib.markup_escape_text(res)}</b>"
                    )
                    preview_label.set_visible(True)
                field.get_buffer().set_text(text)
                field.grab_focus()

            btn.connect("clicked", on_sample)
            samples_flow.append(btn)

    rebuild_samples()
    test_wrap.append(samples_flow)
    test_group.add(test_wrap)
    general_page.add(test_group)

    def on_clear(*_):
        field.get_buffer().set_text("")
        preview_label.set_visible(False)
        field.grab_focus()

    clear_btn.connect("clicked", on_clear)
    stack.add_named(general_page, "general")

    # ═══════════════════════════════════════════════════════════════════════
    # PAGE 2: LANGUAGES
    # ═══════════════════════════════════════════════════════════════════════
    languages_page = Adw.PreferencesPage()

    lang_group = Adw.PreferencesGroup(title=tr["sec_layouts"], description=tr["layouts_desc"])
    layout_labels = [label for _, label in LAYOUT_OPTIONS]
    primary_row = Adw.ComboRow(
        title=tr["opt_primary_t"],
        model=Gtk.StringList.new(layout_labels),
        selected=LAYOUT_CODES.index(values["primary"]),
    )
    secondary_row = Adw.ComboRow(
        title=tr["opt_secondary_t"],
        model=Gtk.StringList.new(layout_labels),
        selected=LAYOUT_CODES.index(values["secondary"]),
    )
    lang_group.add(primary_row)
    lang_group.add(secondary_row)
    languages_page.add(lang_group)

    corr_group = Adw.PreferencesGroup(title=tr["sec_correction"])
    engine_labels = [tr["engine_lite"], tr["engine_lm"]]
    engine_row = Adw.ComboRow(
        title=tr["opt_engine_t"],
        subtitle=tr["opt_engine_lm_s"] if values["engine"] == "lm" else tr["opt_engine_lite_s"],
        model=Gtk.StringList.new(engine_labels),
        selected=ENGINE_CODES.index(values["engine"]),
    )
    corr_group.add(engine_row)

    layout_switch_row = bind_switch(
        corr_group,
        "layout",
        tr["opt_layout_t"],
        tr["opt_layout_s"].format(pair=format_pair(values["primary"], values["secondary"])),
    )
    bind_switch(corr_group, "typos", tr["opt_typos_t"], tr["opt_typos_s"])
    bind_switch(corr_group, "mixed_caps", tr["opt_mixed_t"], tr["opt_mixed_s"])
    bind_switch(corr_group, "spacing", tr["opt_spacing_t"], tr["opt_spacing_s"])
    bind_switch(corr_group, "grammar", tr["opt_grammar_t"], tr["opt_grammar_s"])
    commas_row = bind_switch(corr_group, "commas", tr["opt_commas_t"], tr["opt_commas_s"])
    commas_row.set_sensitive(values["engine"] == "lm")
    languages_page.add(corr_group)

    def on_engine_changed(*_):
        idx = engine_row.get_selected()
        if idx >= len(ENGINE_CODES):
            return
        new_eng = ENGINE_CODES[idx]
        if new_eng == values["engine"]:
            return
        values["engine"] = new_eng
        save_preferences(values)
        engine_row.set_subtitle(
            tr["opt_engine_lm_s"] if new_eng == "lm" else tr["opt_engine_lite_s"]
        )
        commas_row.set_sensitive(new_eng == "lm")
        show_toast(tr["toast_engine_set"].format(mode=engine_labels[idx]))

    engine_row.connect("notify::selected", on_engine_changed)

    syncing_pair = [False]

    def on_layout_pair_changed(changed_key):
        if syncing_pair[0]:
            return
        new_p = LAYOUT_CODES[primary_row.get_selected()]
        new_s = LAYOUT_CODES[secondary_row.get_selected()]
        if new_p == new_s:
            syncing_pair[0] = True
            if changed_key == "primary":
                new_s = values["primary"] if values["primary"] != new_p else ("us" if new_p == "ru" else "ru")
                secondary_row.set_selected(LAYOUT_CODES.index(new_s))
            else:
                new_p = values["secondary"] if values["secondary"] != new_s else ("us" if new_s == "ru" else "ru")
                primary_row.set_selected(LAYOUT_CODES.index(new_p))
            syncing_pair[0] = False
        if new_p == values["primary"] and new_s == values["secondary"]:
            return
        values["primary"] = new_p
        values["secondary"] = new_s
        save_preferences(values)
        apply_hypr_layouts(new_p, new_s)
        pair_label = format_pair(new_p, new_s)
        layout_switch_row.set_subtitle(tr["opt_layout_s"].format(pair=pair_label))
        preview_label.set_visible(False)
        rebuild_samples()
        refresh_status()
        if values["enabled"]:
            subprocess.Popen(["systemctl", "--user", "restart", UNIT])
        show_toast(tr["toast_pair_set"].format(pair=pair_label))

    primary_row.connect("notify::selected", lambda *_: on_layout_pair_changed("primary"))
    secondary_row.connect("notify::selected", lambda *_: on_layout_pair_changed("secondary"))
    stack.add_named(languages_page, "languages")

    # ═══════════════════════════════════════════════════════════════════════
    # PAGE 3: SHORTCUTS
    # ═══════════════════════════════════════════════════════════════════════
    shortcuts_page = Adw.PreferencesPage()

    shift_group = Adw.PreferencesGroup(title=tr["sec_shift"], description=tr["shift_desc"])
    bind_switch(shift_group, "single", tr["opt_single_t"], tr["opt_single_s"], make_shortcut_label("⇧"))
    bind_switch(shift_group, "double", tr["opt_double_t"], tr["opt_double_s"], make_shortcut_label("⇧⇧"))
    bind_switch(shift_group, "chord", tr["opt_chord_t"], tr["opt_chord_s"], make_shortcut_label("L⇧  R⇧"))
    shortcuts_page.add(shift_group)

    undo_group = Adw.PreferencesGroup(title=tr["sec_undo"])
    undo_row = Adw.ActionRow(title=tr["undo_row_t"], subtitle=tr["undo_row_s"])
    undo_row.add_suffix(make_shortcut_label("⎋  /  ⌫⌫"))
    undo_group.add(undo_row)
    shortcuts_page.add(undo_group)

    stack.add_named(shortcuts_page, "shortcuts")

    # ═══════════════════════════════════════════════════════════════════════
    # PAGE 4: DICTIONARY (AI WORD INSPECTOR + USER OVERRIDES)
    # ═══════════════════════════════════════════════════════════════════════
    dict_scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER)
    dict_clamp = Adw.Clamp(
        maximum_size=560,
        margin_top=18,
        margin_bottom=24,
        margin_start=18,
        margin_end=18,
    )
    dict_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
    dict_clamp.set_child(dict_box)
    dict_scroll.set_child(dict_clamp)

    # Top: inspect word & add/edit rule
    dict_add_section = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
    dict_add_section.append(Gtk.Label(label=tr["sec_dict_add"], xalign=0, css_classes=["heading"]))
    dict_add_section.append(
        Gtk.Label(label=tr["dict_add_desc"], xalign=0, wrap=True, css_classes=["apple-muted-meta"])
    )

    dict_form = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, css_classes=["apple-dict-form"])
    dict_word_entry = Gtk.Entry(placeholder_text=tr["dict_word_ph"], css_classes=["apple-dict-entry"])
    dict_repl_entry = Gtk.Entry(placeholder_text=tr["dict_repl_ph"], css_classes=["apple-dict-entry"])
    dict_inspect_lbl = Gtk.Label(xalign=0, wrap=True, css_classes=["apple-muted-meta"])
    dict_inspect_lbl.set_visible(False)

    dict_btn_row = Gtk.Box(spacing=8, halign=Gtk.Align.END)
    dict_keep_btn = Gtk.Button(label=tr["dict_btn_keep"], css_classes=["apple-action-btn"])
    dict_save_btn = Gtk.Button(
        label=tr["dict_btn_save"],
        css_classes=["suggested-action", "apple-action-btn"],
    )
    dict_keep_btn.set_sensitive(False)
    dict_save_btn.set_sensitive(False)
    dict_btn_row.append(dict_keep_btn)
    dict_btn_row.append(dict_save_btn)

    dict_form.append(dict_word_entry)
    dict_form.append(dict_repl_entry)
    dict_form.append(dict_inspect_lbl)
    dict_form.append(dict_btn_row)
    dict_add_section.append(dict_form)
    dict_box.append(dict_add_section)

    # Bottom: editable list of user dictionary entries
    dict_list_section = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
    dict_list_header = Gtk.Box(spacing=10)
    dict_list_header.append(
        Gtk.Label(label=tr["sec_dict_list"], xalign=0, hexpand=True, css_classes=["heading"])
    )
    dict_count_lbl = Gtk.Label(
        label=tr["dict_count"].format(n=0),
        css_classes=["apple-muted-meta"],
        valign=Gtk.Align.CENTER,
    )
    dict_list_header.append(dict_count_lbl)
    dict_list_section.append(dict_list_header)

    dict_search = Gtk.SearchEntry(placeholder_text=tr["dict_search_ph"], css_classes=["apple-search"])
    dict_list_section.append(dict_search)

    dict_listbox = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE, css_classes=["boxed-list"])
    dict_list_section.append(dict_listbox)
    dict_box.append(dict_list_section)

    inspect_timer = [0]

    def update_dict_inspect():
        inspect_timer[0] = 0
        word = dict_word_entry.get_text().strip()
        if not word or any(c.isspace() for c in word):
            dict_inspect_lbl.set_visible(False)
            return False
        info = inspect_ai(word)
        res = preview_engine(word, values["primary"], values["secondary"], values)
        verdict = "—"
        if info:
            lang_scores = [(k, info.get(k, 0.0)) for k in ("us", "ru", "fr", "de", "es")]
            best_l, best_p = max(lang_scores, key=lambda kv: kv[1])
            gib_p = info.get("gibberish", 0.0)
            if gib_p >= best_p:
                verdict = tr["dict_ai_gib"].format(pct=int(round(gib_p * 100)))
            else:
                verdict = tr["dict_ai_lang"].format(lang=best_l.upper(), pct=int(round(best_p * 100)))
        if res is not None and res != word:
            dict_inspect_lbl.set_text(tr["dict_ai_will_fix"].format(verdict=verdict, res=res))
        else:
            dict_inspect_lbl.set_text(tr["dict_ai_will_keep"].format(verdict=verdict))
        dict_inspect_lbl.set_visible(True)
        return False

    def on_dict_inputs_changed(*_):
        word = dict_word_entry.get_text().strip()
        repl = dict_repl_entry.get_text().strip()
        valid_word = bool(word) and not any(c.isspace() for c in word)
        dict_keep_btn.set_sensitive(valid_word)
        dict_save_btn.set_sensitive(valid_word and bool(repl) and repl.lower() != word.lower())
        if inspect_timer[0]:
            GLib.source_remove(inspect_timer[0])
        if valid_word:
            inspect_timer[0] = GLib.timeout_add(160, update_dict_inspect)
        else:
            dict_inspect_lbl.set_visible(False)

    dict_word_entry.connect("changed", on_dict_inputs_changed)
    dict_repl_entry.connect("changed", on_dict_inputs_changed)

    def upsert_dict_entry(word, repl):
        key = word.strip().lower()
        clean_repl = repl.strip()
        if not key or any(c.isspace() for c in key):
            return
        try:
            entries = load_user_dict()
            entries[key] = "" if (not clean_repl or clean_repl.lower() == key) else clean_repl
            save_user_dict(entries)
            if values["ai_learning"]:
                if entries[key]:
                    teach_ai(2, key, entries[key], values["primary"], values["secondary"])
                else:
                    teach_ai(0, key, key, values["primary"], values["secondary"])
            show_toast(tr["dict_toast_saved"].format(word=key))
            render_dictionary()
            on_dict_inputs_changed()
        except OSError:
            show_toast(tr["dict_toast_err"])

    def on_dict_keep(*_):
        w = dict_word_entry.get_text().strip()
        if w:
            upsert_dict_entry(w, "")
            dict_word_entry.set_text("")
            dict_repl_entry.set_text("")

    def on_dict_save(*_):
        w = dict_word_entry.get_text().strip()
        r = dict_repl_entry.get_text().strip()
        if w:
            upsert_dict_entry(w, r)
            dict_word_entry.set_text("")
            dict_repl_entry.set_text("")

    dict_keep_btn.connect("clicked", on_dict_keep)
    dict_save_btn.connect("clicked", on_dict_save)
    dict_repl_entry.connect("activate", on_dict_save)

    def open_edit_dict_dialog(orig_key, orig_repl):
        dlg = Adw.AlertDialog(heading=tr["dict_edit_heading"])
        dlg.add_response("cancel", tr["cancel"])
        dlg.add_response("save", tr["dict_edit_save"])
        dlg.set_response_appearance("save", Adw.ResponseAppearance.SUGGESTED)
        dlg.set_default_response("save")
        dlg.set_close_response("cancel")

        form = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        e_word = Gtk.Entry(text=orig_key, placeholder_text=tr["dict_word_ph"])
        e_repl = Gtk.Entry(text=orig_repl, placeholder_text=tr["dict_repl_ph"])
        form.append(e_word)
        form.append(e_repl)
        dlg.set_extra_child(form)

        def on_resp(_d, response):
            if response != "save":
                return
            new_key = e_word.get_text().strip().lower()
            new_repl = e_repl.get_text().strip()
            if not new_key or any(c.isspace() for c in new_key):
                return
            try:
                entries = load_user_dict()
                if new_key != orig_key:
                    entries.pop(orig_key, None)
                entries[new_key] = "" if (not new_repl or new_repl.lower() == new_key) else new_repl
                save_user_dict(entries)
                if values["ai_learning"]:
                    if entries[new_key]:
                        teach_ai(2, new_key, entries[new_key], values["primary"], values["secondary"])
                    else:
                        teach_ai(0, new_key, new_key, values["primary"], values["secondary"])
                show_toast(tr["dict_toast_saved"].format(word=new_key))
                render_dictionary()
            except OSError:
                show_toast(tr["dict_toast_err"])

        dlg.connect("response", on_resp)
        dlg.present(win)

    def render_dictionary(*_):
        while child := dict_listbox.get_first_child():
            dict_listbox.remove(child)
        entries = load_user_dict()
        dict_count_lbl.set_text(tr["dict_count"].format(n=len(entries)))
        term = dict_search.get_text().strip().lower()
        filtered = [
            (k, v)
            for k, v in sorted(entries.items())
            if not term or term in k or term in v.lower()
        ]
        if not filtered:
            empty_row = Adw.ActionRow(title=tr["dict_empty_t"], subtitle=tr["dict_empty_s"])
            dict_listbox.append(empty_row)
            return

        for word, repl in filtered:
            if repl:
                row = Adw.ActionRow(
                    title=f"{word}  →  {repl}",
                    subtitle=tr["dict_rule_repl"],
                    activatable=True,
                )
            else:
                row = Adw.ActionRow(
                    title=word,
                    subtitle=tr["dict_rule_keep"],
                    activatable=True,
                )
            row.connect("activated", lambda _r, w=word, r=repl: open_edit_dict_dialog(w, r))

            del_btn = Gtk.Button(
                icon_name="user-trash-symbolic",
                css_classes=["flat"],
                valign=Gtk.Align.CENTER,
            )

            def on_delete(_b, w=word):
                try:
                    cur = load_user_dict()
                    cur.pop(w, None)
                    save_user_dict(cur)
                    show_toast(tr["dict_toast_deleted"].format(word=w))
                    render_dictionary()
                except OSError:
                    show_toast(tr["dict_toast_err"])

            del_btn.connect("clicked", on_delete)
            row.add_suffix(del_btn)
            dict_listbox.append(row)

    dict_search.connect("search-changed", render_dictionary)
    render_dictionary()
    stack.add_named(dict_scroll, "dictionary")

    # ═══════════════════════════════════════════════════════════════════════
    # PAGE 5: LEARNING
    # ═══════════════════════════════════════════════════════════════════════
    learning_page = Adw.PreferencesPage()

    adapt_group = Adw.PreferencesGroup(title=tr["sec_adapt"], description=tr["adapt_desc"])
    bind_switch(adapt_group, "ai", tr["opt_ai_t"], tr["opt_ai_s"])
    bind_switch(adapt_group, "ai_learning", tr["opt_ai_learn_t"], tr["opt_ai_learn_s"])
    learning_page.add(adapt_group)

    stats_group = Adw.PreferencesGroup(title=tr["sec_stats"])
    steps_row = Adw.ActionRow(title=tr["stat_steps"])
    steps_val = Gtk.Label(label="0", css_classes=["apple-stat-val"], valign=Gtk.Align.CENTER)
    steps_row.add_suffix(steps_val)

    acc_row = Adw.ActionRow(title=tr["stat_accuracy"])
    acc_val = Gtk.Label(label="—", css_classes=["apple-stat-val"], valign=Gtk.Align.CENTER)
    acc_row.add_suffix(acc_val)

    exc_learn_row = Adw.ActionRow(title=tr["stat_exceptions"])
    exc_learn_val = Gtk.Label(label="0", css_classes=["apple-stat-val"], valign=Gtk.Align.CENTER)
    exc_learn_row.add_suffix(exc_learn_val)

    stats_group.add(steps_row)
    stats_group.add(acc_row)
    stats_group.add(exc_learn_row)
    learning_page.add(stats_group)

    reset_group = Adw.PreferencesGroup()
    reset_row = Adw.ActionRow()
    reset_btn = Gtk.Button(
        label=tr["reset_btn"],
        css_classes=["apple-destructive-link"],
        halign=Gtk.Align.CENTER,
        valign=Gtk.Align.CENTER,
    )
    reset_row.set_child(reset_btn)
    reset_group.add(reset_row)
    learning_page.add(reset_group)

    def refresh_learned():
        perm, pend = learned_stats()
        st = ai_stats()
        updates = st.get("updates", 0) if st else 0
        decided = (st.get("accepted", 0) + st.get("undone", 0)) if st else 0
        steps_val.set_text(str(updates))
        acc_val.set_text(f"{int(round(st.get('accuracy', 100.0)))}%" if decided > 0 else "—")
        exc_learn_val.set_text(str(perm))
        exc_learn_row.set_subtitle(tr["stat_watching"].format(n=pend) if pend > 0 else "")
        reset_btn.set_sensitive(perm > 0 or pend > 0 or updates > 0)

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

    reset_btn.connect("clicked", on_reset_learned)
    refresh_learned()
    stack.add_named(learning_page, "learning")

    # ═══════════════════════════════════════════════════════════════════════
    # PAGE 6: APPLICATIONS (EXCLUSIONS)
    # ═══════════════════════════════════════════════════════════════════════
    apps_scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER)
    apps_clamp = Adw.Clamp(
        maximum_size=560,
        margin_top=18,
        margin_bottom=24,
        margin_start=18,
        margin_end=18,
    )
    apps_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
    apps_clamp.set_child(apps_box)
    apps_scroll.set_child(apps_clamp)

    search_bar = Gtk.Box(spacing=10)
    search_entry = Gtk.SearchEntry(
        placeholder_text=tr["search_ph"],
        hexpand=True,
        css_classes=["apple-search"],
    )
    exc_count_lbl = Gtk.Label(
        label=tr["exc_count"].format(n=0),
        css_classes=["apple-muted-meta"],
        valign=Gtk.Align.CENTER,
    )
    search_bar.append(search_entry)
    search_bar.append(exc_count_lbl)
    apps_box.append(search_bar)

    apps_box.append(
        Gtk.Label(
            label=tr["exc_hint"],
            xalign=0,
            wrap=True,
            css_classes=["apple-muted-meta"],
        )
    )

    apps_listbox = Gtk.ListBox(
        selection_mode=Gtk.SelectionMode.NONE,
        css_classes=["boxed-list"],
    )
    apps_box.append(apps_listbox)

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
        exc_count_lbl.set_text(tr["exc_count"].format(n=len(enabled_set)))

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
            add_row.add_prefix(Gtk.Image(icon_name="list-add-symbolic", pixel_size=20))
            add_btn = Gtk.Button(label=tr["add"], css_classes=["flat"], valign=Gtk.Align.CENTER)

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
                img.set_pixel_size(24)
            else:
                img = Gtk.Image(
                    icon_name="security-high-symbolic" if locked else "application-x-executable-symbolic",
                    pixel_size=22,
                )
            row.add_prefix(img)

            if key in running_classes:
                dot = Gtk.Box(css_classes=["running-dot"], valign=Gtk.Align.CENTER)
                dot.set_tooltip_text(tr["running_tip"])
                row.add_suffix(dot)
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
                    exc_count_lbl.set_text(tr["exc_count"].format(n=len(saved)))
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
    stack.add_named(apps_scroll, "apps")

    # Sidebar selection wiring
    def on_nav_selected(_box, row):
        if row is None:
            return
        pid = row.page_id
        stack.set_visible_child_name(pid)
        content_title.set_text(nav_titles[pid])
        content_page.set_title(nav_titles[pid])
        if pid == "apps":
            populate_catalog()
            render_exceptions()
        elif pid == "learning":
            refresh_learned()
        elif pid == "dictionary":
            render_dictionary()

    nav_list.connect("row-selected", on_nav_selected)
    nav_list.select_row(nav_rows["general"])

    # ═══════════════════════════════════════════════════════════════════════
    # LIVE STATUS REFRESH (NON-BLOCKING ASYNC SUBPROCESS)
    # ═══════════════════════════════════════════════════════════════════════
    status_in_flight = [False]
    window_closed = [False]

    def apply_status(running):
        if window_closed[0]:
            return
        paused = running and is_paused()
        pair_label = format_pair(values["primary"], values["secondary"])

        syncing_state[0] = True
        enabled_row.set_active(running)
        pause_row.set_active(paused)
        pause_row.set_sensitive(running)
        syncing_state[0] = False

        for cls in ("state-on", "state-paused", "state-off"):
            status_dot.remove_css_class(cls)

        if not running:
            status_dot.add_css_class("state-off")
            status_text.set_text(tr["status_off"])
            enabled_row.set_subtitle(tr["opt_enabled_off"])
        elif paused:
            status_dot.add_css_class("state-paused")
            status_text.set_text(tr["status_paused"])
            enabled_row.set_subtitle(tr["opt_enabled_paused"].format(pair=pair_label))
        else:
            status_dot.add_css_class("state-on")
            status_text.set_text(tr["status_on"])
            enabled_row.set_subtitle(tr["opt_enabled_on"].format(pair=pair_label))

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
        if inspect_timer[0]:
            GLib.source_remove(inspect_timer[0])
            inspect_timer[0] = 0
        return False

    win.connect("close-request", on_close)
    win.present()


def main():
    app = Adw.Application(application_id="org.cajlatland.Switcher")
    app.connect("activate", build_window)
    app.run([])


if __name__ == "__main__":
    main()
