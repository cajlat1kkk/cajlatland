// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S Y S T E M   S E C T I O N                                            │
// │   system · profiles, machine info and reset                              │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtCore
import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

import "../theme"
import "../services"
import "../components"

// Three parts: the profiles, with Reset under them (it resets only the active
// profile); updates and the files changed since the install; and this
// machine: language, hardware and the colophon.
SettingsSection {
    id: root

    property string backupStatus: ""
    property bool backupError: false

    function localFile(url: var): string {
        const text = String(url)
        return text.startsWith("file://") ? decodeURIComponent(text.slice(7)) : text
    }

    Process {
        id: backupProcess
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (data.ok) {
                        root.backupError = false
                        root.backupStatus = data.count !== undefined
                            ? Tr.t("Exported %1 files").arg(data.count)
                            : Tr.t("Restored %1 files").arg(data.restored ?? 0)
                    } else {
                        root.backupError = true
                        root.backupStatus = data.error || Tr.t("Backup failed")
                    }
                } catch (err) {
                    root.backupError = true
                    root.backupStatus = Tr.t("Backup failed")
                }
            }
        }
    }

    FileDialog {
        id: backupExportDialog
        title: Tr.t("Export backup")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "tar.gz"
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: [Tr.t("Backup archives (*.tar.gz)")]
        onAccepted: {
            const path = root.localFile(backupExportDialog.selectedFile)
            if (!path)
                return
            root.backupStatus = ""
            backupProcess.command = [Quickshell.env("HOME") + "/.local/bin/cajlatland", "backup", "export", path]
            backupProcess.running = true
        }
    }

    FileDialog {
        id: backupImportDialog
        title: Tr.t("Restore backup")
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: [Tr.t("Backup archives (*.tar.gz)")]
        onAccepted: {
            const path = root.localFile(backupImportDialog.selectedFile)
            if (!path)
                return
            root.backupStatus = ""
            backupProcess.command = [Quickshell.env("HOME") + "/.local/bin/cajlatland", "backup", "import", path]
            backupProcess.running = true
        }
    }

    property string tab: "profiles"

    // `git describe`: a tag alone on a release, tag-commits-ghash between
    // releases, -dirty with edits. The release is the figure; the rest is
    // its note.
    function describe(text: string): var {
        const found = /^(v[^-]+)(?:-(\d+)-g([0-9a-f]+))?(-dirty)?$/.exec(text)
        if (!found)
            return { name: text, note: [] }
        const bits = []
        if (found[2])
            bits.push(`+${found[2]} · ${found[3]}`)
        if (found[4])
            bits.push(Tr.t("edited"))
        return { name: found[1], note: bits }
    }

    // What `setup` recorded, with the branch in front of the note.
    readonly property var release: {
        const found = root.describe(VersionService.version)
        return { name: found.name || "—",
                 note: [VersionService.branch].concat(found.note)
                     .filter(bit => bit !== "").join(" · ") }
    }

    // Where the update would leave that figure, written the same way. The
    // checkout's branch joins it when it is not the one the desk came from,
    // because the offer is then from somewhere else than the line above.
    readonly property string destination: {
        const found = root.describe(VersionService.target)
        const bits = [found.name].concat(found.note)
        if (VersionService.checkoutBranch !== "" && VersionService.branch !== ""
                && VersionService.checkoutBranch !== VersionService.branch)
            bits.push(VersionService.checkoutBranch)
        return bits.filter(bit => bit !== "").join(" · ")
    }

    // Whether there is a checkout to ask about at all: none recorded, or one
    // recorded and no longer there.
    readonly property bool checkout: VersionService.repo !== ""
        && !(VersionService.answered && !VersionService.available)

    // One line on the checkout: what it is doing, what it found, or nothing
    // at all when there is nothing to ask.
    readonly property string waiting: {
        if (!root.checkout)
            return ""
        if (VersionService.answered && VersionService.upstream === "")
            return Tr.t("No remote to compare with")
        if (VersionService.checking)
            return Tr.t("Checking…")
        if (VersionService.checkedAt <= 0)
            return Tr.t("Not checked yet")
        if (VersionService.offline)
            return Tr.t("The remote did not answer")
        if (VersionService.behind === 0)
            return `${Tr.t("Up to date")} · ${Tr.t("checked at")} `
                + Tr.date(new Date(VersionService.checkedAt),
                                SettingsService.clockFormat)
        if (VersionService.upstream === "GitHub Releases")
            return `GitHub Releases · ${VersionService.target}`
        // What it would become is the Update row's, below it.
        return `${VersionService.behind} `
            + Tr.t(VersionService.behind === 1 ? "commit waiting" : "commits waiting")
    }

    // One line on the changed files, or that there are none.
    readonly property string changes: {
        const bits = []
        const edited = VersionService.edited.length
        const deleted = VersionService.deleted.length
        if (edited > 0)
            bits.push(`${edited} ${Tr.t(edited === 1 ? "file edited" : "files edited")}`)
        if (deleted > 0)
            bits.push(`${deleted} ${Tr.t(deleted === 1 ? "file deleted" : "files deleted")}`)
        return bits.length > 0 ? bits.join(" · ") : Tr.t("Every file as installed")
    }

    // The edited files past the first few are behind "Show all".
    readonly property int shownEdits: 6
    property bool everyEdit: false

    // Deleted paths by the folder they were in, `{ folder, paths }`.
    readonly property var folders: {
        const by = {}
        for (const path of VersionService.deleted) {
            const cut = path.lastIndexOf("/")
            const folder = cut < 0 ? "" : path.slice(0, cut)
            if (!by[folder])
                by[folder] = []
            by[folder].push(path)
        }
        return Object.keys(by).sort().map(folder => ({ folder: folder, paths: by[folder] }))
    }

    function spell(seconds: int): string {
        const days = Math.floor(seconds / 86400)
        const hours = Math.floor((seconds % 86400) / 3600)
        const minutes = Math.floor((seconds % 3600) / 60)
        if (days > 0)
            return `${days}d ${hours}h`
        if (hours > 0)
            return `${hours}h ${minutes}m`
        return `${minutes}m`
    }

    // ── PROFILES ────────────────────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.tab === "profiles"
        spacing: root.spacing

        ProfilesPart {}

        SettingGroup {
            title: Tr.t("Reset")
            note: Tr.t("Only the profile in use. The others are left as they were.")
            hint: Tr.t("Reset returns every setting in this profile to its default, clears the compositor overrides and reloads Hyprland. Machine settings such as screens, name, picture and language are kept, and there is no undo.")

            SettingRow {
                label: Tr.t("Where the settings live")

                Text {
                    text: "~/.local/state/quickshell"
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeLabel
                    color: Theme.panelMuted
                }
            }

            SettingRow {
                label: Tr.t("Reset this profile")
                reading: Tr.t("Back to the defaults")

                PillButton {
                    text: Tr.t("Reset")
                    icon: "󰜉"
                    implicitWidth: 92
                    implicitHeight: 30
                    onClicked: {
                        SettingsService.reset()
                        CompositorService.restoreDefaults()
                    }
                }
            }
        }

        SettingGroup {
            title: Tr.t("Backup & restore")
            note: Tr.t("Save or restore your settings, profiles, notes, tasks, and switcher dictionary as a single archive.")

            SettingRow {
                label: Tr.t("Archive")
                reading: root.backupStatus || "~/.local/state/quickshell · switcher"

                Row {
                    spacing: 8

                    PillButton {
                        text: Tr.t("Export")
                        icon: "󰈇"
                        implicitHeight: 30
                        enabled: !backupProcess.running
                        onClicked: backupExportDialog.open()
                    }

                    PillButton {
                        text: Tr.t("Restore")
                        icon: "󰋺"
                        implicitHeight: 30
                        enabled: !backupProcess.running
                        onClicked: backupImportDialog.open()
                    }
                }
            }
        }
    }

    // ── THIS MACHINE ────────────────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.tab === "machine"
        spacing: root.spacing

        GridLayout {
            Layout.fillWidth: true
            columns: root.width > 650 ? 3 : 2
            columnSpacing: 14
            rowSpacing: 14
            Repeater {
                model: [
                    {label: Tr.t("Processor"), icon: "󰻠",
                     value: StatsService.cpuModel || Tr.t("Loading…"),
                     note: Tr.count(StatsService.cores.length, "%1 thread", "%1 threads"),
                     progress: -1},
                    {label: Tr.t("Memory"), icon: "󰍛",
                     value: StatsService.memoryTotal > 0 ? Tr.t("%1 GiB").arg((StatsService.memoryTotal / 1073741824).toFixed(1)) : Tr.t("Loading…"),
                     note: Tr.t("%1% in use").arg(Math.round(StatsService.memoryFraction * 100)),
                     progress: Math.max(0, Math.min(1, StatsService.memoryFraction))},
                    {label: "Cajlatland", icon: "󰣇", value: root.release.name, note: root.release.note, progress: -1},
                    {label: Tr.t("Uptime"), icon: "󰥔", value: StatsService.uptime > 0 ? root.spell(StatsService.uptime) : "—", note: Tr.t("Since last boot"), progress: -1}
                ]
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 176
                    radius: 12
                    color: Theme.cardBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                width: 26
                                height: 26
                                radius: 7
                                color: Qt.alpha(Theme.accent, 0.14)
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    color: Theme.accent
                                    font.family: Theme.fontMono
                                    font.pixelSize: 13
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.label
                                color: Theme.panelMuted
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                font.family: Theme.fontFamily
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            text: modelData.value
                            wrapMode: Text.WordWrap
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                            color: Theme.panelText
                        }

                        Rectangle {
                            visible: modelData.progress >= 0
                            Layout.fillWidth: true
                            height: 4
                            radius: 2
                            color: Theme.controlBg

                            Rectangle {
                                width: parent.width * Math.max(0, modelData.progress)
                                height: parent.height
                                radius: 2
                                color: Theme.accent
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.note
                            color: Theme.panelMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
        SettingGroup {
            title: Tr.t("Device specifications")
            SettingRow { label: Tr.t("Processor"); reading: StatsService.cpuModel || Tr.t("Loading…") }
            SettingRow { label: Tr.t("Memory"); reading: StatsService.memoryTotal > 0 ? Tr.t("%1 GiB").arg((StatsService.memoryTotal / 1073741824).toFixed(1)) : Tr.t("Loading…") }
            SettingRow { label: Tr.t("Cajlatland version"); reading: root.release.name }
            SettingRow { label: Tr.t("Update source"); reading: "github.com/cajlat1kkk/cajlatland" }
            SettingRow {
                label: Tr.t("Welcome tour")
                reading: Tr.t("Quick setup for language, look, and keybindings")

                PillButton {
                    text: Tr.t("Open")
                    icon: "󰋗"
                    implicitHeight: 30
                    onClicked: SettingsService.welcomeOpen = true
                }
            }
        }

        // Colophon: the palette board over the name in the signature face.
        Item {
            Layout.fillWidth: true
            Layout.topMargin: 12
            Layout.bottomMargin: 8
            implicitHeight: colophon.implicitHeight

            Column {
                id: colophon

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 2

                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 76
                    height: width
                    source: Qt.resolvedUrl("../theme/cajlatland_logo.png")
                    sourceClipRect: Qt.rect(240, 240, 560, 560)
                    mipmap: true
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: 6
                    text: "cajlatland"
                    font.family: Theme.fontSignature
                    font.pixelSize: 30
                    color: Theme.panelText
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Tr.t("A Hyprland shell, and the desk around it")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    color: Theme.panelMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: 4
                    text: "github.com/cajlat1kkk/cajlatland"
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeLabel
                    color: repoMouse.containsMouse ? Theme.accent : Theme.panelMuted
                    opacity: repoMouse.containsMouse ? 1 : 0.6

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                    MouseArea {
                        id: repoMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(
                            "https://github.com/cajlat1kkk/cajlatland")
                    }
                }
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        active: root.tab === "diagnostics"
        visible: active
        sourceComponent: Component { DiagnosticsSection {} }
    }

    // ── UPDATES ─────────────────────────────────────────────────────────────

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.tab === "updates"
        spacing: root.spacing

        // The remote is asked when the page opens, and only when the last
        // answer is old enough to be worth another.
        onVisibleChanged: {
            if (!visible)
                return
            VersionService.checkStale()
            VersionService.listFiles()
        }

        SettingGroup {
            title: Tr.t("What's new")
            SettingRow { label: Tr.t("Graphite Studio UI"); reading: Tr.t("Unified dark graphite palette, Lucide icons, pills and live theme preview.") }
            SettingRow { label: Tr.t("Rust core engine"); reading: Tr.t("Fast indexing, fuzzy search, content grep, thumbnails and live file watcher.") }
            SettingRow { label: Tr.t("Cajlatland Switcher"); reading: Tr.t("Context-LM & Lite engines, phrase rules, user dictionary and native QML window.") }
            SettingRow { label: Tr.t("One-click updates"); reading: Tr.t("Apply all repository changes and backups directly from Updates.") }
            SettingRow {
                label: Tr.t("Update source")
                reading: "cajlat1kkk / cajlatland · main"
                PillButton {
                    text: Tr.t("Repository")
                    horizontalPadding: 14
                    implicitHeight: 34
                    onClicked: Qt.openUrlExternally("https://github.com/cajlat1kkk/cajlatland")
                }
            }
        }

        SettingGroup {
            title: Tr.t("Updates")
            note: Tr.t("cajlatland itself, not the packages it runs.")
            hint: Tr.t("Update pulls the checkout cajlatland was installed from and runs the installer again in a terminal, where its questions and your password stay visible.")

            SettingRow {
                label: Tr.t("Check for updates")
                reading: root.waiting
                alarm: VersionService.offline
                locked: !root.checkout
                reason: Tr.t("No checkout to update from")

                PillButton {
                    text: VersionService.checking ? Tr.t("Checking…") : Tr.t("Check")
                    icon: "󰑐"
                    enabled: !VersionService.checking
                    implicitWidth: 112
                    implicitHeight: 30
                    onClicked: VersionService.check()
                }
            }

            // Only when there is something to install: with nothing waiting
            // the row is an offer to do nothing. Locked when the pull would
            // refuse, rather than a button that is known to fail.
            SettingRow {
                visible: VersionService.behind > 0
                label: Tr.t("Update")
                reading: `${Tr.t("To")} ${root.destination}`
                locked: VersionService.ahead > 0
                reason: Tr.t("Commits of your own are not on the remote")

                Row {
                    spacing: 8

                    PillButton {
                        text: Tr.t("Update")
                        icon: "󰚰"
                        implicitHeight: 30
                        onClicked: VersionService.update()
                    }

                    PillButton {
                        text: Tr.t("Update & apply all")
                        icon: "󰄬"
                        active: true
                        implicitHeight: 30
                        onClicked: VersionService.updateApplyAll()
                    }
                }
            }

            SettingRow {
                visible: root.checkout && (VersionService.behind > 0 || VersionService.unsynced || VersionService.pendingFilesCount > 0)
                label: Tr.t("Apply all changes")
                reading: Tr.t("Applies every file from the checkout and backs up local edits")

                PillButton {
                    text: Tr.t("Apply all changes")
                    icon: "󰄬"
                    active: true
                    implicitHeight: 30
                    onClicked: VersionService.behind > 0 && VersionService.ahead === 0
                        ? VersionService.updateApplyAll()
                        : VersionService.syncApplyAll()
                }
            }

            // The commits the update would bring, newest first.
            SettingBlock {
                visible: VersionService.commits.length > 0

                Text {
                    text: Tr.t("WHAT IS WAITING")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6
                    color: Theme.panelMuted
                }

                Repeater {
                    model: VersionService.commits

                    RowLayout {
                        id: entry

                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: entry.modelData.hash
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.accent
                        }

                        Text {
                            Layout.fillWidth: true
                            text: entry.modelData.subject
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.panelText
                        }
                    }
                }

                Text {
                    visible: VersionService.upstream !== "GitHub Releases" && VersionService.behind > VersionService.commits.length
                    text: `+${VersionService.behind - VersionService.commits.length} `
                        + Tr.t("more")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.panelMuted
                }
            }
        }

        // The installed files changed here, each with its way back. Deleted
        // files are gathered by folder: forty wallpapers are one line.
        SettingGroup {
            title: Tr.t("Changed files")
            note: Tr.t("cajlatland's own files, as you left them.")
            hint: Tr.t("Updates leave a file you deleted deleted, and a file you edited as you edited it, with any newer version beside it as .new. Restore puts cajlatland's version back; yours, if there was one, is kept in ~/.local/state/cajlatland/backups.")

            SettingRow {
                label: Tr.t("Changed files")
                reading: root.changes
                locked: !root.checkout
                reason: Tr.t("No checkout to restore from")

                PillButton {
                    visible: VersionService.pendingFilesCount > 0
                    text: Tr.t("Apply all")
                    icon: "󰄬"
                    active: true
                    enabled: !VersionService.changing
                    implicitHeight: 30
                    onClicked: VersionService.applyAllFiles()
                }
            }

            SettingBlock {
                visible: root.folders.length > 0

                Text {
                    text: Tr.t("DELETED")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6
                    color: Theme.panelMuted
                }

                Repeater {
                    model: ScriptModel {
                        values: root.folders
                        objectProp: "folder"
                    }

                    RowLayout {
                        id: folder

                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            text: folder.modelData.paths.length === 1
                                ? `~/${folder.modelData.paths[0]}` : `~/${folder.modelData.folder}/`
                            elide: Text.ElideMiddle
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.panelText
                        }

                        Text {
                            visible: folder.modelData.paths.length > 1
                            text: `${folder.modelData.paths.length} ${Tr.t("files")}`
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.panelMuted
                        }

                        PillButton {
                            text: Tr.t("Restore")
                            enabled: !VersionService.changing
                            implicitHeight: 26
                            onClicked: VersionService.changeFiles("restore", folder.modelData.paths)
                        }
                    }
                }
            }

            SettingBlock {
                visible: VersionService.edited.length > 0

                Text {
                    text: Tr.t("EDITED")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6
                    color: Theme.panelMuted
                }

                Repeater {
                    model: ScriptModel {
                        values: root.everyEdit ? VersionService.edited
                            : VersionService.edited.slice(0, root.shownEdits)
                        objectProp: "path"
                    }

                    RowLayout {
                        id: file

                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            Layout.fillWidth: true
                            text: `~/${file.modelData.path}`
                            elide: Text.ElideMiddle
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.panelText
                        }

                        Text {
                            visible: file.modelData.waiting
                            text: Tr.t("newer version waiting")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.accent
                        }

                        PillButton {
                            visible: file.modelData.waiting
                            text: Tr.t("Keep mine")
                            enabled: !VersionService.changing
                            implicitHeight: 26
                            onClicked: VersionService.changeFiles("keep", [file.modelData.path])
                        }

                        PillButton {
                            text: file.modelData.waiting ? Tr.t("Use the new one") : Tr.t("Reset")
                            active: file.modelData.waiting
                            enabled: !VersionService.changing
                            implicitHeight: 26
                            onClicked: VersionService.changeFiles("reset", [file.modelData.path])
                        }
                    }
                }

                Text {
                    visible: VersionService.edited.length > root.shownEdits
                    text: root.everyEdit ? Tr.t("Show fewer")
                        : `${Tr.t("Show all")} ${VersionService.edited.length}`
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: more.containsMouse ? Theme.accent : Theme.panelMuted

                    MouseArea {
                        id: more
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.everyEdit = !root.everyEdit
                    }
                }
            }
        }
    }
}
