// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   L A U N C H E R   P A N E L                                            │
// │   launcher · apps, calculator, windows, timer, clipboard, emoji          │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

import "../../theme"
import "../../services"
import "../../components"

// Application launcher. The first character picks the mode: arithmetic, open
// windows, a countdown, the clipboard history, emoji, or the shell's own
// actions.
ColumnLayout {
    id: root

    // The query lives in the service: with `launcherFits` on, the panel's
    // height depends on it, and the island needs that before the panel exists.
    readonly property var results: LauncherService.results
    readonly property var mode: LauncherService.modeFor(LauncherService.query)

    // Emoji are a grid of glyphs; every other mode is a list of rows.
    readonly property bool grid: root.mode.id === "emoji"
    readonly property var view: root.grid ? emojiGrid : resultList

    // Loaded here rather than from the search, which runs inside a binding.
    onModeChanged: {
        if (root.mode.id === "emoji")
            EmojiService.load()
    }

    signal closed()
    // `>` lists panels as rows; picking one hands the island over.
    signal panelRequested(string panel)
    signal settingsRequested()

    spacing: LauncherService.gap

    // Created on open, so this is where the field takes focus; otherwise the
    // window is focusable but nothing inside receives keys.
    //
    // The window list and the application index are refreshed here too. The
    // index is otherwise built once, when `LauncherService` is first touched,
    // and would miss anything installed since. Refreshing on open is cheaper
    // than watching the XDG directories; the new list lands about 50 ms later.
    Component.onCompleted: {
        searchField.forceActiveFocus()
        HyprlandService.loadClients()
        LauncherService.refresh()
        EmojiService.fresh = false
        if (root.mode.id === "emoji")
            EmojiService.load()
    }

    // Cleared on the way out, not on the way in: the island is sized from the
    // query a frame before this panel is built, so clearing it on open would
    // size the island for the last search and then resize it.
    Component.onDestruction: {
        LauncherService.query = ""
        EmojiService.group = ""
    }

    // The list wraps around at both ends. The grid stops at its edges, since
    // a line wrapped to the other end would land in a different column.
    function move(delta: int): void {
        const count = root.results.length
        if (count === 0)
            return
        if (root.grid) {
            const next = emojiGrid.currentIndex + delta
            if (next < 0 || next >= count)
                return
            emojiGrid.currentIndex = next
            emojiGrid.positionViewAtIndex(next, GridView.Contain)
            return
        }
        resultList.currentIndex = (resultList.currentIndex + delta + count) % count
        resultList.positionViewAtIndex(resultList.currentIndex, ListView.Contain)
    }

    function kindColour(kind: string): color {
        switch (kind) {
        case "calculation":
        case "convert": return Theme.green
        case "action": return Theme.yellow
        case "timer":
        case "window":
        case "ssh": return Theme.blue
        default: return Theme.accent
        }
    }

    // Two kinds are not handed to the service. Panels and settings go up to
    // the island. A mode switches the field to that mode and keeps the
    // launcher open. Everything else the service runs, and the launcher closes.
    function run(entry: var): void {
        if (!entry)
            return
        if (entry.kind === "panel") {
            if (entry.panel === "")
                root.settingsRequested()
            else
                root.panelRequested(entry.panel)
            return
        }
        if (entry.kind === "mode") {
            LauncherService.query = entry.sigil
            searchField.forceActiveFocus()
            return
        }
        LauncherService.activate(entry)
        root.closed()
    }

    // Shift or Ctrl with Enter opens a copied image in imv instead of copying
    // it; on any other row it is a plain Enter.
    function confirm(entry: var, modifiers: int): void {
        if (entry && entry.kind === "clip" && entry.file
                && (modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
            Quickshell.execDetached(["imv", entry.file])
            root.closed()
            return
        }
        if (entry && entry.kind === "file" && entry.path
                && (modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
            Quickshell.execDetached(["nautilus", "--select", entry.path])
            root.closed()
            return
        }
        root.run(entry)
    }

    // Only clipboard entries can be forgotten: they are recorded without being
    // chosen, so a mistake needs a way out. The panel stays open, since
    // deleting usually means deleting several.
    function forgetSelected(): void {
        if (root.mode.id !== "clipboard")
            return
        const entry = root.results[root.view.currentIndex]
        if (entry)
            ClipboardService.forget(entry.id)
    }

    // ── FIELD ───────────────────────────────────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: Theme.radiusPill
        color: Theme.surfaceCard
        border.color: searchField.activeFocus ? Theme.accent : Theme.borderSubtle
        border.width: 1

        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            // Mode pill badge
            Rectangle {
                Layout.preferredHeight: 26
                Layout.preferredWidth: modeBadgeRow.implicitWidth + 16
                radius: Theme.radiusPill
                color: Theme.accentWash
                border.color: Theme.accentBorder
                border.width: 1

                Row {
                    id: modeBadgeRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.mode.icon
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: Theme.accent
                        Behavior on text { enabled: false }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.mode.prefix !== ""
                        text: root.mode.label
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaps
                        font.weight: Font.DemiBold
                        color: Theme.accent
                    }
                }
            }

            TextInput {
                id: searchField

                Layout.fillWidth: true
                text: LauncherService.query
                font.family: Theme.fontFamily
                font.pixelSize: 15
                color: Theme.textPrimary
                clip: true
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText

                onTextEdited: LauncherService.query = text
                Keys.onReturnPressed: event => root.confirm(root.results[root.view.currentIndex], event.modifiers)
                Keys.onEnterPressed: event => root.confirm(root.results[root.view.currentIndex], event.modifiers)
                Keys.onUpPressed: root.move(root.grid ? -LauncherService.emojiColumns : -1)
                Keys.onDownPressed: root.move(root.grid ? LauncherService.emojiColumns : 1)
                Keys.onLeftPressed: event => {
                    event.accepted = root.grid
                    if (root.grid)
                        root.move(-1)
                }
                Keys.onRightPressed: event => {
                    event.accepted = root.grid
                    if (root.grid)
                        root.move(1)
                }
                Keys.onTabPressed: {
                    if (root.mode.id === "emoji")
                        EmojiService.stepGroup(1)
                }
                Keys.onBacktabPressed: {
                    if (root.mode.id === "emoji")
                        EmojiService.stepGroup(-1)
                }
                Keys.onDeletePressed: event => {
                    if (event.modifiers & Qt.ShiftModifier) {
                        root.forgetSelected()
                        event.accepted = true
                    } else {
                        event.accepted = false
                    }
                }

                Connections {
                    target: LauncherService

                    function onQueryChanged(): void {
                        if (searchField.text !== LauncherService.query)
                            searchField.text = LauncherService.query
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Tr.t("Search…")
                    visible: searchField.text === ""
                    color: Theme.textDim
                    font: searchField.font
                }
            }

            Text {
                visible: root.mode.id === "emoji"
                text: EmojiService.toneMarks[EmojiService.tone]
                font.family: Theme.fontFamily
                font.pixelSize: 18

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: EmojiService.stepTone()
                }
            }

            Rectangle {
                visible: LauncherService.query !== ""
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: Theme.radiusPill
                color: clearQueryMouse.containsMouse ? Theme.hoverWash : "transparent"

                LucideIcon {
                    anchors.centerIn: parent
                    name: "x"
                    size: 14
                    color: Theme.textSecondary
                }

                MouseArea {
                    id: clearQueryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        LauncherService.query = ""
                        searchField.forceActiveFocus()
                    }
                }
            }
        }
    }

    // ── GROUPS ──────────────────────────────────────────────────────────────
    //
    // The emoji mode's nine groups and the recent picks, each marked by an
    // emoji and nothing else. Tab steps through them.
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: LauncherService.stripHeight
        visible: LauncherService.showsStrip
        spacing: 2

        Repeater {
            model: EmojiService.groups

            delegate: Rectangle {
                id: chip

                required property var modelData
                readonly property bool chosen: EmojiService.group === chip.modelData.id

                Layout.preferredWidth: LauncherService.stripHeight + 2
                Layout.preferredHeight: LauncherService.stripHeight
                radius: Theme.radiusSmall
                color: chip.chosen || chipMouse.containsMouse
                    ? Theme.surfaceHoverIn(QsWindow.window) : "transparent"

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                Text {
                    anchors.centerIn: parent
                    text: chip.modelData.mark
                    font.family: Theme.fontFamily
                    font.pixelSize: 16
                    opacity: chip.chosen ? 1 : 0.6
                }

                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        EmojiService.group = chip.modelData.id
                        searchField.forceActiveFocus()
                    }
                }
            }
        }

        Item { Layout.fillWidth: true }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.borderIn(QsWindow.window)
    }

    // Explicit empty state. In a sigil mode, usually only the sigil has been
    // typed so far.
    Text {
        Layout.fillWidth: true
        visible: root.results.length === 0 && LauncherService.query !== ""
        text: root.mode.empty
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.barMuted
    }

    // ── EMOJI ───────────────────────────────────────────────────────────────
    //
    // The glyphs alone, as many to a line as fit; the name is only searched.
    GridView {
        id: emojiGrid

        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.grid
        clip: true
        cellWidth: LauncherService.emojiCell
        cellHeight: LauncherService.emojiCell
        model: ScriptModel {
            values: root.grid ? root.results : []

            onValuesChanged: {
                emojiGrid.currentIndex = 0
                emojiGrid.positionViewAtBeginning()
            }
        }
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: 0

        delegate: Rectangle {
            id: cell

            required property var modelData
            required property int index

            readonly property bool selected: GridView.view.currentIndex === cell.index

            width: LauncherService.emojiCell
            height: LauncherService.emojiCell
            radius: Theme.radiusSmall
            color: cell.selected ? Theme.selectionFill : "transparent"

            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

            Text {
                anchors.centerIn: parent
                text: cell.modelData.glyph ?? ""
                font.family: Theme.fontFamily
                font.pixelSize: 28
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: cell.GridView.view.currentIndex = cell.index
                onClicked: root.run(cell.modelData)
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !root.grid

        ListView {
            id: resultList

            anchors.fill: parent
            anchors.rightMargin: letterStrip.visible ? letterStrip.width + 6 : 0
            clip: true
            spacing: LauncherService.rowSpacing
            model: ScriptModel {
                values: root.grid ? [] : root.results

                // Back to the top once the rows have landed, not when the list
                // changes: a row inserted above the selection would shift it.
                // Something is always selected, so Enter always runs a result.
                onValuesChanged: {
                    resultList.currentIndex = 0
                    resultList.positionViewAtBeginning()
                }
            }
            boundsBehavior: Flickable.StopAtBounds
            // The delegate paints the selection itself; no separate highlight.
            currentIndex: 0

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                readonly property bool selected: ListView.view.currentIndex === row.index

                width: ListView.view.width
                height: Theme.listRowHeight
                radius: Theme.radiusSmall
                color: row.selected ? Theme.accent
                    : (rowMouse.containsMouse ? Theme.hoverWash : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    spacing: 12

                    Item {
                        id: badge

                        readonly property bool isApp: row.modelData.kind === "app"
                        readonly property string iconSource: badge.isApp && row.modelData.icon
                            ? Theme.appIcon(row.modelData.icon) : ""
                        readonly property string picture: row.modelData.picture ?? ""
                        readonly property string glyph: row.modelData.glyph ?? ""

                        Layout.preferredWidth: Theme.avatarListSize
                        Layout.preferredHeight: Theme.avatarListSize
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: appIcon
                            anchors.fill: parent
                            source: badge.iconSource
                            visible: badge.iconSource !== "" && status === Image.Ready
                            sourceSize.width: 60
                            sourceSize.height: 60
                            asynchronous: true
                        }

                        ClippingRectangle {
                            anchors.fill: parent
                            visible: badge.picture !== "" && thumbnail.status === Image.Ready
                            radius: width * Theme.pictureCorner
                            color: Theme.surfaceNested

                            Image {
                                id: thumbnail

                                anchors.fill: parent
                                source: badge.picture
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 60
                                sourceSize.height: 60
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: badge.glyph !== ""
                            text: badge.glyph
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: !appIcon.visible && badge.picture === "" && badge.glyph === ""
                            radius: Theme.radiusPill
                            color: row.selected ? Qt.alpha(Theme.accentText, 0.14)
                                : Theme.avatarColor(row.modelData.name ?? row.modelData.kind)

                            Text {
                                anchors.centerIn: parent
                                text: badge.isApp ? "󰀻" : row.modelData.icon
                                font.family: Theme.fontMono
                                font.pixelSize: 14
                                color: row.selected ? Theme.accentText : Theme.textPrimary
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: row.modelData.kind === "calculation"
                                ? Theme.fontMono : Theme.fontFamily
                            font.pixelSize: Theme.fontSizeRegular
                            font.weight: row.selected || row.modelData.kind === "calculation"
                                ? Font.DemiBold : Font.Normal
                            color: row.selected ? Theme.accentText : Theme.textPrimary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.subtitle
                            textFormat: Text.PlainText
                            visible: row.modelData.subtitle !== ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            color: row.selected ? Qt.alpha(Theme.accentText, 0.78) : Theme.textSecondary
                        }
                    }

                    Row {
                        Layout.alignment: Qt.AlignVCenter
                        visible: row.modelData.kind === "clip"
                        spacing: 8

                        Text {
                            visible: Boolean(row.modelData.pinned) || row.selected
                            text: "󰐃"
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            color: row.selected ? Theme.accentText
                                : (row.modelData.pinned ? Theme.accent : Theme.barMuted)

                            MouseArea {
                                id: pinMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ClipboardService.pin(row.modelData.id)
                            }
                        }

                        Text {
                            visible: row.selected
                            text: "󰅖"
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            color: forgetMouse.containsMouse ? Theme.red : Theme.accentText

                            MouseArea {
                                id: forgetMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ClipboardService.forget(row.modelData.id)
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        visible: row.modelData.kind === "app"
                            && LauncherService.favourites.indexOf(row.modelData.id) >= 0
                        text: "󱂩"
                        font.family: Theme.fontMono
                        font.pixelSize: 12
                        color: row.selected ? Theme.accentText : Theme.textDim
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 22
                        visible: (row.modelData.sigil ?? "") !== ""
                        radius: Theme.radiusPill
                        color: row.selected ? Qt.alpha(Theme.accentText, 0.14) : Theme.surfaceNested
                        border.color: row.selected ? Qt.alpha(Theme.accentText, 0.25) : Theme.borderSubtle
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: row.modelData.sigil ?? ""
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            color: row.selected ? Theme.accentText : Theme.accent
                        }
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: row.ListView.view.currentIndex = row.index
                    onClicked: mouse => root.confirm(row.modelData, mouse.modifiers)
                }
            }
        }

        // The phone book's A–Z, with the letter of the lit row large in
        // the accent. A press jumps to the first application under it.
        Column {
            id: letterStrip

            readonly property string current: resultList.currentIndex >= 0
                && resultList.currentIndex < root.results.length
                ? LauncherService.letterOf(root.results[resultList.currentIndex].name) : ""
            readonly property real cell: LauncherService.letters.length > 0
                ? Math.min(Theme.fontSizeRegular + 4, height / LauncherService.letters.length) : 0

            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Theme.fontSizeRegular + 6
            visible: LauncherService.indexed && root.mode.id === "apps"

            Repeater {
                model: LauncherService.letters

                Text {
                    id: letter

                    required property var modelData
                    readonly property bool lit: letterStrip.current === letter.modelData.letter

                    width: letterStrip.width
                    height: letterStrip.cell
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: letter.modelData.letter
                    font.family: Theme.fontFamily
                    font.pixelSize: letter.lit ? Theme.fontSizeRegular + 2 : Theme.fontSizeLabel
                    font.weight: letter.lit ? Font.Bold : Font.Medium
                    color: letter.lit ? Theme.accent
                        : press.containsMouse ? Theme.text : Theme.barMuted

                    Behavior on font.pixelSize { NumberAnimation { duration: Theme.durationFast } }

                    MouseArea {
                        id: press

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            resultList.currentIndex = letter.modelData.index
                            resultList.positionViewAtIndex(letter.modelData.index, ListView.Beginning)
                        }
                    }
                }
            }
        }
    }
}
