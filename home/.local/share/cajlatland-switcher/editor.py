"""Controls for the Cajlatland Wayland input method."""
import configparser
import json
import os
import subprocess
import tempfile
import tomllib
from pathlib import Path

import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gtk, GLib, Gdk, Gio

import excluded

unit = "cajlatland-switcher.service"
path = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "cajlatland-switcher" / "switcher.ini"
DICT_FILE = path.parent / "dictionary.txt"
SNIPPETS_FILE = path.parent / "snippets.json"
LATIN_LAYOUTS = [("us", "US · QWERTY"), ("fr", "FR · AZERTY"), ("de", "DE · QWERTZ"), ("es", "ES · QWERTY")]
SHELL_STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "quickshell"
SETTINGS_JSON = SHELL_STATE_DIR / "settings.json"
STATE_JSON = SHELL_STATE_DIR / "state.json"
DYNAMIC_COLORS_JSON = SHELL_STATE_DIR / "dynamic-colors.json"

REPO = "https://github.com/cajlat1kkk/cajlatland-switcher"
CAJLATLAND_REPO = "https://github.com/cajlat1kkk/cajlatland"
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

PALETTES = {
    "catppuccin_mocha": {"bg": "#1e1e2e", "card": "#181825", "border": "#45475a", "text": "#cdd6f4", "muted": "#a6adc8", "accent": "#89b4fa", "accent_text": "#11111b", "red": "#f38ba8", "green": "#a6e3a1", "yellow": "#f9e2af"},
    "catppuccin_latte": {"bg": "#eff1f5", "card": "#ffffff", "border": "#ccd0da", "text": "#4c4f69", "muted": "#6c6f85", "accent": "#1e66f5", "accent_text": "#eff1f5", "red": "#d20f39", "green": "#40a02b", "yellow": "#df8e1d"},
    "tokyo_night": {"bg": "#1a1b26", "card": "#16161e", "border": "#292e42", "text": "#c0caf5", "muted": "#7982a9", "accent": "#7aa2f7", "accent_text": "#15161e", "red": "#f7768e", "green": "#9ece6a", "yellow": "#e0af68"},
    "gruvbox_dark": {"bg": "#282828", "card": "#1d2021", "border": "#504945", "text": "#ebdbb2", "muted": "#a89984", "accent": "#d79921", "accent_text": "#282828", "red": "#fb4934", "green": "#b8bb26", "yellow": "#fabd2f"},
    "nord": {"bg": "#2e3440", "card": "#242933", "border": "#434c5e", "text": "#eceff4", "muted": "#d8dee9", "accent": "#88c0d0", "accent_text": "#2e3440", "red": "#bf616a", "green": "#a3be8c", "yellow": "#ebcb8b"},
    "rose_pine": {"bg": "#191724", "card": "#1f1d2e", "border": "#403d52", "text": "#e0def4", "muted": "#908caa", "accent": "#ebbcba", "accent_text": "#191724", "red": "#eb6f92", "green": "#31748f", "yellow": "#f6c177"},
    "cyberpunk": {"bg": "#0d0f18", "card": "#141726", "border": "#2d3250", "text": "#e0f7fa", "muted": "#7fd8e8", "accent": "#ff007f", "accent_text": "#ffffff", "red": "#ff1744", "green": "#00e676", "yellow": "#ffea00"},
    "bauhaus": {"bg": "#1a1a1a", "card": "#242424", "border": "#444444", "text": "#f5f5f5", "muted": "#a0a0a0", "accent": "#e52521", "accent_text": "#ffffff", "red": "#e52521", "green": "#2b82d9", "yellow": "#f5a623"},
    "crimson": {"bg": "#120a0d", "card": "#1c1015", "border": "#4a2133", "text": "#f7e1ea", "muted": "#ad8394", "accent": "#e63946", "accent_text": "#ffffff", "red": "#e63946", "green": "#52b788", "yellow": "#ee9b00"},
}

