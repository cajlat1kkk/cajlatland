// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S H O R T C U T   S E R V I C E                                        │
// │   keybindings per profile · reading and rebinding                        │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

import "../theme"

// Keys belong to the profile: the `keys` setting maps each bind description
// in `hypr/keybinds.lua` to a combination, so switching profile switches the
// compositor's binds as well as the shell's.
//
// The Lua config cannot read the settings, so the active profile's keys are
// written to `keys.tsv` in the state directory and Hyprland is reloaded.
// Rebinding over `hyprctl eval` is not an option: Lua binds show up in
// `hyprctl binds` as `__lua`, so their actions cannot be read back.
//
// The description is the only field that survives into `hyprctl binds`, so it
// is the key on both sides.
Singleton {
    id: root

    // The shell's shortcuts, in settings order.
    //
    //   name         what shell.qml registers and the dispatcher names
    //   label        display name
    //   description  as written in keybinds.lua; must match exactly
    readonly property var catalogue: [
        { name: "launcher",       label: "Launcher",             description: "Shell · Open the launcher" },
        { name: "superTap",       label: "Tap Super",            description: "Shell · Open the launcher when Super is tapped" },
        { name: "workspaceNumber", label: "Hold Super",          description: "Shell · Show the workspace numbers while Super is held" },
        { name: "controls",       label: "Control centre",       description: "Shell · Open the control centre" },
        { name: "overview",       label: "Workspace overview",   description: "Shell · Open the workspace overview" },
        { name: "settings",       label: "Settings",             description: "Shell · Open settings" },
        { name: "appearance",     label: "Appearance",           description: "Shell · Open appearance" },
        { name: "palette",        label: "Palette",              description: "Shell · Open the palette" },
        { name: "stats",          label: "System statistics",    description: "Shell · Open system statistics" },
        { name: "session",        label: "Session menu",         description: "Session · Session menu" },
        { name: "lock",           label: "Lock the screen",      description: "Session · Lock the screen" },
        { name: "pet",            label: "Pet",                  description: "Shell · Open the pet" },
        { name: "games",          label: "Games",                description: "Shell · Open the games" },
        { name: "notes",          label: "Notes",                description: "Shell · Open the notes" },
        { name: "board",          label: "Task board",           description: "Shell · Open the task board" },
        { name: "keys",           label: "Keys",                 description: "Shell · Show every key" },
        { name: "cheatsheetWindow", label: "Keys in a window",   description: "Shell · Open the cheatsheet in a window" },
        { name: "zen",            label: "Zen",                  description: "Shell · Hide or show the bar" },
        { name: "widgets",        label: "Hide the widgets",     description: "Shell · Hide or show the desktop widgets" },
        { name: "game",           label: "Game mode",            description: "Shell · Turn game mode on or off" },
        { name: "layout",         label: "Window layout",        description: "Windows · Cycle the layout" },
        { name: "packages",       label: "Packages",             description: "Shell · Open the packages" },
        { name: "machines",       label: "Virtual machines",     description: "Shell · Open the virtual machines" },
        { name: "servers",        label: "Development servers",  description: "Shell · Open the development servers" },
        { name: "screentime",     label: "Screen time",          description: "Shell · Open the screen time" },
        { name: "camera",         label: "Camera effects",       description: "Shell · Open the camera effects" },
        { name: "clipboard",      label: "Clipboard history",    description: "Shell · Open the clipboard history" },
        { name: "emoji",          label: "Emoji",                description: "Shell · Pick an emoji" },
        { name: "picker",         label: "Colour picker",        description: "Shell · Pick a colour off the screen" },
        { name: "capture",        label: "Capture",              description: "Shell · Open the capture surface" },
        { name: "captureRegion",  label: "Capture a region",     description: "Shell · Capture a region" },
        { name: "captureWindow",  label: "Capture a window",     description: "Shell · Capture a window" },
        { name: "captureScreen",  label: "Capture the screen",   description: "Shell · Capture the whole screen" },
        { name: "captureEdit",    label: "Capture and annotate", description: "Shell · Capture a region and annotate it" },
        { name: "captureText",    label: "Read a region",        description: "Shell · Read a region as text" },
        { name: "captureQr",      label: "Scan a QR code",       description: "Shell · Scan a QR code" },
        { name: "widgetsEdit", label: "Arrange the widgets", description: "Shell · Arrange the desktop widgets" },
        { name: "media", label: "Media panel", description: "Shell · Open the media panel" },
        { name: "connectivity", label: "Wi-Fi, Bluetooth and Sound", description: "Shell · Open Wi-Fi, Bluetooth and Sound" },
        { name: "dismissNotification", label: "Dismiss a notification", description: "Shell · Dismiss the notification" },
        { name: "osk",            label: "On-screen keyboard",   description: "Shell · Show or hide the on-screen keyboard" },
        { name: "record",         label: "Record the screen",    description: "Shell · Start or stop recording the screen" }
    ]

    readonly property var keys: SettingsService.keys

    // ── TABLE ───────────────────────────────────────────────────────────────
    //
    // Every bind with the profile's combination: the compositor's in config
    // order, then unbound shell shortcuts, then any other unbound keys the
    // profile names (Hyprland does not list unbound binds). Switches are left
    // out. The profile's value wins, so a row updates before the reload lands.
    readonly property var table: {
        const kept = root.keys ?? ({})
        const rows = []
        const seen = ({})
        const add = (description, bound) => {
            if (description === "" || seen[description])
                return
            seen[description] = true
            const own = kept[description]
            rows.push({
                description: description,
                combination: typeof own === "string" ? own : bound
            })
        }
        for (const bind of HyprlandService.binds) {
            if (!(bind.key || "").startsWith("switch:"))
                add(bind.description ?? "", HyprlandService.spell(bind))
        }
        for (const item of root.catalogue)
            add(item.description, "")
        for (const description in kept)
            add(description, "")
        return rows
    }

    readonly property var launchRoles: [
        {id: "browser", label: "Web browser", category: "WebBrowser",
         description: "Applications · Open the browser", automatic: "Use the system browser"},
        {id: "file_manager", label: "File manager", category: "FileManager",
         description: "Applications · Open the file manager", automatic: "Automatic selection"},
        {id: "terminal", label: "Terminal", category: "TerminalEmulator",
         description: "Applications · Open a terminal", automatic: "Automatic selection"}
    ]

    property var preferredApplications: ({})
    property var pendingApplications: null
    property bool applicationSaveFailed: false
    readonly property bool canChooseApplications:
        SettingsService.arrived && root.applicationPreferences.ready && !root.pendingApplications

    readonly property FileView applicationPreferences: FileView {
        property bool ready: false
        path: `${SettingsService.stateDirectory}/shortcut-apps.tsv`
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const values = ({})
            for (const line of text().split("\n")) {
                const [role, id] = line.split("\t")
                if (id && /^[a-zA-Z0-9][a-zA-Z0-9_.-]*$/.test(id)
                        && root.launchRoles.some(entry => entry.id === role))
                    values[role] = id
            }
            root.preferredApplications = values
            ready = true
        }
        onLoadFailed: error => {
            ready = error === FileViewError.FileNotFound
            root.applicationSaveFailed = !ready
            if (ready && !root.pendingApplications)
                root.preferredApplications = ({})
        }
        onSaved: {
            if (root.pendingApplications) {
                root.preferredApplications = root.pendingApplications
                root.pendingApplications = null
            }
            root.reloadApplicationBindings.restart()
        }
        onSaveFailed: error => {
            root.pendingApplications = null
            root.applicationSaveFailed = true
            console.warn("Could not save the shortcut applications:", error)
        }
    }

    // Defer a reload when a simultaneous key change is already reloading
    // Hyprland. The next reload must pick up the newer application file.
    readonly property Timer reloadApplicationBindings: Timer {
        interval: 120
        onTriggered: {
            if (root.reloader.running)
                restart()
            else
                root.reloader.running = true
        }
    }

    function applicationChoices(role: var): var {
        const options = [{id: "", label: Tr.t(role.automatic)}]
        const seen = new Map()
        const entries = DesktopEntries.applications.values
            .filter(entry => (entry.categories ?? []).includes(role.category))
            .map(entry => entry.id.replace(/\.desktop$/, ""))
            .filter(id => id !== "kitty-open" && !id.startsWith("webcatalog-")
                && !/^(?:chrome|chromium|msedge)-[a-p]{32}-/.test(id))
            .map(id => ({id: id, label: root.desktopAppName(id)}))
            .sort((a, b) => a.label.localeCompare(b.label))
        const preferred = root.preferredApplications[role.id] ?? ""
        for (const entry of entries) {
            const name = entry.label.toLowerCase()
            if (!seen.has(name)) {
                seen.set(name, options.length)
                options.push(entry)
            } else if (entry.id === preferred) {
                options[seen.get(name)] = entry
            }
        }
        if (preferred && !options.some(entry => entry.id === preferred))
            options.push({id: preferred, label: root.desktopAppName(preferred)})
        return options
    }

    function chooseApplication(roleId: string, desktopId: string): void {
        const role = root.launchRoles.find(entry => entry.id === roleId)
        if (!role || !root.canChooseApplications || (root.preferredApplications[roleId] ?? "") === desktopId)
            return
        if (desktopId && (!/^[a-zA-Z0-9][a-zA-Z0-9_.-]*$/.test(desktopId)
                || !root.applicationChoices(role).some(entry => entry.id === desktopId)))
            return
        const next = Object.assign({}, root.preferredApplications)
        if (desktopId)
            next[roleId] = desktopId
        else
            delete next[roleId]
        root.applicationSaveFailed = false
        root.pendingApplications = next
        const lines = root.launchRoles.filter(entry => next[entry.id])
            .map(entry => `${entry.id}\t${next[entry.id]}\n`)
        root.applicationPreferences.setText(lines.join(""))
    }

    readonly property string defaultBrowserCommand: 'gtk-launch "$(xdg-settings get default-web-browser)"'
    property string defaultBrowserDesktopId: ""

    readonly property FileView appBindingsFile: FileView {
        path: {
            const runtime = Quickshell.env("XDG_RUNTIME_DIR")
            const instance = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
            return runtime && instance ? `${runtime}/cajlatland-app-bindings-${instance}.tsv` : ""
        }
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }

    readonly property var appCommands: {
        const commands = Object.create(null)
        for (const line of appBindingsFile.text().split("\n")) {
            const separator = line.indexOf("\t")
            if (separator > 0)
                commands[line.slice(0, separator)] = line.slice(separator + 1)
        }
        return commands
    }

    onAppCommandsChanged: refreshLaunchApplications()

    function refreshLaunchApplications(): void {
        if (Object.values(root.appCommands).includes(root.defaultBrowserCommand))
            root.defaultBrowserLookup.running = true
    }

    readonly property Process defaultBrowserLookup: Process {
        command: ["xdg-settings", "get", "default-web-browser"]
        stdout: StdioCollector {
            onStreamFinished: root.defaultBrowserDesktopId = text.trim()
        }
    }

    function desktopAppName(desktopId: string): string {
        if (!desktopId)
            return ""
        const id = desktopId.replace(/\.desktop$/, "")
        if (id === "yandex-browser" || id === "ru.yandex.desktop.browser")
            return Tr.t("Yandex Browser")
        const names = {"org.gnome.Nautilus": "Nautilus", kitty: "Kitty", yazi: "Yazi"}
        return names[id] || DesktopEntries.byId(id)?.name || id
    }

    function applicationFor(description: string): string {
        const command = root.appCommands[description] ?? ""
        if (!command)
            return ""
        if (command === root.defaultBrowserCommand)
            return root.desktopAppName(root.defaultBrowserDesktopId) || Tr.t("Default browser")
        const desktop = command.match(/^gtk-launch\s+["']?([\w.-]+)["']?(?:\s|$)/)
        if (desktop)
            return root.desktopAppName(desktop[1])
        if (command === "kitty -1 yazi")
            return "Yazi"
        const executable = (command.match(/^([\w./-]+)(?:\s|$)/)?.[1] ?? "").split("/").pop()
        const names = {kitty: "Kitty", nautilus: "Nautilus", "pcmanfm-qt": "PCManFM-Qt",
                       pcmanfm: "PCManFM", dolphin: "Dolphin", nemo: "Nemo"}
        return names[executable] || DesktopEntries.byId(executable)?.name || command
    }

    // Inventory keeps each compositor record, including repeated descriptions,
    // aliases and bindings using physical keycodes.
    readonly property var liveRows: HyprlandService.binds.map(bind => {
        const description = bind.description ?? ""
        const parts = root.sheetParts(description)
        const combination = HyprlandService.spell(bind)
        const details = []
        if (bind.release)
            details.push(Tr.t("On key release"))
        if (bind.longPress)
            details.push(Tr.t("On hold"))
        if (bind.submap)
            details.push(bind.submap)
        const knownDispatcher = (bind.dispatcher ?? "").match(/^HL\.Dispatcher\(([^)]+)\)$/)
        let action = parts.action
        if (!action) {
            const dispatcher = knownDispatcher?.[1] ?? bind.dispatcher ?? ""
            action = dispatcher && !dispatcher.startsWith("function:") && dispatcher !== "__lua"
                ? dispatcher : "Unnamed binding"
        }
        return {
            description: description,
            action: action,
            application: root.applicationFor(description),
            category: parts.category,
            combination: combination,
            details: details.join(" · "),
            shell: parts.category === "Shell" || root.catalogue.some(item => item.description === description),
            readOnly: !description || !!bind.submap || !!bind.mouse || !!bind.catch_all
                || combination.includes("mouse") || combination.startsWith("switch:")
                || parts.category === "Switcher" || !combination
        }
    })

    readonly property var descriptionCounts: {
        const counts = Object.create(null)
        for (const row of root.liveRows)
            counts[row.description] = (counts[row.description] ?? 0) + 1
        return counts
    }

    readonly property var index: {
        const out = ({})
        for (const row of root.table)
            out[row.description] = row
        return out
    }

    // In `hl.bind` syntax. Empty when unbound or before the bind list is read.
    function current(description: string): string {
        return root.index[description]?.combination ?? ""
    }

    function prettyCombination(combination: string): string {
        const special = {
            "code:50": "Left Shift", "code:62": "Right Shift",
            "SHIFT + Shift_L": "Left Shift", "SHIFT + Shift_R": "Right Shift",
            "SUPER + SUPER_L": "Left Win", "SUPER + SUPER_R": "Right Win",
            "switch:on:Lid Switch": "Close the laptop lid", "switch:off:Lid Switch": "Open the laptop lid"
        }
        if (special[combination])
            return Tr.t(special[combination])
        const keyNames = { SUPER_L: "Left Win", SUPER_R: "Right Win",
                           Shift_L: "Left Shift", Shift_R: "Right Shift",
                           up: "↑", down: "↓", left: "←", right: "→",
                           Return: "Enter", TAB: "Tab", space: "Space", comma: ",", period: ".",
                           "mouse:272": "Left button", "mouse:273": "Right button",
                           mouse_up: "Wheel up", mouse_down: "Wheel down" }
        return combination.split(" + ").map(
            key => key === "SUPER" ? "Win" : keyNames[key] ? Tr.t(keyNames[key]) : key
        ).join(" + ")
    }

    // Some actions share one description or are dispatched by a separate service.
    function fixed(description: string): bool {
        return root.descriptionCounts[description] > 1
            || root.liveRows.some(row => row.description === description && row.readOnly)
    }

    // Hyprland accepts duplicate binds (both fire), so check beforehand.
    function clash(combination: string, exclude: string): string {
        const wanted = combination.toUpperCase()
        const other = root.liveRows.find(row => row.description !== exclude
            && row.combination !== "" && row.combination.toUpperCase() === wanted)
            ?? root.table.find(row => row.description !== exclude
                && row.combination !== "" && row.combination.toUpperCase() === wanted)
        if (!other)
            return ""
        const split = other.description.indexOf(" · ")
        return split < 0 ? other.description : other.description.slice(split + 3)
    }

    // Writes the whole table, since a profile built from defaults has no keys
    // stored yet. Refused until the bind list has been read.
    function rebind(description: string, combination: string): void {
        if (combination === "" || !root.index[description] || root.fixed(description)
                || HyprlandService.bindStatus !== "ready" || HyprlandService.binds.length === 0)
            return
        const next = Object.assign({}, root.keys)
        for (const row of root.table) {
            if ((root.descriptionCounts[row.description] ?? 0) <= 1
                    && !row.description.startsWith("Switcher · "))
                next[row.description] = row.combination
        }
        next[description] = combination
        SettingsService.set("keys", next)
    }

    // ── KEYS.TSV ────────────────────────────────────────────────────────────
    //
    // `description<TAB>combination` per line, since the Lua config cannot
    // parse JSON. Empty for a profile with no keys of its own.
    readonly property string keysHeader:
        "# The keys of the profile in use: a bind's description, a tab, and its\n"
        + "# combination, empty for none. Written by the shell from Settings → Keys\n"
        + "# and read by hypr/modules/keybinds.lua, so an edit here is overwritten.\n"

    function flat(text: string): string {
        return String(text).replace(/[\t\r\n]+/g, " ").trim()
    }

    readonly property string keysText: {
        const kept = root.keys ?? ({})
        const lines = []
        for (const description in kept) {
            if (typeof kept[description] === "string")
                lines.push(`${root.flat(description)}\t${root.flat(kept[description])}`)
        }
        return lines.length === 0 ? "" : root.keysHeader + lines.join("\n") + "\n"
    }

    onKeysTextChanged: root.writeKeys()

    // Only once both files are read and they differ, so a normal login
    // writes and reloads nothing.
    function writeKeys(): void {
        if (!SettingsService.arrived || !root.keysFile.known)
            return
        if (root.keysFile.says === root.keysText)
            return
        root.keysFile.says = root.keysText
        root.keysFile.setText(root.keysText)
    }

    readonly property FileView keysFile: FileView {
        property bool known: false
        property string says: ""

        path: `${SettingsService.stateDirectory}/keys.tsv`
        printErrors: false

        // Deferred: a save started from inside the load handler writes the
        // file but never emits `saved`, so Hyprland would not reload.
        onLoaded: {
            says = text()
            known = true
            Qt.callLater(root.writeKeys)
        }
        onLoadFailed: {
            says = ""
            known = true
            Qt.callLater(root.writeKeys)
        }
        onSaved: root.reloader.running = true
        onSaveFailed: error => console.warn("The keys could not be written:", error)
    }

    readonly property Process reloader: Process {
        command: ["hyprctl", "reload"]
        onExited: HyprlandService.loadBinds()
    }

    readonly property Connections settingsArrive: Connections {
        target: SettingsService

        function onArrivedChanged(): void {
            root.writeKeys()
            root.writeScratchpads()
        }
    }

    // ── SCRATCHPADS ─────────────────────────────────────────────────────────
    //
    // The scratchpads of Settings → Scratchpads (`overviewScratchpads`), one
    // line each for `hypr/modules/keybinds.lua`: name, combination, label and
    // command, tab-separated. A change writes the file and reloads Hyprland,
    // like the keys.
    readonly property string scratchpadsHeader:
        "# The scratchpads: name, combination, label, command. Written by the shell\n"
        + "# from Settings → Scratchpads and read by hypr/modules/keybinds.lua, so an\n"
        + "# edit here is overwritten.\n"

    // `Super+Ctrl+M` as `SUPER + CTRL + M`; "" for anything with no key in it.
    function spell(keys: string): string {
        const aliases = ({ super: "SUPER", win: "SUPER", windows: "SUPER", meta: "SUPER",
                           ctrl: "CTRL", control: "CTRL", alt: "ALT", shift: "SHIFT" })
        const parts = String(keys ?? "").split("+").map(part => part.trim()).filter(part => part !== "")
        if (parts.length === 0)
            return ""
        const key = parts.pop()
        if (aliases[key.toLowerCase()] !== undefined)
            return ""
        return parts.map(part => aliases[part.toLowerCase()] ?? part.toUpperCase())
            .concat([key]).join(" + ")
    }

    readonly property string scratchpadsText: {
        const lines = []
        for (const pad of Array.from(SettingsService.overviewScratchpads ?? [])) {
            const name = root.flat(pad.name ?? "").replace(/[^A-Za-z0-9_-]/g, "")
            if (name === "")
                continue
            lines.push([name, root.spell(pad.keys), root.flat(pad.label ?? ""),
                        root.flat(pad.command ?? "")].join("\t"))
        }
        return lines.length === 0 ? "" : root.scratchpadsHeader + lines.join("\n") + "\n"
    }

    // Typing in a field changes the text with every letter, and each write
    // reloads Hyprland: wait for a pause.
    onScratchpadsTextChanged: root.scratchpadsSettle.restart()

    readonly property Timer scratchpadsSettle: Timer {
        interval: 900
        onTriggered: root.writeScratchpads()
    }

    function writeScratchpads(): void {
        if (!SettingsService.arrived || !root.scratchpadsFile.known)
            return
        if (root.scratchpadsFile.says === root.scratchpadsText)
            return
        root.scratchpadsFile.says = root.scratchpadsText
        root.scratchpadsFile.setText(root.scratchpadsText)
    }

    readonly property FileView scratchpadsFile: FileView {
        property bool known: false
        property string says: ""

        path: `${SettingsService.stateDirectory}/scratchpads.tsv`
        printErrors: false

        onLoaded: {
            says = text()
            known = true
            Qt.callLater(root.writeScratchpads)
        }
        onLoadFailed: {
            says = ""
            known = true
            Qt.callLater(root.writeScratchpads)
        }
        onSaved: root.reloader.running = true
        onSaveFailed: error => console.warn("The scratchpads could not be written:", error)
    }

    // ── KEY NAMES ───────────────────────────────────────────────────────────
    //
    // Qt key codes to xkb names, written out because xkb's punctuation names
    // (`comma`, `bracketleft`) cannot be derived. Modifiers map to "": they
    // are picked as chips, and one held on the way to the real key is ignored.
    readonly property var keyNames: ({
        [Qt.Key_Space]: "space",
        [Qt.Key_Tab]: "TAB",
        [Qt.Key_Return]: "Return",
        [Qt.Key_Enter]: "Return",
        [Qt.Key_Escape]: "Escape",
        [Qt.Key_Backspace]: "BackSpace",
        [Qt.Key_Delete]: "Delete",
        [Qt.Key_Insert]: "Insert",
        [Qt.Key_Home]: "Home",
        [Qt.Key_End]: "End",
        [Qt.Key_PageUp]: "Prior",
        [Qt.Key_PageDown]: "Next",
        [Qt.Key_Left]: "Left",
        [Qt.Key_Right]: "Right",
        [Qt.Key_Up]: "Up",
        [Qt.Key_Down]: "Down",
        [Qt.Key_Print]: "Print",
        [Qt.Key_Comma]: "comma",
        [Qt.Key_Period]: "period",
        [Qt.Key_Slash]: "slash",
        [Qt.Key_Backslash]: "backslash",
        [Qt.Key_Minus]: "minus",
        [Qt.Key_Equal]: "equal",
        [Qt.Key_Semicolon]: "semicolon",
        [Qt.Key_Apostrophe]: "apostrophe",
        [Qt.Key_QuoteLeft]: "grave",
        [Qt.Key_BracketLeft]: "bracketleft",
        [Qt.Key_BracketRight]: "bracketright"
    })

    function keyName(code: int): string {
        if (code >= Qt.Key_A && code <= Qt.Key_Z)
            return String.fromCharCode(65 + code - Qt.Key_A)
        if (code >= Qt.Key_0 && code <= Qt.Key_9)
            return String.fromCharCode(48 + code - Qt.Key_0)
        if (code >= Qt.Key_F1 && code <= Qt.Key_F12)
            return `F${code - Qt.Key_F1 + 1}`
        return root.keyNames[code] ?? ""
    }

    // ── KEY SHEET ───────────────────────────────────────────────────────────
    //
    // The keys panel: everything bound right now, from `hyprctl binds`.
    // Binds sharing a category, modifiers and description up to a trailing
    // number or direction are folded into one row. Switches are left out.

    // Unlisted categories follow, in config order.
    readonly property var sheetOrder: ["Shell", "Applications", "Windows", "Workspaces",
                                       "Session", "Utilities", "Media"]

    readonly property var modifierCaps: [
        { bit: 64, cap: "Super" },
        { bit: 4,  cap: "Ctrl" },
        { bit: 8,  cap: "Alt" },
        { bit: 1,  cap: "Shift" }
    ]

    // Keycap labels where the xkb name will not do. Arrows come from the icon
    // font: the interface font lacks them and falls back to colour emoji.
    readonly property var keyCaps: ({
        left: "󰁍", right: "󰁔", up: "󰁝", down: "󰁅",
        TAB: "Tab", Return: "Enter", space: "Space", Escape: "Esc",
        comma: ",", period: ".", slash: "/", minus: "-", equal: "=",
        "mouse:272": "Left button", "mouse:273": "Right button",
        mouse_down: "Wheel down", mouse_up: "Wheel up",
        XF86AudioRaiseVolume: "Vol +", XF86AudioLowerVolume: "Vol −",
        XF86AudioMute: "Mute", XF86AudioMicMute: "Mic mute",
        XF86MonBrightnessUp: "Bright +", XF86MonBrightnessDown: "Bright −",
        XF86AudioPlay: "Play", XF86AudioNext: "Next", XF86AudioPrev: "Previous"
    })

    function capOf(key: string): string {
        if (root.keyCaps[key] !== undefined)
            return root.keyCaps[key]
        return key.startsWith("XF86") ? key.slice(4) : key
    }

    // cajlatland's own descriptions read `Category · Action`; what a user's
    // config adds usually reads `Category: Action`, or has no category. The
    // separator tells the two apart, and the second form is read as a
    // category too rather than piled under "Other".
    function sheetParts(text: string): var {
        const dot = text.indexOf(" · ")
        if (dot >= 0)
            return { category: text.slice(0, dot), action: text.slice(dot + 3), origin: "core" }
        const colon = text.indexOf(": ")
        if (colon > 0)
            return { category: text.slice(0, colon), action: text.slice(colon + 2), origin: "custom" }
        return { category: "Other", action: text, origin: "custom" }
    }

    // Every group, cajlatland's and the user's apart even when they share a
    // category's name.
    readonly property var sheetAll: {
        const groups = ({})
        const order = []
        for (const bind of HyprlandService.binds) {
            const key = bind.key || ""
            if (key === "" || key.startsWith("switch:"))
                continue
            const parts = root.sheetParts(bind.description ?? "")
            const category = parts.category
            const action = parts.action !== "" ? parts.action : key
            const slot = `${parts.origin}|${category}`

            // A trailing number or direction, which varies within a fold.
            const folded = action.match(/^(.*) (\d+|left|right|up|down)$/)
            const base = folded ? folded[1] : action
            const kind = !folded ? "" : (/^\d+$/.test(folded[2]) ? "digits" : "words")

            if (!groups[slot]) {
                groups[slot] = { name: category, origin: parts.origin, rows: [] }
                order.push(slot)
            }
            const rows = groups[slot].rows
            const same = kind === "" ? null : rows.find(row => row.base === base
                && row.kind === kind && row.modmask === bind.modmask)
            if (same) {
                same.keys.push(key)
                continue
            }
            rows.push({ base: base, action: action, kind: kind,
                        modmask: bind.modmask, keys: [key] })
        }

        const ranked = order.slice().sort((a, b) => {
            const ia = root.sheetOrder.indexOf(groups[a].name)
            const ib = root.sheetOrder.indexOf(groups[b].name)
            return (ia < 0 ? 99 + order.indexOf(a) : ia) - (ib < 0 ? 99 + order.indexOf(b) : ib)
        })

        return ranked.map(slot => ({
            name: groups[slot].name,
            origin: groups[slot].origin,
            rows: groups[slot].rows.map(row => {
                const caps = root.modifierCaps
                    .filter(modifier => row.modmask & modifier.bit)
                    .map(modifier => modifier.cap)
                const many = row.keys.length > 1
                if (many && row.kind === "digits")
                    caps.push(`${row.keys[0]}…${row.keys[row.keys.length - 1]}`)
                else
                    for (const key of row.keys)
                        caps.push(root.capOf(key))
                return { action: many ? row.base : row.action, caps: caps, keys: row.keys }
            })
        }))
    }

    // With keys of the user's own, the sheet is on two tabs, cajlatland's and
    // theirs; without, it is one list and there are no tabs.
    readonly property bool sheetTabbed: root.sheetAll.some(group => group.origin === "custom")
    property string sheetTab: "core"
    readonly property var sheet: root.sheetTabbed
        ? root.sheetAll.filter(group => group.origin === root.sheetTab) : root.sheetAll

    // Keys on each tab, for the tab labels.
    function tabCount(origin: string): int {
        return root.sheetAll.filter(group => group.origin === origin)
            .reduce((sum, group) => sum + group.rows.length, 0)
    }

    // The tabs, labelled with their counts.
    readonly property var sheetTabs: [
        { id: "core", label: `cajlatland · ${root.tabCount("core")}` },
        { id: "custom", label: `${Tr.t("Yours")} · ${root.tabCount("custom")}` }
    ]

    readonly property int sheetCount: root.sheet.reduce((sum, group) => sum + group.rows.length, 0)

    // What a search term can start with: the words of the action and its
    // group, the caps, and the xkb names behind them (Return for Enter, each
    // digit of a folded run).
    function sheetWords(group: var, row: var): var {
        const words = `${group.name} ${row.action} ${row.caps.join(" ")} ${row.keys.join(" ")}`
            .toLowerCase().split(/[^a-z0-9]+/)
        for (const key of row.keys)
            words.push(key.toLowerCase())
        return words.filter(word => word !== "")
    }

    // The groups that still have rows, keeping the rows every term of
    // `query` begins a word of. Terms split on spaces and on `+`.
    function sheetGroups(query: string): var {
        const terms = query.toLowerCase().split(/[\s+]+/).filter(term => term !== "")
        return root.sheet
            .map(group => ({
                name: group.name,
                rows: group.rows.filter(row => {
                    const words = root.sheetWords(group, row)
                    return terms.every(term => words.some(word => word.startsWith(term)))
                })
            }))
            .filter(group => group.rows.length > 0)
    }

    // The same as one list, headings between groups.
    function sheetFind(query: string): var {
        const out = []
        for (const group of root.sheetGroups(query)) {
            out.push({ heading: true, name: group.name })
            for (const row of group.rows)
                out.push({ heading: false, action: row.action, caps: row.caps })
        }
        return out
    }

    // Declared for the island: a field over a list that scrolls.
    readonly property int sheetWidth: 620
    readonly property int sheetHeight: 600
    readonly property int sheetFieldHeight: 36
    readonly property int sheetRowHeight: 36
    readonly property int sheetHeadingHeight: 32

    // ── RELOAD ──────────────────────────────────────────────────────────────

    // Touched from `shell.qml` so it exists from boot and can write the keys
    // of a profile switched to before settings is opened.
    Component.onCompleted: HyprlandService.loadBinds()

    // Every reload rebinds (this service, a profile switch, Reset).
    readonly property Connections reloads: Connections {
        target: Hyprland

        function onRawEvent(event): void {
            if (event.name === "configreloaded")
                root.settle.restart()
        }
    }

    // The bind list is stale immediately after a reload.
    readonly property Timer settle: Timer {
        interval: 400
        onTriggered: HyprlandService.loadBinds()
    }
}
