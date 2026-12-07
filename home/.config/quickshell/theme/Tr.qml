// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T R                                                                    │
// │   singleton · what language the shell speaks                             │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../services"

// Translations, keyed by the English source string and loaded per active
// language from `theme/locales/<lang>.json`, so a missing translation falls
// back to English rather than to an id. `t` reads `language`, so bindings
// through it update when the setting changes.
QtObject {
    id: root

    readonly property string language: SettingsService.language || "en"

    readonly property var languages: [
        { id: "en", code: "EN", label: "English" },
        { id: "ru", code: "RU", label: "Русский" },
        { id: "fr", code: "FR", label: "Français" },
        { id: "de", code: "DE", label: "Deutsch" },
        { id: "es", code: "ES", label: "Español" }
    ]

    readonly property FileView ruFile: FileView { path: Quickshell.shellPath("theme/locales/ru.json"); blockLoading: true; printErrors: false }
    readonly property FileView frFile: FileView { path: Quickshell.shellPath("theme/locales/fr.json"); blockLoading: true; printErrors: false }
    readonly property FileView deFile: FileView { path: Quickshell.shellPath("theme/locales/de.json"); blockLoading: true; printErrors: false }
    readonly property FileView esFile: FileView { path: Quickshell.shellPath("theme/locales/es.json"); blockLoading: true; printErrors: false }

    property var cache: ({})

    function parseFile(lang: string, view: FileView): var {
        if (root.cache[lang])
            return root.cache[lang]
        const raw = view.text()
        if (!raw)
            return ({})
        try {
            const parsed = JSON.parse(raw)
            if (parsed && typeof parsed === "object") {
                root.cache[lang] = parsed
                return parsed
            }
        } catch (err) {
            console.warn(`Cannot parse locale ${lang}:`, err)
        }
        return ({})
    }

    readonly property var activeTable: {
        switch (root.language) {
        case "ru": return root.parseFile("ru", root.ruFile)
        case "fr": return root.parseFile("fr", root.frFile)
        case "de": return root.parseFile("de", root.deFile)
        case "es": return root.parseFile("es", root.esFile)
        default:   return ({})
        }
    }

    function t(text: string): string {
        if (root.language === "en")
            return text
        const table = root.activeTable
        return (table && table[text]) ? table[text] : text
    }

    // One English word that two rooms say differently: the key is
    // "room|text", and a language without that entry takes `t`'s.
    function tIn(room: string, text: string): string {
        if (root.language === "en")
            return text
        const table = root.activeTable
        const key = `${room}|${text}`
        return (table && table[key]) ? table[key] : root.t(text)
    }

    // Plural-aware formatting with `%1` for the count. Russian checks
    // `few|<many>` for 2..4 (excluding 12..14), and French treats 0 as singular.
    function count(n: int, one: string, many: string): string {
        const abs = Math.abs(n)
        if (root.language === "ru") {
            const mod10 = abs % 10
            const mod100 = abs % 100
            if (mod10 === 1 && mod100 !== 11)
                return root.t(one).arg(n)
            if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
                const few = root.activeTable[`few|${many}`]
                if (few)
                    return few.arg(n)
            }
            return root.t(many).arg(n)
        }
        if (root.language === "fr")
            return root.t(abs <= 1 ? one : many).arg(n)
        return root.t(abs === 1 ? one : many).arg(n)
    }

    // A date in the shell's language. Qt's own formatting spells day and
    // month names in English whatever the locale, so English keeps it.
    function date(moment: var, format: string): string {
        return root.language === "en" ? Qt.formatDateTime(moment, format)
            : Qt.locale(root.language).toString(moment, format)
    }

    // A weekday's initial: one key for the week, since in English two
    // initials repeat and in Spanish Wednesday is X.
    function initial(moment: var): string {
        return root.t("M T W T F S S").split(" ")[(moment.getDay() + 6) % 7]
    }
}