STRINGS = {
    "en": {
        "title": "Cajlatland Switcher",
        "subtitle": "Automatic layout & typo correction",
        "back_tip": "Back",
        "about_tip": "About",
        "status_on": "Active",
        "status_paused": "Paused",
        "status_off": "Disabled",
        "master_title": "Automatic correction",
        "master_sub": "Runs locally in the background for Wayland and IBus text fields",
        "tile_test": "Test input",
        "tile_test_sub": "Try layout conversion and local typo correction",
        "tile_settings": "Preferences",
        "tile_settings_sub": "Correction rules, Shift gestures and app exclusions",
        "gestures_title": "Shift gestures",
        "g_single_key": "Shift",
        "g_single_desc": "Switch the active keyboard layout",
        "g_double_key": "Shift × 2",
        "g_double_desc": "Convert the selected text or last typed word",
        "g_chord_key": "LShift + RShift",
        "g_chord_desc": "Pause or resume automatic correction",
        "g_hold_key": "Hold Shift",
        "g_hold_desc": "Capitalization and shortcuts work as usual",
        "test_title": "Test input",
        "test_hint": "Type «ghbdtn» in English layout and press Space — Switcher turns it into «привет». Typos like «teh» also fix to «the».",
        "clear": "Clear",
        "settings_title": "Preferences",
        "opt_layout": "Fix keyboard layout",
        "opt_layout_sub": "Convert words typed in the wrong RU/EN layout",
        "opt_typos": "Fix typos using local model",
        "opt_typos_sub": "Correct common misspellings and transposed letters offline",
        "opt_single": "Single Shift — switch layout",
        "opt_single_sub": "Tap Left or Right Shift alone to toggle RU/EN",
        "opt_double": "Double Shift — convert text",
        "opt_double_sub": "Tap Shift twice to convert the selection or previous word",
        "opt_chord": "Both Shift keys — pause auto-switching",
        "opt_chord_sub": "Temporarily suspend automatic replacement",
        "exceptions_btn": "Excluded applications",
        "exceptions_sub": "Manage apps where automatic correction is disabled",
        "exceptions_title": "Excluded applications",
        "exceptions_hint": "Search by app name or type a Hyprland window class to add a rule.",
        "exceptions_search": "Search applications or window class",
        "exceptions_note": "Enabled switches exclude the application from automatic correction.",
        "exceptions_read_err": "Could not load the exclusion list.",
        "exceptions_save_err": "Could not save the exclusion.",
        "protected_tip": "Protected by built-in rule",
        "exclude_tip": "Exclude {name}",
        "about_title": "About",
        "about_body_1": "Created by cajlat1kk as part of Cajlatland — a customizable Hyprland desktop for Arch Linux. Switcher runs entirely offline to fix keyboard layout mistakes and typos.",
        "about_body_2": "Desktop configuration, installer scripts and build instructions are published in the Cajlatland repository.",
        "link_switcher": "Switcher Repository",
        "link_cajlatland": "Cajlatland Repository",
        "link_github": "GitHub · @cajlat1kkk",
        "link_vk": "VK · ilyshalaev",
        "link_telegram": "Telegram · @IlyShalaev",
        "latin_title": "Primary Latin layout",
        "latin_sub": "Keyboard geometry mapped against Russian ЙЦУКЕН",
        "dict_btn": "Personal dictionary & snippets",
        "dict_sub": "Words never converted and custom text expansions",
        "dict_title": "Dictionary & Snippets",
        "dict_words_title": "Protected words",
        "dict_word_ph": "Add a word to never convert",
        "dict_snip_title": "Text snippets",
        "dict_snip_trig_ph": "Trigger (e.g. :mail)",
        "dict_snip_exp_ph": "Replacement text",
        "add": "Add",
        "empty_dict": "No custom words yet.",
        "empty_snip": "No snippets yet.",
    },
    "ru": {
        "title": "Cajlatland Switcher",
        "subtitle": "Автоисправление раскладки и опечаток",
        "back_tip": "Назад",
        "about_tip": "О программе",
        "status_on": "Включено",
        "status_paused": "На паузе",
        "status_off": "Выключено",
        "master_title": "Автокоррекция",
        "master_sub": "Локально исправляет текст в фоне в полях Wayland и IBus",
        "tile_test": "Проверить ввод",
        "tile_test_sub": "Протестировать смену раскладки и модель опечаток",
        "tile_settings": "Настройки",
        "tile_settings_sub": "Правила коррекции, жесты Shift и исключения",
        "gestures_title": "Жесты клавишей Shift",
        "g_single_key": "Shift",
        "g_single_desc": "Переключить активную раскладку клавиатуры",
        "g_double_key": "Shift × 2",
        "g_double_desc": "Преобразовать выделенный текст или последнее слово",
        "g_chord_key": "LShift + RShift",
        "g_chord_desc": "Поставить автокоррекцию на паузу или возобновить",
        "g_hold_key": "Удержать Shift",
        "g_hold_desc": "Ввод заглавных букв и сочетаний как обычно",
        "test_title": "Проверить ввод",
        "test_hint": "В английской раскладке наберите «ghbdtn» и нажмите пробел — получится «привет». Опечатки вроде «teh» также исправляются на «the».",
        "clear": "Очистить",
        "settings_title": "Настройки",
        "opt_layout": "Исправлять раскладку",
        "opt_layout_sub": "Переводить слова, набранные в неверной раскладке RU/EN",
        "opt_typos": "Исправлять опечатки по локальной модели",
        "opt_typos_sub": "Исправление частых опечаток и перестановок букв офлайн",
        "opt_single": "Один Shift — смена раскладки",
        "opt_single_sub": "Короткое нажатие левого или правого Shift меняет раскладку",
        "opt_double": "Двойной Shift — преобразование текста",
        "opt_double_sub": "Два нажатия Shift конвертируют выделение или последнее слово",
        "opt_chord": "Оба Shift — пауза автопереключения",
        "opt_chord_sub": "Временно приостановить автоматическую замену",
        "exceptions_btn": "Приложения-исключения",
        "exceptions_sub": "Программы, в которых автокоррекция отключена",
        "exceptions_title": "Приложения-исключения",
        "exceptions_hint": "Найдите приложение по названию или введите класс окна Hyprland.",
        "exceptions_search": "Поиск приложений или класса окна",
        "exceptions_note": "Включённый переключатель исключает приложение из коррекции.",
        "exceptions_read_err": "Не удалось прочитать список исключений.",
        "exceptions_save_err": "Не удалось сохранить исключение.",
        "protected_tip": "Защищено встроенным правилом",
        "exclude_tip": "Исключить {name}",
        "about_title": "О программе",
        "about_body_1": "Автор — cajlat1kk. Switcher входит в состав Cajlatland — настраиваемого окружения Hyprland для Arch Linux, и полностью локально исправляет раскладку и опечатки.",
        "about_body_2": "Конфигурация рабочего стола, скрипты установки и инструкции по сборке опубликованы в репозитории Cajlatland.",
        "link_switcher": "Репозиторий Switcher",
        "link_cajlatland": "Репозиторий Cajlatland",
        "link_github": "GitHub · @cajlat1kkk",
        "link_vk": "VK · ilyshalaev",
        "link_telegram": "Telegram · @IlyShalaev",
        "latin_title": "Основная латинская раскладка",
        "latin_sub": "Физическая раскладка, сопоставляемая с русской ЙЦУКЕН",
        "dict_btn": "Личный словарь и сниппеты",
        "dict_sub": "Слова-исключения и быстрые текстовые автозамены",
        "dict_title": "Словарь и сниппеты",
        "dict_words_title": "Защищённые слова",
        "dict_word_ph": "Добавить слово, которое не нужно исправлять",
        "dict_snip_title": "Текстовые сниппеты",
        "dict_snip_trig_ph": "Триггер (напр. :mail)",
        "dict_snip_exp_ph": "Текст замены",
        "add": "Добавить",
        "empty_dict": "Своих слов пока нет.",
        "empty_snip": "Сниппетов пока нет.",
    },
    "fr": {
        "title": "Cajlatland Switcher",
        "subtitle": "Correction automatique de disposition et de fautes de frappe",
        "back_tip": "Retour",
        "about_tip": "À propos",
        "status_on": "Activé",
        "status_paused": "En pause",
        "status_off": "Désactivé",
        "master_title": "Correction automatique",
        "master_sub": "Fonctionne localement en arrière-plan pour Wayland et IBus",
        "tile_test": "Tester la saisie",
        "tile_test_sub": "Essayer la conversion de disposition et le modèle local",
        "tile_settings": "Préférences",
        "tile_settings_sub": "Règles de correction, gestes Maj et exceptions",
        "gestures_title": "Gestes avec Maj",
        "g_single_key": "Shift",
        "g_single_desc": "Changer la disposition active du clavier",
        "g_double_key": "Shift × 2",
        "g_double_desc": "Convertir la sélection ou le dernier mot saisi",
        "g_chord_key": "LShift + RShift",
        "g_chord_desc": "Mettre en pause ou reprendre la correction automatique",
        "g_hold_key": "Maintenir Shift",
        "g_hold_desc": "Majuscules et raccourcis fonctionnent normalement",
        "test_title": "Tester la saisie",
        "test_hint": "Tapez « ghbdtn » en disposition anglaise puis Espace — il devient « привет ». Les fautes comme « teh » deviennent « the ».",
        "clear": "Effacer",
        "settings_title": "Préférences",
        "opt_layout": "Corriger la disposition",
        "opt_layout_sub": "Convertir les mots saisis dans la mauvaise disposition RU/EN",
        "opt_typos": "Corriger les fautes via le modèle local",
        "opt_typos_sub": "Corriger hors ligne les fautes courantes et inversions de lettres",
        "opt_single": "Maj simple — changer de disposition",
        "opt_single_sub": "Un appui court sur Maj gauche ou droite bascule la disposition",
        "opt_double": "Double Maj — convertir le texte",
        "opt_double_sub": "Deux appuis sur Maj convertissent la sélection ou le dernier mot",
        "opt_chord": "Les deux Maj — suspendre l'auto-bascule",
        "opt_chord_sub": "Mettre temporairement en pause le remplacement automatique",
        "exceptions_btn": "Applications exclues",
        "exceptions_sub": "Gérer les applications ignorées par la correction",
        "exceptions_title": "Applications exclues",
        "exceptions_hint": "Recherchez une application ou saisissez une classe de fenêtre Hyprland.",
        "exceptions_search": "Rechercher une application ou classe",
        "exceptions_note": "Un interrupteur activé exclut l'application de la correction.",
        "exceptions_read_err": "Impossible de lire la liste des exclusions.",
        "exceptions_save_err": "Impossible d'enregistrer l'exclusion.",
        "protected_tip": "Protégé par une règle intégrée",
        "exclude_tip": "Exclure {name}",
        "about_title": "À propos",
        "about_body_1": "Créé par cajlat1kk dans le cadre de Cajlatland — un bureau Hyprland personnalisable pour Arch Linux. Switcher fonctionne entièrement hors ligne pour corriger disposition et fautes de frappe.",
        "about_body_2": "La configuration du bureau, les scripts d'installation et la documentation sont disponibles sur le dépôt Cajlatland.",
        "link_switcher": "Dépôt Switcher",
        "link_cajlatland": "Dépôt Cajlatland",
        "link_github": "GitHub · @cajlat1kkk",
        "link_vk": "VK · ilyshalaev",
        "link_telegram": "Telegram · @IlyShalaev",
        "latin_title": "Disposition latine principale",
        "latin_sub": "Géométrie de clavier associée au russe ЙЦУКЕН",
        "dict_btn": "Dictionnaire personnel et raccourcis",
        "dict_sub": "Mots protégés et expansions de texte personnalisées",
        "dict_title": "Dictionnaire et raccourcis",
        "dict_words_title": "Mots protégés",
        "dict_word_ph": "Ajouter un mot à ne jamais convertir",
        "dict_snip_title": "Raccourcis de texte",
        "dict_snip_trig_ph": "Déclencheur (ex. :mail)",
        "dict_snip_exp_ph": "Texte de remplacement",
        "add": "Ajouter",
        "empty_dict": "Aucun mot personnalisé.",
        "empty_snip": "Aucun raccourci.",
    },
    "de": {
        "title": "Cajlatland Switcher",
        "subtitle": "Automatische Layout- und Tippfehlerkorrektur",
        "back_tip": "Zurück",
        "about_tip": "Über",
        "status_on": "Aktiv",
        "status_paused": "Pausiert",
        "status_off": "Deaktiviert",
        "master_title": "Autokorrektur",
        "master_sub": "Läuft lokal im Hintergrund für Wayland- und IBus-Textfelder",
        "tile_test": "Eingabe testen",
        "tile_test_sub": "Layout-Umwandlung und lokales Tippfehlermodell testen",
        "tile_settings": "Einstellungen",
        "tile_settings_sub": "Korrekturregeln, Umschalttasten-Gesten und Ausnahmen",
        "gestures_title": "Umschalttasten-Gesten",
        "g_single_key": "Shift",
        "g_single_desc": "Aktives Tastaturlayout wechseln",
        "g_double_key": "Shift × 2",
        "g_double_desc": "Markierten Text oder letztes Wort umwandeln",
        "g_chord_key": "LShift + RShift",
        "g_chord_desc": "Automatische Korrektur pausieren oder fortsetzen",
        "g_hold_key": "Shift halten",
        "g_hold_desc": "Großschreibung und Tastenkürzel wie gewohnt nutzen",
        "test_title": "Eingabe testen",
        "test_hint": "Tippen Sie «ghbdtn» im englischen Layout und drücken Sie die Leertaste — daraus wird «привет». Tippfehler wie «teh» werden zu «the».",
        "clear": "Leeren",
        "settings_title": "Einstellungen",
        "opt_layout": "Tastaturlayout korrigieren",
        "opt_layout_sub": "Wörter im falschen RU/EN-Layout automatisch umwandeln",
        "opt_typos": "Tippfehler mit lokalem Modell korrigieren",
        "opt_typos_sub": "Häufige Tippfehler und Buchstabendreher offline beheben",
        "opt_single": "Einfaches Shift — Layout wechseln",
        "opt_single_sub": "Kurzes Tippen auf linkes oder rechtes Shift wechselt das Layout",
        "opt_double": "Doppeltes Shift — Text umwandeln",
        "opt_double_sub": "Zweimal Shift wandelt die Auswahl oder das letzte Wort um",
        "opt_chord": "Beide Shift-Tasten — Autokorrektur pausieren",
        "opt_chord_sub": "Automatische Ersetzung vorübergehend aussetzen",
        "exceptions_btn": "Ausgeschlossene Apps",
        "exceptions_sub": "Programme verwalten, in denen die Korrektur deaktiviert ist",
        "exceptions_title": "Ausgeschlossene Apps",
        "exceptions_hint": "Nach App-Namen suchen oder eine Hyprland-Fensterklasse eingeben.",
        "exceptions_search": "Apps oder Fensterklasse suchen",
        "exceptions_note": "Ein aktivierter Schalter schließt die App von der Korrektur aus.",
        "exceptions_read_err": "Ausnahmeliste konnte nicht gelesen werden.",
        "exceptions_save_err": "Ausnahme konnte nicht gespeichert werden.",
        "protected_tip": "Durch integrierte Regel geschützt",
        "exclude_tip": "{name} ausschließen",
        "about_title": "Über",
        "about_body_1": "Entwickelt von cajlat1kk als Teil von Cajlatland — einer anpassbaren Hyprland-Umgebung für Arch Linux. Switcher arbeitet vollständig lokal zur Korrektur von Layout und Tippfehlern.",
        "about_body_2": "Desktop-Konfiguration, Installationsskripte und Bauanleitungen sind im Cajlatland-Repository veröffentlicht.",
        "link_switcher": "Switcher-Repository",
        "link_cajlatland": "Cajlatland-Repository",
        "link_github": "GitHub · @cajlat1kkk",
        "link_vk": "VK · ilyshalaev",
        "link_telegram": "Telegram · @IlyShalaev",
        "latin_title": "Primäres lateinisches Layout",
        "latin_sub": "Tastaturgeometrie passend zu Russisch ЙЦУКЕН",
        "dict_btn": "Persönliches Wörterbuch & Snippets",
        "dict_sub": "Geschützte Wörter und eigene Textersetzungen",
        "dict_title": "Wörterbuch & Snippets",
        "dict_words_title": "Geschützte Wörter",
        "dict_word_ph": "Wort hinzufügen, das nie umgewandelt wird",
        "dict_snip_title": "Text-Snippets",
        "dict_snip_trig_ph": "Auslöser (z. B. :mail)",
        "dict_snip_exp_ph": "Ersetzungstext",
        "add": "Hinzufügen",
        "empty_dict": "Noch keine eigenen Wörter.",
        "empty_snip": "Noch keine Snippets.",
    },
    "es": {
        "title": "Cajlatland Switcher",
        "subtitle": "Corrección automática de distribución y erratas",
        "back_tip": "Atrás",
        "about_tip": "Acerca de",
        "status_on": "Activado",
        "status_paused": "En pausa",
        "status_off": "Desactivado",
        "master_title": "Corrección automática",
        "master_sub": "Se ejecuta localmente en segundo plano para Wayland e IBus",
        "tile_test": "Probar entrada",
        "tile_test_sub": "Probar el cambio de distribución y el modelo local",
        "tile_settings": "Preferencias",
        "tile_settings_sub": "Reglas de corrección, gestos con Shift y excepciones",
        "gestures_title": "Gestos con Shift",
        "g_single_key": "Shift",
        "g_single_desc": "Cambiar la distribución activa del teclado",
        "g_double_key": "Shift × 2",
        "g_double_desc": "Convertir el texto seleccionado o la última palabra",
        "g_chord_key": "LShift + RShift",
        "g_chord_desc": "Pausar o reanudar la corrección automática",
        "g_hold_key": "Mantener Shift",
        "g_hold_desc": "Las mayúsculas y los atajos funcionan como siempre",
        "test_title": "Probar entrada",
        "test_hint": "Escribe «ghbdtn» en distribución inglesa y pulsa Espacio — se convertirá en «привет». Erratas como «teh» se corrigen a «the».",
        "clear": "Limpiar",
        "settings_title": "Preferencias",
        "opt_layout": "Corregir distribución",
        "opt_layout_sub": "Convertir palabras escritas en la distribución RU/EN incorrecta",
        "opt_typos": "Corregir erratas con el modelo local",
        "opt_typos_sub": "Corregir sin conexión errores frecuentes e inversiones de letras",
        "opt_single": "Un Shift — cambiar distribución",
        "opt_single_sub": "Un toque en Shift izquierdo o derecho cambia la distribución",
        "opt_double": "Doble Shift — convertir texto",
        "opt_double_sub": "Pulsa Shift dos veces para convertir la selección o última palabra",
        "opt_chord": "Ambos Shift — pausar autocorrección",
        "opt_chord_sub": "Suspender temporalmente el reemplazo automático",
        "exceptions_btn": "Aplicaciones excluidas",
        "exceptions_sub": "Gestionar aplicaciones donde la corrección está desactivada",
        "exceptions_title": "Aplicaciones excluidas",
        "exceptions_hint": "Busca una aplicación por nombre o escribe una clase de ventana de Hyprland.",
        "exceptions_search": "Buscar aplicaciones o clase de ventana",
        "exceptions_note": "Un interruptor activado excluye la aplicación de la corrección.",
        "exceptions_read_err": "No se pudo leer la lista de excepciones.",
        "exceptions_save_err": "No se pudo guardar la excepción.",
        "protected_tip": "Protegida por una regla integrada",
        "exclude_tip": "Excluir {name}",
        "about_title": "Acerca de",
        "about_body_1": "Creado por cajlat1kk como parte de Cajlatland — un escritorio Hyprland personalizable para Arch Linux. Switcher funciona sin conexión para corregir distribución y erratas.",
        "about_body_2": "La configuración del escritorio, los scripts de instalación y las instrucciones de compilación están publicados en el repositorio de Cajlatland.",
        "link_switcher": "Repositorio de Switcher",
        "link_cajlatland": "Repositorio de Cajlatland",
        "link_github": "GitHub · @cajlat1kkk",
        "link_vk": "VK · ilyshalaev",
        "link_telegram": "Telegram · @IlyShalaev",
        "latin_title": "Distribución latina principal",
        "latin_sub": "Geometría de teclado asociada al ruso ЙЦУКЕН",
        "dict_btn": "Diccionario personal y fragmentos",
        "dict_sub": "Palabras protegidas y expansiones de texto",
        "dict_title": "Diccionario y fragmentos",
        "dict_words_title": "Palabras protegidas",
        "dict_word_ph": "Añadir una palabra que no se debe convertir",
        "dict_snip_title": "Fragmentos de texto",
        "dict_snip_trig_ph": "Atajo (p. ej. :mail)",
        "dict_snip_exp_ph": "Texto de reemplazo",
        "add": "Añadir",
        "empty_dict": "Aún no hay palabras propias.",
        "empty_snip": "Aún no hay fragmentos.",
    },
}


