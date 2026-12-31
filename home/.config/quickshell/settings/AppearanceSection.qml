// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   A P P E A R A N C E   S E C T I O N                                    │
// │   appearance · palette, windows, fonts and motion                        │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Dialogs
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import QtQuick.Layouts

import "../theme"
import "../services"
import "../components"

// Wallpaper, terminal and file manager appearance, type and the shell's motion.
// What Hyprland does to windows is `WindowsSection`.
SettingsSection {
    id: root

    // The visible part; set by `SettingsPanel`.
    property string tab: ""

    signal panelRequested(string panel)

    readonly property string customSceneFolder:
        DesktopService.urlOf(SettingsService.stateDirectory + "/greeting-custom")

    Component.onCompleted: FontService.load()

    // The names `theme_manager.py` takes in `themeTargets`.
    readonly property var themeApplications: [
        { id: "terminal", label: "kitty" }, { id: "greeting", label: Tr.t("Terminal greeting") },
        { id: "btop", label: "btop" }, { id: "cava", label: "cava" },
        { id: "yazi", label: "yazi" }, { id: "nvim", label: "Neovim" },
        { id: "imv", label: "imv" }, { id: "gtk", label: "GTK" },
        { id: "qt", label: Tr.t("Qt and KDE") }, { id: "vesktop", label: "Vesktop" },
        { id: "spotify", label: "Spotify" }, { id: "vscodium", label: "VSCodium" },
        { id: "zen", label: "Zen" }, { id: "firefox", label: "Firefox" },
        { id: "telegram", label: "Telegram" }, { id: "zathura", label: "Zathura" },
        { id: "lazygit", label: "Lazygit" }, { id: "tmux", label: "tmux" },
        { id: "mpv", label: "mpv" }
    ]

    function themeTargetOn(id: string): bool {
        const targets = SettingsService.themeTargets
        return SettingsService.shapeOf(targets) !== "list" || targets.indexOf(id) >= 0
    }

    // Null stays for "all", so a program added later is on by default.
    function setThemeTarget(id: string, on: bool): void {
        const kept = root.themeApplications.map(app => app.id)
            .filter(name => name === id ? on : root.themeTargetOn(name))
        SettingsService.set("themeTargets", kept.length === root.themeApplications.length ? null : kept)
    }

    LookGallery { visible: root.tab === "looks" }

    // ── WALLPAPER ───────────────────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        visible: root.tab === "surfaces"

        SettingGroup {
            title: Tr.t("Desktop surfaces")
            note: Tr.t("Apply one style to the bar, widgets and dock.")
            SurfaceGallery {}

            SettingRow {
                label: Tr.t("Desktop effects")
                SegmentedControl {
                    current: SettingsService.deskEffect
                    options: [
                        { id: "off", label: Tr.t("Off") },
                        { id: "rain", label: Tr.t("Rain") },
                        { id: "snow", label: Tr.t("Snow") },
                        { id: "glow", label: Tr.t("Glow") },
                        { id: "parallax", label: Tr.t("Parallax") }
                    ]
                    onSelected: id => SettingsService.set("deskEffect", id)
                }
            }

            SettingRow {
                label: Tr.t("Follow the pointer on Liquid edges")
                ToggleSwitch {
                    checked: SettingsService.cursorGlint
                    onToggled: value => SettingsService.set("cursorGlint", value)
                }
            }

            SettingRow {
                label: Tr.t("Focus mode")
                reading: Tr.t("Hide widgets and the dock. Silence non-critical notifications.")
                ToggleSwitch {
                    checked: SettingsService.focusMode
                    onToggled: value => SettingsService.set("focusMode", value)
                }
            }
        }

        SettingGroup {
            title: Tr.t("Fine-tuning & surfaces")
            collapsible: true
            expanded: true

            SettingSlider {
                label: Tr.t("Corner radius")
                from: 6
                to: 32
                unit: " px"
                value: SettingsService.cornerSize
                onMoved: value => SettingsService.set("cornerSize", Math.round(value))
            }
            SettingSlider {
                label: Tr.t("Shadow intensity")
                from: 0
                to: 100
                unit: "%"
                value: SettingsService.shadowDepth
                onMoved: value => SettingsService.set("shadowDepth", Math.round(value))
            }
            SettingSlider {
                label: Tr.t("Liquid edge light")
                from: 0
                to: 100
                unit: "%"
                value: SettingsService.edgeLight
                onMoved: value => SettingsService.set("edgeLight", Math.round(value))
            }
            SettingSlider {
                label: Tr.t("Accent saturation")
                value: SettingsService.accentSaturation
                from: 0
                to: 150
                unit: "%"
                onMoved: value => SettingsService.set("accentSaturation", Math.round(value))
            }
            SettingRow {
                label: Tr.t("Settings palette")
                SegmentedControl {
                    options: [
                        { id: "adaptive", label: Tr.t("Adaptive") },
                        { id: "graphite", label: Tr.t("Graphite") },
                        { id: "light", label: Tr.t("Light") },
                        { id: "oled", label: "OLED" }
                    ]
                    current: SettingsService.panelFinish
                    onSelected: id => SettingsService.set("panelFinish", id)
                }
            }
            SettingSlider {
                label: Tr.t("Settings background opacity")
                value: SettingsService.settingsOpacity
                from: 80
                to: 100
                unit: "%"
                onMoved: value => SettingsService.set("settingsOpacity", Math.round(value))
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        visible: root.tab === "wallpaper"

        FileDialog {
            id: wallpaperDialog
            title: Tr.t("Add custom wallpaper")
            nameFilters: [Tr.t("Images") + " (*.png *.jpg *.jpeg *.webp *.PNG *.JPG *.JPEG *.WEBP)"]
            onAccepted: {
                importRow.reading = ""
                importer.command = ["python3", Quickshell.shellPath("scripts/import_wallpaper.py"), selectedFile.toString()]
                importer.running = true
            }
        }

        Process {
            id: importer
            stdout: StdioCollector {
                onStreamFinished: {
                    const path = text.replace(/\n$/, "")
                    if (path.length) {
                        WallpaperService.scan()
                        WallpaperService.apply(path)
                        importRow.reading = path.split("/").pop()
                    }
                }
            }
            stderr: StdioCollector {
                onStreamFinished: if (text.trim()) importRow.reading = text.trim()
            }
        }

        SettingGroup {
            title: Tr.t("Wallpaper")
            SettingRow {
                label: Tr.t("Wallpaper collection")
                reading: WallpaperService.chosen.split("/").pop()
                PillButton {
                    text: Tr.t("Choose wallpaper")
                    horizontalPadding: 14
                    implicitHeight: 30
                    onClicked: root.panelRequested("appearance")
                }
            }
            SettingRow {
                id: importRow
                label: Tr.t("Custom wallpaper")
                PillButton {
                    text: Tr.t("Add from file")
                    enabled: !importer.running
                    horizontalPadding: 14
                    implicitHeight: 30
                    onClicked: wallpaperDialog.open()
                }
            }
        }

        SettingGroup {
            title: Tr.t("Automatic day & night")
            note: Tr.t("Switch palette and optional wallpaper based on the time of day.")

            SettingRow {
                label: Tr.t("Day & night schedule")
                reading: `${String(SettingsService.dayStartHour).padStart(2, "0")}:00 – ${String(SettingsService.nightStartHour).padStart(2, "0")}:00`

                ToggleSwitch {
                    checked: SettingsService.autoDayNight
                    onToggled: checked => SettingsService.set("autoDayNight", checked)
                }
            }

            SettingTiles {
                visible: SettingsService.autoDayNight
                label: Tr.t("Day palette")

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: ThemeService.availableThemes

                        PillButton {
                            required property var modelData
                            text: modelData.id === "adaptive" ? Tr.t(modelData.name) : modelData.name
                            active: SettingsService.dayPalette === modelData.id
                            horizontalPadding: 12
                            onClicked: SettingsService.set("dayPalette", modelData.id)
                        }
                    }
                }
            }

            SettingTiles {
                visible: SettingsService.autoDayNight
                label: Tr.t("Night palette")

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: ThemeService.availableThemes

                        PillButton {
                            required property var modelData
                            text: modelData.id === "adaptive" ? Tr.t(modelData.name) : modelData.name
                            active: SettingsService.nightPalette === modelData.id
                            horizontalPadding: 12
                            onClicked: SettingsService.set("nightPalette", modelData.id)
                        }
                    }
                }
            }

            SettingSlider {
                visible: SettingsService.autoDayNight
                label: Tr.t("Day begins")
                value: SettingsService.dayStartHour
                from: 4
                to: 12
                stepSize: 1
                unit: ":00"
                onMoved: value => SettingsService.set("dayStartHour", Math.round(value))
            }

            SettingSlider {
                visible: SettingsService.autoDayNight
                label: Tr.t("Night begins")
                value: SettingsService.nightStartHour
                from: 16
                to: 23
                stepSize: 1
                unit: ":00"
                onMoved: value => SettingsService.set("nightStartHour", Math.round(value))
            }
        }

        // Each tile loops its awww transition in miniature.
        SettingGroup {
            title: Tr.t("Transition")
            note: Tr.t("How the next wallpaper arrives over the last one.")
            hint: Tr.t("Random picks one of the effects above each time a wallpaper is applied.")

            SettingTiles {
                label: Tr.t("Effect")

                Repeater {
                    model: WallpaperService.transitions

                    PreviewTile {
                        id: transitionTile

                        required property var modelData

                        stageHeight: 52
                        caption: Tr.t(transitionTile.modelData.label)
                        selected: SettingsService.wallpaperTransition === transitionTile.modelData.id
                        onPicked: SettingsService.set("wallpaperTransition", transitionTile.modelData.id)

                        WallpaperTransitionPreview {
                            anchors.centerIn: parent
                            effect: transitionTile.modelData.id
                        }
                    }
                }
            }
        }

        // What `theme_manager.py` writes when the palette changes. Left on,
        // each program gets a theme file in its own config folder.
        SettingGroup {
            title: Tr.t("Applications")
            note: Tr.t("The programs the palette is written to.")
            hint: Tr.t("Each program on this list gets a theme file in its own config folder when the palette changes. Turn one off to leave its files alone.")

            Repeater {
                model: root.themeApplications

                SettingRow {
                    id: applicationRow

                    required property var modelData

                    label: applicationRow.modelData.label

                    ToggleSwitch {
                        checked: root.themeTargetOn(applicationRow.modelData.id)
                        onToggled: checked => root.setThemeTarget(applicationRow.modelData.id, checked)
                    }
                }
            }
        }
    }

    // ── TERMINAL ────────────────────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        visible: root.tab === "terminal"

        SettingGroup {
            title: Tr.t("Look")
            note: Tr.t("What kitty's window is made of.")
            hint: Tr.t("Classic is solid black, Glass the accent-tinted ground over a blur of the wallpaper, and Liquid a clear frosted pane. Its typeface is the monospace one, under Type.")

            GroundRow {
                key: "terminalGround"
            }
        }

        // The tiles play the generated greeting scenes in the current palette.
        SettingGroup {
            title: Tr.t("Greeting")
            note: Tr.t("The scene shown beside Fastfetch when Kitty opens.")
            hint: Tr.t("Four pixel-art scenes, redrawn in the current palette whenever it changes. Random picks a new one on every run, and fa with a scene name (fa koi) plays that one.")

            SettingTiles {
                label: Tr.t("Scene")

                Repeater {
                    model: ThemeService.greetings

                    PreviewTile {
                        id: greetingTile

                        required property var modelData

                        stageHeight: 124
                        caption: Tr.t(greetingTile.modelData.label)
                        selected: SettingsService.greeting === greetingTile.modelData.id
                        onPicked: SettingsService.set("greeting", greetingTile.modelData.id)

                        GreetingPreview {
                            anchors.centerIn: parent
                            scene: greetingTile.modelData.id
                            version: ThemeService.greetingStamp
                        }
                    }
                }
            }

            SettingRow {
                id: greetingImportRow

                property string errorMessage: ""
                label: Tr.t("My scenes")
                reading: greetingImporter.running ? Tr.t("Importing scene…")
                    : errorMessage ? Tr.t(errorMessage) : Tr.t("GIF, PNG, JPEG and WebP, up to 25 MB")
                alarm: !greetingImporter.running && errorMessage !== ""

                PillButton {
                    text: Tr.t("Add from file…")
                    icon: "󰉋"
                    enabled: SettingsService.arrived && !greetingImporter.running
                    onClicked: greetingDialog.open()
                }
            }

            Repeater {
                model: FolderListModel {
                    id: customScenes

                    folder: root.customSceneFolder
                    nameFilters: ["*.gif"]
                    showDirs: false
                    showHidden: false
                    sortCaseSensitive: false
                }

                delegate: SettingRow {
                    id: customRow

                    required property string fileBaseName
                    required property url fileUrl
                    readonly property string scene: "custom:" + fileBaseName
                    readonly property bool selected: SettingsService.greeting === scene

                    label: fileBaseName

                    RowLayout {
                        spacing: 12

                        AnimatedImage {
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 46
                            fillMode: Image.PreserveAspectFit
                            source: customRow.fileUrl
                            sourceSize.width: 96
                            sourceSize.height: 92
                            cache: false
                            playing: visible && customRow.selected
                        }

                        PillButton {
                            text: customRow.selected ? Tr.t("Current scene") : Tr.t("Use scene")
                            active: customRow.selected
                            onClicked: SettingsService.set("greeting", customRow.scene)
                        }
                    }
                }
            }
        }
    }

    FileDialog {
        id: greetingDialog

        title: Tr.t("Choose a terminal scene")
        nameFilters: [Tr.t("Images") + " (*.gif *.png *.jpg *.jpeg *.webp *.GIF *.PNG *.JPG *.JPEG *.WEBP)"]
        onAccepted: {
            greetingImportRow.errorMessage = ""
            greetingImporter.command = [ThemeService.greetingScript, "import", selectedFile.toString()]
            greetingImporter.running = true
        }
    }

    Process {
        id: greetingImporter

        stdout: StdioCollector { id: greetingResult }
        stderr: StdioCollector { id: greetingError }
        onExited: code => {
            const scene = greetingResult.text.trim()
            if (code !== 0 || !scene.startsWith("custom:")) {
                greetingImportRow.errorMessage = greetingError.text.trim() || "Could not save the scene"
                return
            }
            SettingsService.set("greeting", scene)
            // On the first import the model may have had no directory to watch.
            if (customScenes.count === 0) {
                customScenes.folder = ""
                customScenes.folder = root.customSceneFolder
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        visible: root.tab === "file-manager"

        SettingGroup {
            title: Tr.t("File manager")
            note: Tr.t("Background and sidebar in Nautilus. Changes apply to open windows.")

            SurfaceGallery { files: true }

            SettingSlider {
                label: Tr.t("Background opacity")
                value: SettingsService.fileManagerOpacity
                from: 50
                to: 95
                unit: "%"
                locked: !Theme.seeThrough(SettingsService.fileManagerGround)
                reason: Tr.t("Classic uses an opaque background")
                onMoved: value => SettingsService.set("fileManagerOpacity", Math.round(value))
            }

            SettingRow {
                label: Tr.t("Shade the sidebar")
                reading: Tr.t("Make folders and drives easier to distinguish")

                ToggleSwitch {
                    checked: SettingsService.fileManagerSidebarShade
                    onToggled: value => SettingsService.set("fileManagerSidebarShade", value)
                }
            }
        }
    }

    // ── TYPE ────────────────────────────────────────────────────────────────
    //
    // Families come from fontconfig: Qt silently substitutes a family that is
    // not installed, so a typed name could look applied when it is not.

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        visible: root.tab === "type"

        SettingGroup {
            title: Tr.t("Interface")
            note: Tr.t("Everything Quickshell draws.")

            SettingRow {
                label: Tr.t("Interface density")
                SegmentedControl {
                    options: [
                        { id: "compact", label: Tr.t("Compact") },
                        { id: "default", label: Tr.t("Default") },
                        { id: "comfortable", label: Tr.t("Comfortable") }
                    ]
                    current: SettingsService.density
                    onSelected: id => SettingsService.set("density", id)
                }
            }

            SettingBlock {
                padding: 6

                FontPicker {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 132
                    families: FontService.sans
                    current: SettingsService.fontFamily
                    sample: Tr.t("The quick brown fox 0123")
                    onPicked: family => SettingsService.set("fontFamily", family)
                }
            }
        }

        SettingGroup {
            title: Tr.t("Monospace")
            note: Tr.t("The bar's glyphs and readings, and the terminal.")
            hint: Tr.t("kitty is given the same family, so the terminal and the shell always match. It must be a Nerd Font, or the bar's icons show as empty boxes.")

            SettingBlock {
                padding: 6

                FontPicker {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 132
                    families: FontService.mono
                    current: SettingsService.fontMono
                    sample: "il1 O0 {} => 0123"
                    warning: Tr.t("Icons need a Nerd Font patched family.")
                    onPicked: family => SettingsService.set("fontMono", family)
                }
            }
        }
    }

    // ── MOTION ──────────────────────────────────────────────────────────────
    //
    // The shell's own pace; the windows' animation is Hyprland's, on the
    // Windows page, and neither can use the other's curves.

    ColumnLayout {
        Layout.fillWidth: true
        spacing: root.spacing
        visible: root.tab === "motion"

        SettingGroup {
            title: Tr.t("Game mode")
            note: Tr.t("Everything still, for a game or a slow machine.")
            hint: Tr.t("Stops the shell's animations, the spectrum and the pet, makes the island, the dock and the widgets solid without shadows, and turns off Hyprland's animations, blur, shadow and glass. The settings below are kept and come back when it is turned off.")

            SettingRow {
                label: Tr.t("Game mode")
                reading: ShortcutService.current("Shell · Turn game mode on or off")

                ToggleSwitch {
                    checked: SettingsService.gameMode
                    onToggled: checked => SettingsService.set("gameMode", checked)
                }
            }
        }

        SettingGroup {
            title: Tr.t("The shell")
            note: Tr.t("The island, its panels, the chips — everything Qt draws.")

            // Named only when no preset matches, since the chosen tile
            // already says which it is.
            SettingTiles {
                label: Tr.t("Pace")
                reading: Theme.motionPresets.some(
                    row => row.scale === SettingsService.motionScale
                        && row.curve === SettingsService.motionCurve) ? "" : Tr.t("Custom")

                Repeater {
                    model: Theme.motionPresets

                    PreviewTile {
                        id: shellTile

                        required property var modelData

                        stageHeight: 52
                        caption: Tr.t(shellTile.modelData.label)
                        selected: SettingsService.motionScale === shellTile.modelData.scale
                            && SettingsService.motionCurve === shellTile.modelData.curve
                        onPicked: {
                            SettingsService.set("motionScale", shellTile.modelData.scale)
                            SettingsService.set("motionCurve", shellTile.modelData.curve)
                        }

                        IslandMotionPreview {
                            anchors.centerIn: parent
                            preset: shellTile.modelData
                        }
                    }
                }
            }
        }
    }
}
