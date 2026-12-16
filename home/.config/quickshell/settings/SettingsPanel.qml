// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   P A N E L                                            │
// │   sections on the left, one page at a time on the right                  │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"
import "../services"
import "../components"

// Sidebar and page. `SettingsWindow` owns the window; this owns the sections.
//
// Settings are filed by what they change, not by how they are applied, so the
// window rounding is under Appearance rather than on a compositor page. The
// sidebar is grouped into categories and a long section is split into parts
// (`TabStrip`): two levels of navigation, no more.
//
// Where an option is a shape, the control is a live miniature built from the
// real components (`PreviewTile`), so it follows the palette and cannot go
// stale the way a screenshot would.
Item {
    id: root

    signal closed()
    signal panelRequested(string panel)

    readonly property int gap: 12

    // ── THE GROUPS ──────────────────────────────────────────────────────────

    readonly property var categories: [
        { id: "shell",   label: Tr.t("THE SHELL") },
        { id: "desk",    label: Tr.t("THE DESK") },
        { id: "session", label: Tr.t("THE SESSION") }
    ]

    // ── THE SECTIONS ────────────────────────────────────────────────────────
    //
    // One row per page. `keywords` are extra search terms beyond the label.
    readonly property var sections: [
        { id: "bar", category: "shell", icon: "󰧨", label: Tr.t("Bar"),
          blurb: Tr.t("How the top bar is drawn, what it carries and its workspaces."),
          tabs: [{ id: "style", label: Tr.t("Style") },
                 { id: "layout", label: Tr.t("Layout") },
                 { id: "workspaces", label: Tr.t("Workspaces") }],
          keywords: "bar style grouped spread one capsule bezel frame rounded corners screen sides capsules wallpaper every screen monitors height margin scale ground glass classic liquid shadow layout left right split drag catalogue chip icon ring figure hover shape modules media claude battery timer volume brightness network wifi speed download upload traffic bluetooth weather stats cpu updates pet capture record screenshot buttons workspaces strip dots bars rings numbers roman kanji greek apps icons shown available shared per screen",
          page: barPage },

        { id: "island", category: "shell", icon: "󰌢", label: Tr.t("Island"),
          blurb: Tr.t("The island at rest, what runs beside the time, and notifications."),
          tabs: [{ id: "island", label: Tr.t("The island") },
                 { id: "notifications", label: Tr.t("Notifications") }],
          keywords: "island notch floating glance hover clock time date seconds format beside running activities privacy microphone camera recording virtual machines workspace notification notifications toast do not disturb silence timeout history clear",
          page: islandPage },

        { id: "controls", category: "shell", icon: "󰕰", label: Tr.t("Control Centre"),
          blurb: Tr.t("What the island opens onto when you click it."),
          tabs: [],
          keywords: "controls control centre center panel doors buttons row pet games notes board tasks kanban stats blocks grid toggles tiles arrange edit tray wifi bluetooth airplane microphone focus song music recognise shazam keep awake caffeine clock time",
          page: controlsPage },

        { id: "launcher", category: "shell", icon: "󰍉", label: Tr.t("Launcher"),
          blurb: Tr.t("Search, sigils and the clipboard history."),
          tabs: [{ id: "results", label: Tr.t("Results") },
                 { id: "sigils", label: Tr.t("Sigils") },
                 { id: "clipboard", label: Tr.t("Clipboard") }],
          keywords: "launcher search apps results fallback fallbacks web address url browser terminal command calculate run window timer note task board prefix sigil order recent frequency clipboard history copy paste images wipe lock",
          page: launcherPage },

        { id: "dock", category: "shell", icon: "󱂩", label: Tr.t("Dock"),
          blurb: Tr.t("The dock and the applications kept on it."),
          tabs: [],
          keywords: "dock apps applications launcher pinned kept favourite favorite running edge bottom left right align icon size magnify ground glass classic liquid background opacity shadow autohide taskbar menu windows close every screen monitors",
          page: dockPage },

        { id: "widgets", category: "shell", icon: "󰕮", label: Tr.t("Desktop"),
          blurb: Tr.t("What sits on the wallpaper, under the windows."),
          tabs: [],
          keywords: "widgets desktop wallpaper widget place drag size shape arrange edit tray face theme analogue modern sticker ground glass classic liquid background opacity shadow edges deck notes spectrum empty workspace",
          page: widgetsPage },

        { id: "modules", category: "shell", icon: "󰆧", label: Tr.t("Modules"),
          blurb: Tr.t("What the modules know, on the bar, the desktop and the panels."),
          tabs: [],
          keywords: "modules weather location place city github contributions username markets crypto bitcoin price currency exchange rate pet creature plush paper pixel egg species style lyrics lrclib song music media card cover shape round circle captures screenshots recordings photos file names suffix calendar events google outlook icloud ics ical link agenda khal notes note handwriting",
          page: modulesPage },

        { id: "appearance", category: "desk", icon: "󰏘", label: Tr.t("Appearance"),
          blurb: Tr.t("Wallpaper, terminal, fonts and the shell's motion."),
          tabs: [{ id: "surfaces", label: Tr.t("Desktop surfaces"),
                   terms: [Tr.t("Focus mode"), Tr.t("Corner radius"), Tr.t("Shadow intensity"),
                           Tr.t("Liquid edge light"), Tr.t("Settings palette"), Tr.t("Settings background opacity"), Tr.t("Graphite"), "OLED", Tr.t("Accent saturation")] },
                 { id: "looks", label: Tr.t("Style gallery") },
                 { id: "wallpaper", label: Tr.t("Wallpaper") },
                 { id: "terminal", label: Tr.t("Terminal") },
                 { id: "file-manager", label: Tr.t("File manager") },
                 { id: "type", label: Tr.t("Type"), terms: [Tr.t("Interface density")] },
                 { id: "motion", label: Tr.t("Motion") }],
          keywords: "density graphite oled focus mode corner radius плотность графит концентрация радиус appearance theme colour color palette wallpaper transition fade wipe wave circle random terminal kitty ground glass greeting fastfetch fa scene lava lamp critters koi invaders font family sans mono nerd icons typeface animation speed pace curve easing motion game mode performance file manager nautilus sidebar opacity проводник файлы прозрачность боковая панель apparence thème couleur fond d'écran police transparence gestionnaire fichiers erscheinungsbild farbe hintergrundbild schriftart transparenz dateimanager apariencia tema fondo pantalla fuente transparencia",
          page: appearancePage },

        { id: "windows", category: "desk", icon: "󰖯", label: Tr.t("Windows"),
          blurb: Tr.t("How Hyprland lays out, draws and animates windows."),
          tabs: [],
          keywords: "windows layout dwindle master scrolling rounding border gaps inner outer opacity inactive blur refraction glass hyprglass shadow animation preset hyprland",
          page: windowsPage },

        { id: "scratchpads", category: "desk", icon: "󰖲", label: Tr.t("Scratchpads"),
          blurb: Tr.t("Special workspaces with a name, a key, an icon and a command."),
          tabs: [],
          keywords: "scratchpad scratchpads special workspace named toggle key shortcut command script terminal app launch icon glyph",
          page: scratchpadsPage },

        { id: "monitors", category: "desk", icon: "󰍹", label: Tr.t("Displays"),
          blurb: Tr.t("Screen layout, modes and the laptop lid."),
          tabs: [{ id: "arrangement", label: Tr.t("Arrangement") },
                 { id: "screen", label: Tr.t("The screen") },
                 { id: "lid", label: Tr.t("The lid") }],
          keywords: "displays monitor screen resolution refresh scale rotate transform vrr mirror extend primary lid clamshell laptop close brightness dim darker below backlight floor",
          page: monitorsPage },

        { id: "input", category: "desk", icon: "󰍽", label: Tr.t("Input"),
          blurb: Tr.t("Keyboard, mouse and touchpad."),
          tabs: [{ id: "keyboard", label: Tr.t("Keyboard") },
                 { id: "mouse", label: Tr.t("Mouse") },
                 { id: "touchpad", label: Tr.t("Touchpad") }],
          keywords: "input keyboard layout repeat mouse sensitivity pointer cursor size colour color shake find gestures touchpad scrolling ввод клавиатура мышь тачпад жесты прокрутка entrée clavier souris pavé tactile gestes eingabe tastatur maus touchpad gesten entrada teclado ratón panel táctil gestos",
          page: inputPage },

        { id: "keys", category: "desk", icon: "󰌌", label: Tr.t("Keys"),
          blurb: Tr.t("Every keybinding, the shell's and Hyprland's."),
          tabs: [{ id: "all", label: Tr.t("All shortcuts") },
                 { id: "shell", label: Tr.t("The shell's own") },
                 { id: "compositor", label: Tr.t("Hyprland and system") },
                 { id: "applications", label: Tr.t("Default applications") }],
          keywords: "keys shortcut shortcuts binding hotkey super win клавиши бинды горячие сочетания раскладка touches raccourcis clavier tastenkürzel tasten teclas atajos",
          page: keysPage },

        { id: "session", category: "session", icon: "󰌾", label: Tr.t("Session"),
          blurb: Tr.t("Your account, the lock screen, face unlock and idle behaviour."),
          tabs: [{ id: "lock", label: Tr.t("Lock screen") },
                 { id: "face", label: Tr.t("Face unlock") },
                 { id: "idle", label: Tr.t("When you leave") }],
          keywords: "session lock blur password suspend security idle timeout sleep screen off dpms away never lock after avatar picture name account clock stacked inline flip face unlock howdy camera infrared enrol enroll scan faces recognise music song lyrics cover now playing сеанс блокировка пароль лицо caméra verrouillage bildschirmsperre bloqueo",
          page: sessionPage },

        { id: "datetime", category: "session", icon: "󰥔", label: Tr.t("Language & Date"),
          blurb: Tr.t("Language, time zone, date and clock format."),
          tabs: [{ id: "language", label: Tr.t("Language") },
                 { id: "datetime", label: Tr.t("Date & Time") }],
          keywords: "language locale system date time clock timezone 24-hour 12-hour format ntp язык дата время система часы секунды часовой пояс langue heure fuseau horaire sprache datum uhrzeit zeitzone idioma fecha hora zona horaria",
          page: datetimePage },

        { id: "system", category: "session", icon: "󰍛", label: Tr.t("System"),
          blurb: Tr.t("Profiles, updates, language and this machine."),
          tabs: [{ id: "profiles", label: Tr.t("Profiles") },
                 { id: "updates", label: Tr.t("Updates") },
                 { id: "diagnostics", label: Tr.t("Diagnostics") },
                 { id: "machine", label: Tr.t("This machine") }],
          keywords: "diagnostics doctor диагностика панель восстановление system about version update updates upgrade changelog commits cpu memory uptime reset defaults language french german spanish russian english profile profiles switch rename duplicate delete import export backup file json changed files edited deleted restore wallpapers .new config dotfiles keep mine système diagnostic mises à jour profils diagnose aktualisierungen systemdiagnose diagnósticos actualizaciones perfiles",
          page: systemPage },
        { id: "about", category: "session", icon: "󰋼", label: Tr.t("About us"),
          blurb: Tr.t("About the project and its author"), tabs: [],
          keywords: "author project profile github cajlat1kk cajlatland автор проект профиль à propos über uns acerca de", page: aboutPage }
    ]

    // ── THE GUIDE ───────────────────────────────────────────────────────────
    //
    // Where the help button takes each page, or one part of it, on the
    // documentation site. Keyed "section" or "section/part".
    readonly property string guide: "https://github.com/cajlat1kkk/cajlatland#readme"

    // ── NAVIGATION ──────────────────────────────────────────────────────────
    //
    // A history rather than a single id, so a page that links to another can
    // be left with the back button.
    property var trail: [{ section: "system", tab: "machine" }]
    property int cursor: 0

    readonly property string section: root.trail[root.cursor].section
    readonly property string tab: root.trail[root.cursor].tab

    readonly property var current:
        root.sections.find(entry => entry.id === root.section) ?? root.sections[0]

    function firstTab(id: string): string {
        const entry = root.sections.find(other => other.id === id)
        return entry && entry.tabs.length > 0 ? entry.tabs[0].id : ""
    }

    // The part each section was last left on.
    property var visited: ({})

    function go(id: string, wanted: string): void {
        const part = wanted !== undefined && wanted !== ""
            ? wanted : (root.visited[id] ?? root.firstTab(id))
        if (id === root.section && part === root.tab)
            return
        const path = root.trail.slice(0, root.cursor + 1)
        path.push({ section: id, tab: part })
        root.trail = path
        root.cursor = path.length - 1
        page.contentY = 0
    }

    function show(part: string): void {
        if (part === root.tab)
            return
        const kept = Object.assign({}, root.visited)
        kept[root.section] = part
        root.visited = kept
        const path = root.trail.slice()
        path[root.cursor] = { section: root.section, tab: part }
        root.trail = path
        page.contentY = 0
    }

    function back(): void {
        if (root.cursor > 0) {
            root.cursor--
            page.contentY = 0
        }
    }

    function forward(): void {
        if (root.cursor < root.trail.length - 1) {
            root.cursor++
            page.contentY = 0
        }
    }

    property string filter: ""

    function highlight(label: string): string {
        const term = root.filter.trim().toLowerCase()
        const at = label.toLowerCase().indexOf(term)
        const escape = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        if (!term || at < 0)
            return escape(label)
        return escape(label.slice(0, at)) + "<b><u>" + escape(label.slice(at, at + term.length))
            + "</u></b>" + escape(label.slice(at + term.length))
    }

    function tabMatches(tab: var, term: string): bool {
        return tab.label.toLowerCase().includes(term)
            || (tab.terms ?? []).some(word => word.toLowerCase().includes(term))
    }

    function openMatch(): void {
        const term = root.filter.trim().toLowerCase()
        if (!term || !root.shown.length)
            return
        const entry = root.shown.find(e => e.label.toLowerCase() === term)
            ?? root.shown.find(e => e.tabs.some(t => root.tabMatches(t, term)))
            ?? root.shown[0]
        const part = entry.tabs.find(t => root.tabMatches(t, term))
        root.go(entry.id, part?.id ?? "")
        search.clear()
        root.filter = ""
    }

    function matches(entry: var): bool {
        const term = root.filter.trim().toLowerCase()
        if (term === "")
            return true
        // Labels are translated; keywords are English, so both languages match.
        return entry.label.toLowerCase().includes(term)
            || entry.keywords.includes(term)
            || entry.blurb.toLowerCase().includes(term)
            || entry.tabs.some(t => root.tabMatches(t, term))
    }

    readonly property var shown: root.sections.filter(entry => root.matches(entry))

    // Section selection only changes the visibility of the existing tab rows.
    // Rebuilding the sidebar on navigation would reset its scroll position.
    readonly property var sidebar: {
        const rows = []
        for (const group of root.categories) {
            const members = root.shown.filter(entry => entry.category === group.id)
            if (members.length === 0)
                continue
            rows.push({ heading: true, label: group.label, id: `head:${group.id}` })
            for (const entry of members) {
                rows.push({heading: false, label: entry.label, icon: entry.icon,
                           id: entry.id, tab: "", child: false})
                for (const part of entry.tabs)
                    rows.push({heading: false, label: part.label, icon: "",
                               id: entry.id, tab: part.id, child: true})
            }
        }
        return rows
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 0

        // ── SIDEBAR ─────────────────────────────────────────────────────────

        Rectangle {
            Layout.preferredWidth: 296
            Layout.maximumWidth: 296
            Layout.fillWidth: false
            Layout.fillHeight: true
            radius: 0
            color: Qt.alpha(Theme.sidebarBg, Theme.settingsAlpha)

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 1
                color: Theme.cardBorder
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    Layout.leftMargin: 4
                    spacing: 10

                    Image {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        source: Qt.resolvedUrl("../theme/cajlatland_logo.png")
                        sourceClipRect: Qt.rect(240, 240, 560, 560)
                        mipmap: true
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Tr.t("Cajlatland Settings")
                        horizontalAlignment: Text.AlignLeft
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        color: Theme.panelText
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    Layout.bottomMargin: 4
                    implicitHeight: accountRow.implicitHeight + 20
                    radius: 12
                    color: Theme.cardBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    RowLayout {
                        id: accountRow
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 12

                        Rectangle {
                            width: 46
                            height: 46
                            radius: 23
                            color: Theme.controlBg
                            border.color: Qt.alpha(Theme.accent, 0.55)
                            border.width: 1.5
                            clip: true
                            Image {
                                anchors.fill: parent
                                anchors.margins: 2
                                source: AccountService.avatar
                                fillMode: Image.PreserveAspectCrop
                                visible: status === Image.Ready
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: AccountService.avatar === ""
                                text: (AccountService.name || "C").slice(0,1).toUpperCase()
                                font.pixelSize: 20
                                font.weight: Font.DemiBold
                                color: Theme.panelText
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                Layout.fillWidth: true
                                text: AccountService.name || Quickshell.env("USER")
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Theme.panelText
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: Tr.t("Local account")
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.panelMuted
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: Theme.radiusSmall
                    color: Theme.controlBg
                    border.color: search.activeFocus ? Theme.accent : Theme.cardBorder
                    border.width: 1

                    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "󰍉"
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            color: search.activeFocus ? Theme.panelAccent : Theme.panelMuted
                        }

                        TextInput {
                            id: search

                            Layout.fillWidth: true
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.panelText
                            selectByMouse: true
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentText
                            clip: true
                            focus: true

                            onTextEdited: root.filter = text
                            Keys.onReturnPressed: root.openMatch()
                            Keys.onEnterPressed: root.openMatch()

                            // Escape clears the field first, and closes the
                            // window only once it is empty.
                            Keys.onEscapePressed: event => {
                                if (search.text === "") {
                                    event.accepted = false
                                    return
                                }
                                search.text = ""
                                root.filter = ""
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                visible: search.text === ""
                                text: Tr.t("Search settings")
                                elide: Text.ElideRight
                                font: search.font
                                color: Theme.panelMuted
                            }
                        }

                        Text {
                            visible: search.text !== ""
                            text: "󰅖"
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            color: clearMouse.containsMouse ? Theme.panelText : Theme.panelMuted

                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    search.text = ""
                                    root.filter = ""
                                }
                            }
                        }
                    }
                }

                Flickable {
                    id: sidebarView
                    objectName: "settingsSidebar"

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: sidebarRows.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: sidebarRows

                        width: sidebarView.width
                        spacing: 1

                        Repeater {
                            model: root.sidebar
                            delegate: sidebarView.rowDelegate
                        }
                    }

                    readonly property Component rowDelegate: Item {
                        id: entry

                        required property var modelData

                        readonly property bool active:
                            !entry.modelData.heading
                            && entry.modelData.id === root.section
                            && (entry.modelData.tab === root.tab || !entry.modelData.child)

                        visible: !entry.modelData.child || entry.modelData.id === root.section
                            || root.filter !== ""
                        width: sidebarView.width
                        height: entry.modelData.heading ? 26 : (entry.modelData.child ? 36 : 48)

                        // Group heading; not clickable.
                        Text {
                            visible: entry.modelData.heading
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 3
                            text: entry.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0
                            color: Theme.panelMuted
                            opacity: 0.7
                        }

                        Rectangle {
                            visible: !entry.modelData.heading
                            anchors.fill: parent
                            radius: Theme.radiusSmall
                            color: entry.active ? Theme.controlHover : (entryMouse.containsMouse ? Theme.controlBg : "transparent")
                            border.color: entry.active ? Theme.cardBorder : "transparent"
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 18
                                radius: 2
                                color: Theme.accent
                                visible: entry.active && (!entry.modelData.child || entry.modelData.tab === root.tab)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: entry.modelData.child ? 38 : 14
                                anchors.rightMargin: 11
                                spacing: 11

                                Image {
                                    visible: !entry.modelData.child && !entry.modelData.heading
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    sourceSize: Qt.size(48, 48)
                                    source: visible ? Qt.resolvedUrl("../theme/icons/" + entry.modelData.id + ".svg") : ""
                                    scale: entryMouse.containsMouse ? 1.10 : 1
                                    Behavior on scale { NumberAnimation { duration: Theme.durationFast } }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.StyledText
                                    text: root.highlight(entry.modelData.label)
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: entry.active ? Font.DemiBold : Font.Normal
                                    color: Theme.panelText
                                }
                            }

                            MouseArea {
                                id: entryMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.go(entry.modelData.id, entry.modelData.tab)
                            }
                        }
                    }
                }
            }
        }

        // ── PAGE ────────────────────────────────────────────────────────────

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16
            Layout.margins: 18

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                IconButton {
                    icon: "󰅁"
                    iconSize: 13
                    opacity: root.cursor > 0 ? 1 : 0.3
                    onClicked: root.back()
                }

                IconButton {
                    icon: "󰅂"
                    iconSize: 13
                    opacity: root.cursor < root.trail.length - 1 ? 1 : 0.3
                    onClicked: root.forward()
                }

                Rectangle {
                    visible: !!(root.current.icon)
                    width: 34
                    height: 34
                    radius: 9
                    color: Qt.alpha(Theme.accent, 0.14)
                    border.color: Qt.alpha(Theme.accent, 0.28)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: root.current.icon ?? ""
                        font.family: Theme.fontMono
                        font.pixelSize: 17
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.current.label + (root.tab ? "  ›  " + (root.current.tabs.find(part => part.id === root.tab)?.label || "") : "")
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                        color: Theme.panelText
                        font.family: Theme.fontFamily
                        font.pixelSize: 21
                        font.weight: Font.DemiBold
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: (root.current.blurb ?? "") !== ""
                        text: root.current.blurb ?? ""
                        elide: Text.ElideRight
                        color: Theme.panelMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                // This page, or this part of it, on the documentation site.
                IconButton {
                    icon: "󰋗"
                    iconSize: 13
                    onClicked: Qt.openUrlExternally(root.guide)
                }

                IconButton {
                    icon: "󰅖"
                    iconSize: 13
                    onClicked: root.closed()
                }
            }

            // One scroll area for the whole page, hero and strip included;
            // sections never scroll on their own.
            Flickable {
                id: page

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: body.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: body

                    width: Math.min(1000, Math.max(0, page.width - 40))
                    x: (page.width - width) / 2
                    spacing: 24

                    Item { Layout.preferredHeight: 14 }

                    Loader {
                        id: pageLoader

                        Layout.fillWidth: true
                        sourceComponent: root.current.page

                        onLoaded: pageLoader.item.tab = Qt.binding(() => root.tab)

                        onSourceComponentChanged: pageFade.restart()

                        NumberAnimation {
                            id: pageFade
                            target: pageLoader
                            property: "opacity"
                            from: 0
                            to: 1
                            duration: Theme.durationFast
                            easing.type: Theme.easing
                        }
                    }
                }
            }
        }
    }

    Component { id: barPage;        BarSection {} }
    Component { id: islandPage;     IslandSection {} }
    // Widgets are arranged on the desktop itself, behind this window.
    Component { id: widgetsPage;    WidgetsSection {
        onArranging: root.closed() } }
    Component { id: modulesPage;    ModulesSection {} }
    // Open the control centre before closing, while this panel still exists
    // to emit the request.
    Component { id: controlsPage;   ControlsSection {
        onArranging: {
            root.panelRequested("controls")
            root.closed()
        } } }
    Component { id: dockPage;       DockSection {} }
    Component { id: launcherPage;   LauncherSection {} }
    Component { id: appearancePage; AppearanceSection {
        onPanelRequested: name => root.panelRequested(name) } }
    Component { id: windowsPage;    WindowsSection {} }
    Component { id: inputPage;      InputSection {} }
    Component { id: monitorsPage;   MonitorsSection {} }
    Component { id: scratchpadsPage; ScratchpadsSection {} }
    Component { id: keysPage;       KeysSection {} }
    Component { id: sessionPage;    SessionSection {} }
    Component { id: datetimePage;   DateTimeSection {
        onOpenInput: root.go("input", "keyboard") } }
    Component {
        id: aboutPage
        SettingsSection {
            property string tab: ""

            SettingGroup {
                Item {
                    Layout.fillWidth: true
                    implicitHeight: aboutHero.implicitHeight + 36

                    ColumnLayout {
                        id: aboutHero
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        RowLayout {
                            spacing: 14
                            Image {
                                Layout.preferredWidth: 60
                                Layout.preferredHeight: 60
                                source: Qt.resolvedUrl("../theme/cajlatland_logo.png")
                                sourceClipRect: Qt.rect(240, 240, 560, 560)
                                mipmap: true
                            }
                            ColumnLayout {
                                spacing: 2
                                Text {
                                    text: "cajlatland"
                                    font.family: Theme.fontSignature
                                    font.pixelSize: 30
                                    color: Theme.panelText
                                }
                                Text {
                                    text: Tr.t("A Hyprland shell, and the desk around it")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.panelMuted
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Tr.t("cajlatland is an open-source Hyprland configuration for Arch Linux. It brings together several projects in one desktop with an application dock, a control centre and editable keyboard shortcuts.")
                            wrapMode: Text.WordWrap
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeRegular
                            color: Theme.panelText
                        }
                    }
                }
            }

            SettingGroup {
                title: Tr.t("Configuration author")

                SettingRow {
                    label: "cajlat1kk"
                    reading: "github.com/cajlat1kkk/cajlatland"

                    Flow {
                        spacing: 8

                        PillButton {
                            text: "GitHub · @cajlat1kkk"
                            icon: "󰊤"
                            horizontalPadding: 12
                            onClicked: Qt.openUrlExternally("https://github.com/cajlat1kkk")
                        }
                        PillButton {
                            text: "VK · ilyshalaev"
                            horizontalPadding: 12
                            onClicked: Qt.openUrlExternally("https://vk.ru/ilyshalaev")
                        }
                        PillButton {
                            text: "Telegram · @IlyShalaev"
                            icon: "󰔁"
                            horizontalPadding: 12
                            onClicked: Qt.openUrlExternally("https://t.me/IlyShalaev")
                        }
                    }
                }
            }
        }
    }
    Component { id: systemPage;     SystemSection {} }
}