def preferences():
    cfg = configparser.ConfigParser()
    try:
        cfg.read(path)
        vals = {k: cfg.getboolean("Switcher", k, fallback=True) for k in ("enabled", "layout", "typos", "single", "double", "chord")}
        latin = cfg.get("Switcher", "latin", fallback="us").strip().lower()
        vals["latin"] = latin if latin in ("us", "fr", "de", "es") else "us"
        return vals
    except (ValueError, configparser.Error):
        return dict(enabled=False, layout=True, typos=True, single=True, double=True, chord=True, latin="us")


def save(values):
    cfg = configparser.ConfigParser()
    sec = {key: str(bool(value)).lower() for key, value in values.items() if key in ("enabled", "layout", "typos", "single", "double", "chord")}
    if values.get("latin") in ("us", "fr", "de", "es"):
        sec["latin"] = values["latin"]
    cfg["Switcher"] = sec
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False, encoding="utf-8") as f:
        cfg.write(f, space_around_delimiters=False)
    os.replace(f.name, path)


def load_dictionary():
    try:
        return [w.strip() for w in DICT_FILE.read_text(encoding="utf-8").splitlines() if w.strip()]
    except OSError:
        return []


def save_dictionary(words):
    DICT_FILE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    clean = sorted({w.strip() for w in words if w.strip()}, key=str.casefold)
    DICT_FILE.write_text("\n".join(clean) + ("\n" if clean else ""), encoding="utf-8")


