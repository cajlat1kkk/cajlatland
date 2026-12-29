// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T H E M E   S E R V I C E                                              │
// │   active palette · persistence and adaptive colours                      │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

import "../theme"

// Owns which palette is active and keeps that choice across restarts.
QtObject {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/theme_manager.py")

    property string activeId: "graphite_studio"
    property string previewId: ""
    property var dynamicColors: null

    // The adaptive entry has no static colours: they come from the wallpaper.
    readonly property var adaptiveTheme: ({
        id: "adaptive",
        name: "Adaptive (Wallpaper)",
        badge: "From Wallpaper",
        adaptive: true,
        colors: null
    })

    // Built from Palettes so a palette is described exactly once.
    readonly property var availableThemes: Palettes.list.concat([root.adaptiveTheme])

    // The wallpaper colours once extracted, the current theme until then.
    readonly property var adaptiveSwatches: root.dynamicColors
        ? [root.dynamicColors.background, root.dynamicColors.surface,
           root.dynamicColors.accent, root.dynamicColors.text]
        : [Theme.background, Theme.surface, Theme.accent, Theme.text]

    // Restores the persisted choice on startup.
    readonly property Process stateProcess: Process {
        command: [root.script, "get-state"]
        running: true
        stdout: StdioCollector {
            // streamFinished, not textChanged: the collector fires per chunk
            // and JSON.parse on half a document throws.
            onStreamFinished: {
                const state = root.parseJson(text, "shell state")
                if (state && state.activeTheme)
                    root.setTheme(state.activeTheme, false)
            }
        }
    }

    // If the wallpaper changes during extraction, discard the stale result and
    // read the latest wallpaper once the backend has exited.
    property bool extractAgain: false
    readonly property Process extractProcess: Process {
        onExited: {
            if (root.extractAgain) {
                root.extractAgain = false
                Qt.callLater(root.reloadAdaptiveColors)
            }
        }
        command: [root.script, "extract-colors"]
        stdout: StdioCollector {
            onStreamFinished: {
                const colors = root.parseJson(text, "wallpaper colours")
                if (root.extractAgain)
                    return
                root.dynamicColors = colors
                root.applyCurrent()
            }
        }
    }

    readonly property Process persistProcess: Process {}

    // The applications to write, as the shell holds them, ahead of the
    // settings file's next write.
    readonly property Process terminalProcess: Process {
        environment: ({ CAJLATLAND_THEME_TARGETS: root.themeTargets })
        onExited: {
            const colors = root.pendingColors
            root.pendingColors = null
            if (colors)
                root.pushTerminal(colors)
        }
    }

    // ── FONT ────────────────────────────────────────────────────────────────
    //
    // The monospace family is pushed to kitty so the terminal follows the
    // setting.
    readonly property string terminalFont: SettingsService.fontMono

    onTerminalFontChanged: root.pushTerminalFont()

    function pushTerminalFont(): void {
        if (!SettingsService.arrived)
            return
        root.fontProcess.command = [root.script, "push-terminal-font",
                                    SettingsService.fontMono]
        if (root.fontProcess.running)
            root.fontAgain = true
        else
            root.fontProcess.running = true
    }

    // A push asked for while one runs goes again when it exits; a running
    // Process ignores being started.
    property bool fontAgain: false
    readonly property Process fontProcess: Process {
        onExited: if (root.fontAgain) {
            root.fontAgain = false
            root.pushTerminalFont()
        }
    }

    // ── GROUND ──────────────────────────────────────────────────────────────
    //
    // The terminal's ground, chosen beside the shell's.
    readonly property string terminalGround: SettingsService.terminalGround

    onTerminalGroundChanged: root.pushTerminalGround()

    function pushTerminalGround(): void {
        if (!SettingsService.arrived)
            return
        root.groundProcess.command = [root.script, "push-terminal-ground",
                                      SettingsService.terminalGround]
        if (root.groundProcess.running)
            root.groundAgain = true
        else
            root.groundProcess.running = true
    }

    property bool groundAgain: false
    readonly property Process groundProcess: Process {
        onExited: if (root.groundAgain) {
            root.groundAgain = false
            root.pushTerminalGround()
        }
    }

    // Also pushed at startup, once the settings are read: before that they
    // hold the defaults, and a setting that never changes would leave the
    // fragment kitty.conf includes unwritten.
    function pushTerminalSettings(): void {
        root.pushTerminalFont()
        root.pushTerminalGround()
        root.pushGreeting()
    }

    Component.onCompleted: root.pushTerminalSettings()

    readonly property Connections settingsArrival: Connections {
        target: SettingsService
        function onArrivedChanged(): void {
            root.pushedTargets = root.themeTargets
            root.pushTerminalSettings()
            root.checkDayNight()
        }
    }

    // ── DAY / NIGHT SCHEDULE ────────────────────────────────────────────────

    readonly property Timer dayNightTimer: Timer {
        interval: 60000
        repeat: true
        running: SettingsService.arrived && SettingsService.autoDayNight
        onTriggered: root.checkDayNight()
    }

    readonly property Connections dayNightSettings: Connections {
        target: SettingsService
        function onAutoDayNightChanged(): void { root.checkDayNight() }
        function onDayPaletteChanged(): void { root.checkDayNight() }
        function onNightPaletteChanged(): void { root.checkDayNight() }
        function onDayStartHourChanged(): void { root.checkDayNight() }
        function onNightStartHourChanged(): void { root.checkDayNight() }
    }

    function checkDayNight(): void {
        if (!SettingsService.arrived || !SettingsService.autoDayNight)
            return
        const hour = new Date().getHours()
        const start = SettingsService.dayStartHour
        const end = SettingsService.nightStartHour
        const isDay = start <= end ? (hour >= start && hour < end) : (hour >= start || hour < end)
        const targetPalette = isDay ? SettingsService.dayPalette : SettingsService.nightPalette
        const targetWallpaper = isDay ? SettingsService.dayWallpaper : SettingsService.nightWallpaper
        if (targetPalette && targetPalette !== root.activeId)
            root.setTheme(targetPalette)
        if (targetWallpaper && targetWallpaper !== WallpaperService.chosen)
            WallpaperService.apply(targetWallpaper)
    }

    // ── GREETING ────────────────────────────────────────────────────────────
    //
    // Which scene `fa` shows. The palette push redraws all of them
    // (`greeting.py`); this only records the choice. `random` is resolved
    // by `fa`.
    readonly property var greetings: [
        { id: "lava", label: "Lava lamp" },
        { id: "critters", label: "Critters" },
        { id: "koi", label: "Koi" },
        { id: "invaders", label: "Invaders" },
        { id: "random", label: "Random" }
    ]

    readonly property string greetingScript: Quickshell.shellPath("scripts/greeting.py")
    readonly property string greeting: SettingsService.greeting

    onGreetingChanged: root.pushGreeting()

    // A running Process ignores being started again, so queue the latest
    // pick.
    property bool greetingPending: false

    function pushGreeting(): void {
        if (root.greetingProcess.running) {
            root.greetingPending = true
            return
        }
        root.greetingProcess.command = [root.greetingScript, "choose", SettingsService.greeting]
        root.greetingProcess.running = true
    }

    readonly property Process greetingProcess: Process {
        onExited: {
            if (root.greetingPending) {
                root.greetingPending = false
                root.pushGreeting()
            }
        }
    }

    // Written by `greeting.py` once every scene is redrawn. The settings
    // tiles reload on this rather than on the palette change, when the new
    // scenes are still being drawn.
    property string greetingStamp: ""

    readonly property FileView greetingStampView: FileView {
        path: `${SettingsService.stateDirectory}/greeting.stamp`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.greetingStamp = text().trim()
    }

    // The backend writes the colour fragment kitty.conf includes and repaints
    // open kitty windows.
    function pushTerminal(colors: var): void {
        if (!colors)
            return
        if (root.terminalProcess.running) {
            root.pendingColors = colors
            return
        }
        root.terminalProcess.command = [root.script, "push-terminal-palette",
                                        JSON.stringify(colors)]
        root.terminalProcess.running = true
    }

    // A push asked for while one runs, sent when it ends.
    property var pendingColors: null

    // The colours on screen, for a push that is not a change of palette.
    function currentColors(): var {
        return root.colorsFor(root.activeId, root.dynamicColors)
    }

    function colorsFor(id: string, wallpaper: var): var {
        if (id === "adaptive") {
            if (!wallpaper)
                return Palettes.byId("graphite_studio")?.colors ?? null
            return Object.assign({}, Palettes.byId("graphite_studio").colors, {
                accent: wallpaper.accent,
                accentHover: wallpaper.accentHover,
                accentText: wallpaper.accentText
            })
        }
        return Palettes.byId(id)?.colors ?? Palettes.byId("graphite_studio")?.colors ?? null
    }

    function applyCurrent(): void {
        const effectiveId = root.previewId !== "" ? root.previewId : root.activeId
        const colors = root.colorsFor(effectiveId, root.dynamicColors)
        if (!colors)
            return
        const name = effectiveId === "adaptive"
            ? root.adaptiveTheme.name
            : (Palettes.byId(effectiveId)?.name ?? "Graphite Studio")
        Theme.activeId = effectiveId
        Theme.apply(colors, name)
        if (root.previewId === "")
            root.pushTerminal(colors)
    }

    function previewPalette(themeId: string): void {
        if (themeId !== "adaptive" && !Palettes.byId(themeId))
            return
        root.previewId = themeId
        root.applyCurrent()
    }

    function clearPreview(): void {
        if (root.previewId === "")
            return
        root.previewId = ""
        root.applyCurrent()
    }

    // A program switched back on in Settings is painted at once rather than
    // on the next change of palette. Compared as text, since a reload of the
    // settings file announces the list again unchanged.
    property string pushedTargets: ""
    readonly property string themeTargets: JSON.stringify(SettingsService.themeTargets ?? null)
    onThemeTargetsChanged: {
        const before = root.pushedTargets
        root.pushedTargets = root.themeTargets
        if (SettingsService.arrived && before !== root.themeTargets)
            root.pushTerminal(root.currentColors())
    }

    function parseJson(text: string, what: string): var {
        if (!text || text.trim() === "")
            return null
        try {
            return JSON.parse(text)
        } catch (error) {
            console.warn(`Cannot parse ${what}:`, error)
            return null
        }
    }

    function reloadAdaptiveColors(): void {
        if (CoreService.ready && WallpaperService.currentWallpaper !== "") {
            CoreService.request({ cmd: "extract_palette", path: WallpaperService.currentWallpaper }, resp => {
                if (resp.palette) {
                    root.dynamicColors = resp.palette
                    root.applyCurrent()
                }
            })
            return
        }
        if (root.extractProcess.running)
            root.extractAgain = true
        else
            root.extractProcess.running = true
    }

    function setTheme(themeId: string, persist = true): void {
        if (themeId !== "adaptive" && !Palettes.byId(themeId)) {
            console.warn("Unknown palette:", themeId)
            return
        }
        root.previewId = ""
        root.activeId = themeId
        Theme.activeId = themeId
        if (themeId !== "adaptive" || root.dynamicColors)
            root.applyCurrent()
        else if (!root.extractProcess.running)
            root.reloadAdaptiveColors()

        if (persist) {
            root.persistProcess.command = [root.script, "set-theme", themeId]
            root.persistProcess.running = true
        }
    }
}