def load_snippets():
    try:
        data = json.loads(SNIPPETS_FILE.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            return {str(k): str(v) for k, v in data.items() if str(k).strip() and str(v)}
    except (OSError, ValueError):
        pass
    return {}


def save_snippets(snippets):
    SNIPPETS_FILE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    SNIPPETS_FILE.write_text(json.dumps(snippets, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def restart_if_active():
    if active():
        subprocess.Popen(["systemctl", "--user", "restart", unit])


def active():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", unit]).returncode == 0


def detect_language():
    try:
        data = json.loads(SETTINGS_JSON.read_text(encoding="utf-8"))
        lang = str(data.get("language", "")).strip().lower()
        if lang in SUPPORTED_LANGS:
            return lang
    except (OSError, ValueError):
        pass
    for var in ("LC_ALL", "LC_MESSAGES", "LANG"):
        val = os.environ.get(var, "")
        code = val.split(".")[0].split("_")[0].split("-")[0].lower()
        if code in SUPPORTED_LANGS:
            return code
    return "en"


def _hex_to_rgb(hx):
    hx = hx.lstrip("#")
    return tuple(int(hx[i:i + 2], 16) for i in (0, 2, 4)) if len(hx) >= 6 else (18, 20, 26)


def _tint(base_hex, accent_hex, alpha):
    br, bg, bb = _hex_to_rgb(base_hex)
    ar, ag, ab = _hex_to_rgb(accent_hex)
    r = round(br * (1 - alpha) + ar * alpha)
    g = round(bg * (1 - alpha) + ag * alpha)
    b = round(bb * (1 - alpha) + ab * alpha)
    return f"#{r:02x}{g:02x}{b:02x}"


def _luminance(hx):
    r, g, b = [c / 255.0 for c in _hex_to_rgb(hx)]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def detect_theme():
    active_id = "adaptive"
    try:
        state = json.loads(STATE_JSON.read_text(encoding="utf-8"))
        if isinstance(state, dict) and isinstance(state.get("activeTheme"), str):
            active_id = state["activeTheme"]
    except (OSError, ValueError):
        pass

    pal = None
    if active_id in PALETTES:
        pal = dict(PALETTES[active_id])
    elif active_id == "adaptive":
        try:
            dyn = json.loads(DYNAMIC_COLORS_JSON.read_text(encoding="utf-8"))
            if isinstance(dyn, dict) and dyn.get("accent"):
                accent = dyn["accent"]
                pal = {
                    "bg": _tint("#12141a", accent, 0.04),
                    "card": _tint("#1a1d24", accent, 0.055),
                    "border": _tint("#2a2f3a", accent, 0.12),
                    "text": "#eef2f7",
                    "muted": "#9aa3b2",
                    "accent": accent,
                    "accent_text": "#111318" if _luminance(accent) > 0.55 else "#ffffff",
                    "red": dyn.get("red", "#ff5c5c"),
                    "green": dyn.get("green", "#3dd68c"),
                    "yellow": dyn.get("yellow", "#ffd166"),
                }
        except (OSError, ValueError):
            pass

    if pal is None:
        accent = "#10b981"
        pal = {
            "bg": _tint("#12141a", accent, 0.04),
            "card": _tint("#1a1d24", accent, 0.055),
            "border": _tint("#2a2f3a", accent, 0.12),
            "text": "#eef2f7",
            "muted": "#9aa3b2",
            "accent": accent,
            "accent_text": "#ffffff",
            "red": "#ff5c5c",
            "green": "#3dd68c",
            "yellow": "#ffd166",
        }

    is_light = _luminance(pal["bg"]) > 0.5
    pal["control"] = "#e2e6ee" if is_light else _tint("#222630", pal["accent"], 0.07)
    pal["control_hover"] = "#d5dbe6" if is_light else _tint("#2c313d", pal["accent"], 0.12)
    pal["header_bg"] = "#e6e9ef" if is_light else _tint("#0d0f14", pal["accent"], 0.03)
    try:
        settings = json.loads(SETTINGS_JSON.read_text(encoding="utf-8"))
        finish = settings.get("panelFinish") if isinstance(settings, dict) else None
    except (OSError, ValueError):
        finish = None
    finishes = {
        "light": ("#f4f6fb", "#e9eef6", "#ffffff", "#cdd6e2", "#dce5ef", "#cbd9ea"),
        "graphite": ("#12141a", "#0d0f14", "#1a1d24", "#2a2f3a", "#222630", "#2c313d"),
        "oled": ("#000000", "#000000", "#0b0b0b", "#313131", "#191919", "#282828"),
    }
    if isinstance(finish, str) and finish in finishes:
        keys = ("bg", "header_bg", "card", "border", "control", "control_hover")
        pal.update(zip(keys, finishes[finish]))
        is_light = finish == "light"
        pal["text"] = "#18202c" if is_light else "#eef2f7"
        pal["muted"] = "#505d70" if is_light else "#9aa3b2"
    pal["is_light"] = is_light
    return pal


def build_css(pal):
    ar, ag, ab = _hex_to_rgb(pal["accent"])
    gr, gg, gb = _hex_to_rgb(pal["green"])
    yr, yg, yb = _hex_to_rgb(pal["yellow"])
    rr, rg, rb = _hex_to_rgb(pal["red"])
    return f"""
    window.switcher-win, .switcher {{
        background: {pal['bg']};
        color: {pal['text']};
    }}
    headerbar.sw-header {{
        background: {pal['header_bg']};
        color: {pal['text']};
        border-bottom: 1px solid {pal['border']};
        box-shadow: none;
        padding: 4px 8px;
    }}
    headerbar.sw-header button, headerbar.sw-header dropdown button {{
        background: {pal['control']};
        color: {pal['text']};
        border: 1px solid {pal['border']};
        border-radius: 8px;
        box-shadow: none;
    }}
    headerbar.sw-header button:hover, headerbar.sw-header dropdown button:hover {{
        background: {pal['control_hover']};
    }}
    .sw-title {{
        font-size: 16px;
        font-weight: 600;
        color: {pal['text']};
    }}
    .sw-subtitle {{
        font-size: 12px;
        color: {pal['muted']};
    }}
    .sw-card {{
        background: {pal['card']};
        border: 1px solid {pal['border']};
        border-radius: 14px;
        padding: 16px;
    }}
    .sw-nav-card {{
        background: {pal['card']};
        border: 1px solid {pal['border']};
        border-radius: 14px;
        padding: 14px 16px;
        color: {pal['text']};
        box-shadow: none;
    }}
    .sw-nav-card:hover {{
        background: {pal['control']};
        border-color: rgba({ar}, {ag}, {ab}, 0.55);
    }}
    .sw-section-title {{
        font-size: 13px;
        font-weight: 700;
        color: {pal['muted']};
    }}
    .sw-row-title {{
        font-size: 14px;
        font-weight: 600;
        color: {pal['text']};
    }}
    .sw-hint {{
        font-size: 12px;
        color: {pal['muted']};
    }}
    .sw-error {{
        font-size: 12px;
        color: {pal['red']};
    }}
    .sw-pill {{
        border-radius: 999px;
        padding: 3px 10px;
        font-size: 12px;
        font-weight: 600;
    }}
    .sw-pill.on {{
        background: rgba({gr}, {gg}, {gb}, 0.16);
        color: {pal['green']};
        border: 1px solid rgba({gr}, {gg}, {gb}, 0.35);
    }}
    .sw-pill.paused {{
        background: rgba({yr}, {yg}, {yb}, 0.16);
        color: {pal['yellow']};
        border: 1px solid rgba({yr}, {yg}, {yb}, 0.35);
    }}
    .sw-pill.off {{
        background: rgba({rr}, {rg}, {rb}, 0.14);
        color: {pal['red']};
        border: 1px solid rgba({rr}, {rg}, {rb}, 0.30);
    }}
    .sw-kbd {{
        background: {pal['control']};
        border: 1px solid {pal['border']};
        border-radius: 7px;
        padding: 4px 9px;
        font-family: monospace;
        font-size: 12px;
        font-weight: 600;
        color: {pal['accent']};
    }}
    .sw-page-title {{
        font-size: 19px;
        font-weight: 700;
        color: {pal['text']};
    }}
    .sw-btn {{
        background: {pal['control']};
        color: {pal['text']};
        border: 1px solid {pal['border']};
        border-radius: 9px;
        padding: 7px 14px;
        box-shadow: none;
    }}
    .sw-btn:hover {{
        background: {pal['control_hover']};
    }}
    .sw-search, .sw-textview, .sw-textview text {{
        background: {pal['control']};
        color: {pal['text']};
        caret-color: {pal['accent']};
    }}
    .sw-search {{
        border: 1px solid {pal['border']};
        border-radius: 10px;
        padding: 6px 10px;
    }}
    .sw-test-box {{
        border: 1px solid {pal['border']};
        border-radius: 12px;
        background: {pal['control']};
    }}
    .sw-link {{
        color: {pal['accent']};
        background: transparent;
        border: 0;
        box-shadow: none;
    }}
    .sw-divider {{
        background: {pal['border']};
        min-height: 1px;
    }}
    switch {{
        background: {pal['control']};
        border: 1px solid {pal['border']};
    }}
    switch:checked {{
        background: {pal['accent']};
        border-color: {pal['accent']};
    }}
    """.encode("utf-8")


def label(text, cls=None, wrap=True):
    lbl = Gtk.Label(label=text, xalign=0, wrap=wrap)
    if cls:
        for c in (cls if isinstance(cls, (list, tuple)) else [cls]):
            lbl.add_css_class(c)
    return lbl


def pad(widget, amount):
    for edge in ("top", "bottom", "start", "end"):
        getattr(widget, "set_margin_" + edge)(amount)


def show(app):
    if app.get_active_window():
        app.get_active_window().present()
        return

    values = preferences()
    state_obj = {"lang": detect_language(), "updating_switch": False, "updating_lang": False}

    def tr(key):
        return STRINGS.get(state_obj["lang"], STRINGS["en"]).get(key, STRINGS["en"][key])

    win = Gtk.ApplicationWindow(application=app, title=tr("title"))
    win.add_css_class("switcher-win")
    win.set_icon_name("cajlatland-switcher")
    win.set_default_size(680, 560)

    css = Gtk.CssProvider()
    Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

    def apply_theme():
        css.load_from_data(build_css(detect_theme()))

    apply_theme()

    header = Gtk.HeaderBar(css_classes=["sw-header"])
    back_btn = Gtk.Button(icon_name="go-previous-symbolic", visible=False)
    header.pack_start(back_btn)

    title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, valign=Gtk.Align.CENTER)
    header_title = Gtk.Label(label=tr("title"), css_classes=["sw-title"], xalign=0)
    header_sub = Gtk.Label(label=tr("subtitle"), css_classes=["sw-subtitle"], xalign=0)
    title_box.append(header_title)
    title_box.append(header_sub)
    header.set_title_widget(title_box)

    lang_codes = [code for code, _, _ in LANGUAGES]
    lang_model = Gtk.StringList.new([f"{short} · {name}" for _, short, name in LANGUAGES])
    lang_dropdown = Gtk.DropDown(model=lang_model)
    lang_dropdown.set_selected(lang_codes.index(state_obj["lang"]) if state_obj["lang"] in lang_codes else 0)
    about_btn = Gtk.Button(icon_name="help-about-symbolic")
    header.pack_end(about_btn)
    header.pack_end(lang_dropdown)
    win.set_titlebar(header)

    shell = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, css_classes=["switcher"])
    win.set_child(shell)

    pages = Gtk.Stack(
        vexpand=True,
        hhomogeneous=False,
        vhomogeneous=False,
        transition_type=Gtk.StackTransitionType.SLIDE_LEFT_RIGHT,
        transition_duration=180,
    )
    shell.append(pages)

    widgets_to_refresh = []

    def bind_text(widget, key_or_fn, prop="label"):
        def _update():
            val = key_or_fn() if callable(key_or_fn) else tr(key_or_fn)
            if prop == "label":
                widget.set_label(val)
            elif prop == "text":
                widget.set_text(val)
            elif prop == "tooltip":
                widget.set_tooltip_text(val)
            elif prop == "placeholder":
                widget.set_placeholder_text(val)
            elif prop == "title":
                widget.set_title(val)
        widgets_to_refresh.append(_update)
        _update()

    bind_text(win, "title", prop="title")
    win.set_title(tr("title"))
    bind_text(header_title, "title", prop="text")
    bind_text(header_sub, "subtitle", prop="text")
    bind_text(back_btn, "back_tip", prop="tooltip")
    bind_text(about_btn, "about_tip", prop="tooltip")

    def make_page(name, title_key=None):
        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        pad(content, 20)
        scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, vexpand=True)
        scroll.set_child(content)
        pages.add_named(scroll, name)
        if title_key:
            heading = label(tr(title_key), "sw-page-title")
            bind_text(heading, title_key, prop="text")
            content.append(heading)
        return content

    def go(name):
        pages.set_visible_child_name(name)
        back_btn.set_visible(name != "home")

    back_btn.connect("clicked", lambda *_: go("settings" if pages.get_visible_child_name() in ("exceptions", "dict") else "home"))
    about_btn.connect("clicked", lambda *_: go("about"))

    # ── HOME ────────────────────────────────────────────────────────────────
    home = make_page("home")

    hero = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14, css_classes=["sw-card"])
    hero_icon = Gtk.Image(icon_name="cajlatland-switcher", pixel_size=44, valign=Gtk.Align.CENTER)
    hero.append(hero_icon)

    hero_text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4, hexpand=True, valign=Gtk.Align.CENTER)
    hero_title_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    master_lbl = label(tr("master_title"), "sw-row-title", wrap=False)
    bind_text(master_lbl, "master_title", prop="text")
    status_pill = Gtk.Label(css_classes=["sw-pill", "off"])
    hero_title_row.append(master_lbl)
    hero_title_row.append(status_pill)
    master_sub = label(tr("master_sub"), "sw-hint")
    bind_text(master_sub, "master_sub", prop="text")
    hero_text.append(hero_title_row)
    hero_text.append(master_sub)
    hero.append(hero_text)

    master_switch = Gtk.Switch(valign=Gtk.Align.CENTER)

    def on_master_toggled(sw, _param):
        if state_obj["updating_switch"]:
            return
        values["enabled"] = sw.get_active()
        save(values)
        subprocess.run(["systemctl", "--user", "restart" if values["enabled"] else "stop", unit])
        refresh_status()

    master_switch.connect("notify::active", on_master_toggled)
    hero.append(master_switch)
    home.append(hero)

    nav_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12, homogeneous=True)
    home.append(nav_row)

    def nav_card(icon_name, title_key, sub_key, callback):
        btn = Gtk.Button(css_classes=["sw-nav-card"])
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        row.append(Gtk.Image(icon_name=icon_name, pixel_size=26, valign=Gtk.Align.CENTER))
        col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3, hexpand=True)
        t_lbl = label(tr(title_key), "sw-row-title")
        s_lbl = label(tr(sub_key), "sw-hint")
        bind_text(t_lbl, title_key, prop="text")
        bind_text(s_lbl, sub_key, prop="text")
        col.append(t_lbl)
        col.append(s_lbl)
        row.append(col)
        row.append(Gtk.Image(icon_name="go-next-symbolic", valign=Gtk.Align.CENTER))
        btn.set_child(row)
        btn.connect("clicked", callback)
        nav_row.append(btn)

    nav_card("input-keyboard-symbolic", "tile_test", "tile_test_sub", lambda *_: open_test())
    nav_card("preferences-system-symbolic", "tile_settings", "tile_settings_sub", lambda *_: go("settings"))

    gestures_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["sw-card"])
    g_title = label(tr("gestures_title"), "sw-section-title")
    bind_text(g_title, "gestures_title", prop="text")
    gestures_card.append(g_title)

    for key_id, desc_id in (
        ("g_single_key", "g_single_desc"),
        ("g_double_key", "g_double_desc"),
        ("g_chord_key", "g_chord_desc"),
        ("g_hold_key", "g_hold_desc"),
    ):
        g_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        cap = Gtk.Label(label=tr(key_id), css_classes=["sw-kbd"], width_chars=15, xalign=0.5)
        bind_text(cap, key_id, prop="text")
        desc = label(tr(desc_id), "sw-hint")
        desc.set_hexpand(True)
        desc.set_valign(Gtk.Align.CENTER)
        bind_text(desc, desc_id, prop="text")
        g_row.append(cap)
        g_row.append(desc)
        gestures_card.append(g_row)

    home.append(gestures_card)

    # ── TEST PAGE ───────────────────────────────────────────────────────────
    test_page = make_page("test", "test_title")
    test_hint = label(tr("test_hint"), "sw-hint")
    bind_text(test_hint, "test_hint", prop="text")
    test_page.append(test_hint)

    field = Gtk.TextView(
        wrap_mode=Gtk.WrapMode.WORD_CHAR,
        left_margin=12,
        right_margin=12,
        top_margin=10,
        bottom_margin=10,
        css_classes=["sw-textview"],
    )
    sc = Gtk.ScrolledWindow(min_content_height=140, vexpand=True, css_classes=["sw-test-box"])
    sc.set_child(field)
    test_page.append(sc)

    clear_btn = Gtk.Button(label=tr("clear"), halign=Gtk.Align.END, css_classes=["sw-btn"])
    bind_text(clear_btn, "clear")
    clear_btn.connect("clicked", lambda *_: field.get_buffer().set_text(""))
    test_page.append(clear_btn)

    def open_test():
        go("test")
        field.grab_focus()

    # ── SETTINGS PAGE ───────────────────────────────────────────────────────
    settings_page = make_page("settings", "settings_title")
    options_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["sw-card"])
    settings_page.append(options_card)

    option_specs = (
        ("layout", "opt_layout", "opt_layout_sub"),
        ("typos", "opt_typos", "opt_typos_sub"),
        ("single", "opt_single", "opt_single_sub"),
        ("double", "opt_double", "opt_double_sub"),
        ("chord", "opt_chord", "opt_chord_sub"),
    )
    for idx, (opt_key, title_key, sub_key) in enumerate(option_specs):
        if idx > 0:
            options_card.append(Gtk.Box(css_classes=["sw-divider"]))
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
        t_lbl = label(tr(title_key), "sw-row-title")
        s_lbl = label(tr(sub_key), "sw-hint")
        bind_text(t_lbl, title_key, prop="text")
        bind_text(s_lbl, sub_key, prop="text")
        col.append(t_lbl)
        col.append(s_lbl)
        row.append(col)

        sw = Gtk.Switch(active=values[opt_key], valign=Gtk.Align.CENTER)

        def on_opt_change(widget, _prop, k=opt_key):
            values[k] = widget.get_active()
            save(values)

        sw.connect("notify::active", on_opt_change)
        row.append(sw)
        options_card.append(row)

    options_card.append(Gtk.Box(css_classes=["sw-divider"]))
    latin_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
    latin_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
    latin_t = label(tr("latin_title"), "sw-row-title")
    latin_s = label(tr("latin_sub"), "sw-hint")
    bind_text(latin_t, "latin_title", prop="text")
    bind_text(latin_s, "latin_sub", prop="text")
    latin_col.append(latin_t)
    latin_col.append(latin_s)
    latin_row.append(latin_col)
    latin_codes = [c for c, _ in LATIN_LAYOUTS]
    latin_dd = Gtk.DropDown(model=Gtk.StringList.new([lbl for _, lbl in LATIN_LAYOUTS]), valign=Gtk.Align.CENTER)
    latin_dd.set_selected(latin_codes.index(values.get("latin", "us")) if values.get("latin") in latin_codes else 0)

    def on_latin_change(dd, _param):
        idx = dd.get_selected()
        if 0 <= idx < len(latin_codes):
            values["latin"] = latin_codes[idx]
            save(values)
            restart_if_active()

    latin_dd.connect("notify::selected", on_latin_change)
    latin_row.append(latin_dd)
    options_card.append(latin_row)

    exc_btn = Gtk.Button(css_classes=["sw-nav-card"])
    exc_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
    exc_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
    exc_title = label(tr("exceptions_btn"), "sw-row-title")
    exc_sub = label(tr("exceptions_sub"), "sw-hint")
    bind_text(exc_title, "exceptions_btn", prop="text")
    bind_text(exc_sub, "exceptions_sub", prop="text")
    exc_col.append(exc_title)
    exc_col.append(exc_sub)
    exc_row.append(exc_col)
    exc_row.append(Gtk.Image(icon_name="go-next-symbolic", valign=Gtk.Align.CENTER))
    exc_btn.set_child(exc_row)
    settings_page.append(exc_btn)

    dict_btn = Gtk.Button(css_classes=["sw-nav-card"])
    dict_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
    dict_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
    dict_title_lbl = label(tr("dict_btn"), "sw-row-title")
    dict_sub_lbl = label(tr("dict_sub"), "sw-hint")
    bind_text(dict_title_lbl, "dict_btn", prop="text")
    bind_text(dict_sub_lbl, "dict_sub", prop="text")
    dict_col.append(dict_title_lbl)
    dict_col.append(dict_sub_lbl)
    dict_row.append(dict_col)
    dict_row.append(Gtk.Image(icon_name="go-next-symbolic", valign=Gtk.Align.CENTER))
    dict_btn.set_child(dict_row)
    settings_page.append(dict_btn)

    # ── DICTIONARY & SNIPPETS PAGE ──────────────────────────────────────────
    dict_page = make_page("dict", "dict_title")
    words_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["sw-card"])
    words_head = label(tr("dict_words_title"), "sw-section-title")
    bind_text(words_head, "dict_words_title", prop="text")
    words_card.append(words_head)

    word_add_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    word_entry = Gtk.Entry(hexpand=True, placeholder_text=tr("dict_word_ph"), css_classes=["sw-search"])
    bind_text(word_entry, "dict_word_ph", prop="placeholder")
    word_add_btn = Gtk.Button(label=tr("add"), css_classes=["sw-btn"])
    bind_text(word_add_btn, "add")
    word_add_row.append(word_entry)
    word_add_row.append(word_add_btn)
    words_card.append(word_add_row)
    words_list = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    words_card.append(words_list)
    dict_page.append(words_card)

    snip_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["sw-card"])
    snip_head = label(tr("dict_snip_title"), "sw-section-title")
    bind_text(snip_head, "dict_snip_title", prop="text")
    snip_card.append(snip_head)

    snip_add_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    snip_trig = Gtk.Entry(placeholder_text=tr("dict_snip_trig_ph"), width_chars=14, css_classes=["sw-search"])
    snip_exp = Gtk.Entry(hexpand=True, placeholder_text=tr("dict_snip_exp_ph"), css_classes=["sw-search"])
    bind_text(snip_trig, "dict_snip_trig_ph", prop="placeholder")
    bind_text(snip_exp, "dict_snip_exp_ph", prop="placeholder")
    snip_add_btn = Gtk.Button(label=tr("add"), css_classes=["sw-btn"])
    bind_text(snip_add_btn, "add")
    snip_add_row.append(snip_trig)
    snip_add_row.append(snip_exp)
    snip_add_row.append(snip_add_btn)
    snip_card.append(snip_add_row)
    snip_list = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    snip_card.append(snip_list)
    dict_page.append(snip_card)

    def render_dict_and_snippets():
        while child := words_list.get_first_child():
            words_list.remove(child)
        words = load_dictionary()
        if not words:
            words_list.append(label(tr("empty_dict"), "sw-hint"))
        for w in words:
            r = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            lbl = label(w, "sw-row-title")
            lbl.set_hexpand(True)
            rm = Gtk.Button(icon_name="user-trash-symbolic", css_classes=["sw-btn"])

            def _rm_word(_b, target=w):
                save_dictionary([x for x in load_dictionary() if x != target])
                restart_if_active()
                render_dict_and_snippets()

            rm.connect("clicked", _rm_word)
            r.append(lbl)
            r.append(rm)
            words_list.append(r)

        while child := snip_list.get_first_child():
            snip_list.remove(child)
        snips = load_snippets()
        if not snips:
            snip_list.append(label(tr("empty_snip"), "sw-hint"))
        for trig, exp in sorted(snips.items()):
            r = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            r.append(Gtk.Label(label=trig, css_classes=["sw-kbd"]))
            exp_lbl = label(exp, "sw-hint")
            exp_lbl.set_hexpand(True)
            exp_lbl.set_valign(Gtk.Align.CENTER)
            rm = Gtk.Button(icon_name="user-trash-symbolic", css_classes=["sw-btn"])

            def _rm_snip(_b, key=trig):
                cur = load_snippets()
                cur.pop(key, None)
                save_snippets(cur)
                restart_if_active()
                render_dict_and_snippets()

            rm.connect("clicked", _rm_snip)
            r.append(exp_lbl)
            r.append(rm)
            snip_list.append(r)

    def add_word(*_):
        val = word_entry.get_text().strip()
        if not val:
            return
        cur = load_dictionary()
        cur.append(val)
        save_dictionary(cur)
        word_entry.set_text("")
        restart_if_active()
        render_dict_and_snippets()

    def add_snippet(*_):
        trig = snip_trig.get_text().strip()
        exp = snip_exp.get_text()
        if not trig or not exp:
            return
        cur = load_snippets()
        cur[trig] = exp
        save_snippets(cur)
        snip_trig.set_text("")
        snip_exp.set_text("")
        restart_if_active()
        render_dict_and_snippets()

    word_add_btn.connect("clicked", add_word)
    word_entry.connect("activate", add_word)
    snip_add_btn.connect("clicked", add_snippet)
    snip_exp.connect("activate", add_snippet)

    def open_dict_page(*_):
        render_dict_and_snippets()
        go("dict")

    dict_btn.connect("clicked", open_dict_page)

    # ── EXCEPTIONS PAGE ─────────────────────────────────────────────────────
    exceptions_page = make_page("exceptions", "exceptions_title")
    exc_hint = label(tr("exceptions_hint"), "sw-hint")
    bind_text(exc_hint, "exceptions_hint", prop="text")
    exceptions_page.append(exc_hint)

    search_entry = Gtk.SearchEntry(placeholder_text=tr("exceptions_search"), css_classes=["sw-search"])
    bind_text(search_entry, "exceptions_search", prop="placeholder")
    exceptions_page.append(search_entry)

    exc_note = label(tr("exceptions_note"), "sw-hint")
    bind_text(exc_note, "exceptions_note", prop="text")
    exceptions_page.append(exc_note)

    exc_error = label("", "sw-error")
    exc_error.set_visible(False)
    exceptions_page.append(exc_error)

    listing_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, css_classes=["sw-card"])
    exceptions_page.append(listing_card)

    catalog = {}
    app_icons = {}

    def render_exclusions(*_):
        while child := listing_card.get_first_child():
            listing_card.remove(child)
        try:
            items = excluded.load()
            exc_error.set_visible(False)
        except (OSError, ValueError):
            exc_error.set_text(tr("exceptions_read_err"))
            exc_error.set_visible(True)
            return
        enabled_set = {k.casefold() for k in items}
        defaults_map = excluded.default_labels(state_obj["lang"])
        names = {**{k.casefold(): k for k in items}, **catalog, **defaults_map}
        term = search_entry.get_text().strip().casefold()
        matches = [(key, name) for key, name in names.items() if term in (key + " " + name).casefold()]
        if not matches and term and not any(c.isspace() for c in term):
            matches = [(term, term)]
        for idx, (key, name) in enumerate(sorted(matches, key=lambda pair: pair[1].casefold())):
            if idx > 0:
                listing_card.append(Gtk.Box(css_classes=["sw-divider"]))
            locked = excluded.protected(key) or (key != "jetbrains-*" and key.startswith("jetbrains-") and "jetbrains-*" in enabled_set)
            line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            gicon = app_icons.get(key)
            if gicon is not None:
                line.append(Gtk.Image.new_from_gicon(gicon))
            else:
                line.append(Gtk.Image(icon_name="application-x-executable-symbolic"))
            text_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1, hexpand=True)
            text_col.append(label(name, "sw-row-title"))
            if name.casefold() != key:
                text_col.append(label(key, "sw-hint"))
            line.append(text_col)
            sw = Gtk.Switch(active=locked or key in enabled_set, sensitive=not locked, valign=Gtk.Align.CENTER)
            sw.set_tooltip_text(tr("protected_tip") if locked else tr("exclude_tip").format(name=name))

            def on_toggle(widget, _prop, value=key):
                try:
                    saved = [i for i in excluded.load() if i.casefold() != value]
                    if widget.get_active():
                        saved.append(value)
                    excluded.store(saved)
                    exc_error.set_visible(False)
                    if value == "jetbrains-*":
                        GLib.idle_add(render_exclusions)
                except (OSError, ValueError):
                    exc_error.set_text(tr("exceptions_save_err"))
                    exc_error.set_visible(True)
                    GLib.idle_add(render_exclusions)

            sw.connect("notify::active", on_toggle)
            line.append(sw)
            listing_card.append(line)

    search_entry.connect("search-changed", render_exclusions)

    def open_exceptions(*_):
        catalog.clear()
        app_icons.clear()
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
                app_icons[key] = item.get_icon()
        try:
            clients = json.loads(subprocess.check_output(["hyprctl", "-j", "clients"], timeout=1))
            for w in clients:
                if w.get("class"):
                    catalog.setdefault(w["class"].casefold(), w["class"])
        except (ValueError, OSError, subprocess.SubprocessError):
            pass
        go("exceptions")
        search_entry.set_text("")
        exc_error.set_visible(False)
        render_exclusions()
        search_entry.grab_focus()

    exc_btn.connect("clicked", open_exceptions)

    # ── ABOUT PAGE ──────────────────────────────────────────────────────────
    about_page = make_page("about", "about_title")
    about_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["sw-card"])
    about_ver = label(f"Cajlatland Switcher · v{VERSION}", "sw-row-title")
    about_p1 = label(tr("about_body_1"), "sw-hint")
    about_p2 = label(tr("about_body_2"), "sw-hint")
    bind_text(about_p1, "about_body_1", prop="text")
    bind_text(about_p2, "about_body_2", prop="text")
    about_card.append(about_ver)
    about_card.append(about_p1)
    about_card.append(about_p2)
    about_page.append(about_card)

    links_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4, css_classes=["sw-card"])
    for link_key, url in (
        ("link_switcher", REPO),
        ("link_cajlatland", CAJLATLAND_REPO),
        ("link_github", "https://github.com/cajlat1kkk"),
        ("link_vk", "https://vk.ru/ilyshalaev"),
        ("link_telegram", "https://t.me/IlyShalaev"),
    ):
        link_btn = Gtk.LinkButton(uri=url, label=tr(link_key), halign=Gtk.Align.START, css_classes=["sw-link"])
        bind_text(link_btn, link_key)
        links_card.append(link_btn)
    about_page.append(links_card)

    def refresh_status():
        running = active()
        paused = (Path(GLib.get_user_runtime_dir()) / "cajlatland-switcher.paused").exists()
        status_pill.remove_css_class("on")
        status_pill.remove_css_class("paused")
        status_pill.remove_css_class("off")
        if running and paused:
            status_pill.set_text(f"● {tr('status_paused')}")
            status_pill.add_css_class("paused")
        elif running:
            status_pill.set_text(f"● {tr('status_on')}")
            status_pill.add_css_class("on")
        else:
            status_pill.set_text(f"○ {tr('status_off')}")
            status_pill.add_css_class("off")
        state_obj["updating_switch"] = True
        master_switch.set_active(running)
        state_obj["updating_switch"] = False
        return True

    def apply_language(new_lang):
        if new_lang not in SUPPORTED_LANGS:
            return
        state_obj["lang"] = new_lang
        win.set_title(tr("title"))
        for fn in widgets_to_refresh:
            fn()
        refresh_status()
        if pages.get_visible_child_name() == "exceptions":
            render_exclusions()
        elif pages.get_visible_child_name() == "dict":
            render_dict_and_snippets()

    def on_lang_selected(dropdown, _param):
        if state_obj["updating_lang"]:
            return
        idx = dropdown.get_selected()
        if 0 <= idx < len(lang_codes):
            apply_language(lang_codes[idx])

    lang_dropdown.connect("notify::selected", on_lang_selected)

    def on_shell_state_changed(_monitor, file, other_file, _event):
        names = {f.get_basename() for f in (file, other_file) if f is not None}
        if names & {SETTINGS_JSON.name, STATE_JSON.name, DYNAMIC_COLORS_JSON.name}:
            GLib.idle_add(apply_theme)
        if SETTINGS_JSON.name in names:
            detected = detect_language()
            if detected != state_obj["lang"]:
                def _sync():
                    state_obj["updating_lang"] = True
                    lang_dropdown.set_selected(lang_codes.index(detected))
                    state_obj["updating_lang"] = False
                    apply_language(detected)
                    return False
                GLib.idle_add(_sync)

    state_monitor = None
    try:
        if SHELL_STATE_DIR.exists():
            state_monitor = Gio.File.new_for_path(str(SHELL_STATE_DIR)).monitor_directory(
                Gio.FileMonitorFlags.WATCH_MOVES, None
            )
            state_monitor.connect("changed", on_shell_state_changed)
    except GLib.Error:
        state_monitor = None

    refresh_status()
    timer = GLib.timeout_add_seconds(4, refresh_status)

    def on_close(*_):
        GLib.source_remove(timer)
        if state_monitor is not None:
            state_monitor.cancel()
        return False

    win.connect("close-request", on_close)
    go("home")
    win.present()


if __name__ == "__main__":
    app = Gtk.Application(application_id="org.cajlatland.Switcher")
    app.connect("activate", show)
    app.run([])
