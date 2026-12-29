// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   D O C K   M E N U                                                      │
// │   one application's windows · and what can be done to it                 │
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

// Right-click menu for a dock icon: the application's windows by title, with
// the focused one marked and each one's workspace, then the application's own
// actions.
//
// ── LAYOUT ──────────────────────────────────────────────────────────────────
//
// Drawn inside the dock's surface, not a new one: same-layer surfaces stack in
// creation order, so one created on demand would cover the dock and take its
// clicks. While it is open the dock's input region is the whole screen, so a
// click outside closes it.
//
// No keyboard focus, so no Escape: right-click, click outside, or choose an
// item.
//
// Fixed width: fitting the content would make the rows' width and the plate's
// depend on each other, and window titles need eliding anyway.
Item {
    id: root

    required property var item

    signal closed()
    signal minimizeRequested(string address)
    readonly property var focused: root.item.windows.find(w => w.front && !w.minimized)

    readonly property bool multiple: root.item.windows.length > 1

    // A window with no matching desktop entry: nothing to launch or pin, only
    // its windows.
    readonly property bool known: root.item.id !== ""

    // Application actions, below the windows.
    readonly property var actions: {
        const rows = []
        if (root.known) {
            rows.push({
                id: "launch",
                label: root.item.running ? Tr.t("New window") : Tr.t("Open"),
                warn: false
            })
            rows.push({
                id: "pin",
                label: root.item.pinned
                    ? Tr.t("Remove from the dock")
                    : Tr.t("Keep in the dock"),
                warn: false
            })
        }
        if (root.focused && DockService.showsRunning)
            rows.push({ id: "minimize", label: Tr.t("Minimize active window"), warn: false })
        if (root.item.running) {
            rows.push({
                id: "close",
                label: root.multiple ? Tr.t("Close all windows") : Tr.t("Close"),
                warn: true
            })
        }
        return rows
    }

    implicitWidth: Theme.dockMenuWidth
    implicitHeight: column.implicitHeight + 2 * Theme.dockMenuPadding
    width: implicitWidth
    height: implicitHeight

    // The dock's ground.
    Rectangle {
        id: ground

        anchors.fill: parent
        radius: Theme.radiusMedium
        color: Theme.groundOf(Theme.dockStyle)
        border.color: Theme.cardBorder
        border.width: 1

        GlassSheen {
            shape: ground
            style: Theme.dockStyle
            visible: Theme.dockGlass
        }
    }

    ColumnLayout {
        id: column

        anchors.fill: parent
        anchors.margins: Theme.dockMenuPadding
        spacing: 0

        GridView {
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(4, Math.ceil(count / 3)) * cellHeight : 0
            visible: root.item.utility === "folder"
            model: visible ? DockService.pinned : []
            cellWidth: Math.floor(width / 3)
            cellHeight: 72
            clip: true
            delegate: Rectangle {
                id: app
                required property string modelData
                readonly property var entry: DockService.entryOf(modelData)
                width: GridView.view.cellWidth
                height: 72
                radius: Theme.radiusSmall
                color: pointer.containsMouse ? Theme.veilHoverOf(Theme.dockStyle) : "transparent"
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 7
                    width: 36
                    height: 36
                    source: Theme.appIcon(app.entry?.icon || "application-x-executable")
                }
                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: app.entry?.name ?? app.modelData
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const id = app.modelData
                        DockService.activate(DockService.describe(id, "", DockService.groupFor(id)))
                        root.closed()
                    }
                }
            }
        }

        // ── WINDOWS ─────────────────────────────────────────────────────────

        Repeater {
            model: ScriptModel {
                values: root.item.windows
                objectProp: "address"
            }

            Rectangle {
                id: window

                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: Theme.dockMenuRow
                radius: Theme.radiusPopover
                color: window.modelData.front ? Theme.accentWash
                    : (windowMouse.containsMouse ? Theme.veilHoverOf(Theme.dockStyle) : Qt.alpha(Theme.veilHoverOf(Theme.dockStyle), 0))
                border.color: Theme.accentBorder
                border.width: window.modelData.front ? 1 : 0

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    // Marks the focused window; hyprctl's order carries no
                    // meaning.
                    Rectangle {
                        Layout.preferredWidth: Theme.dockDot
                        Layout.preferredHeight: Theme.dockDot
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.radiusPill
                        color: Theme.accent
                        opacity: window.modelData.front ? 1 : 0
                    }

                    Text {
                        Layout.fillWidth: true
                        text: window.modelData.title
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: window.modelData.front ? Font.DemiBold : Font.Normal
                        color: Theme.text
                    }

                    // The window's workspace, rendered as a right-side pill badge.
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: Math.max(20, wsText.implicitWidth + 10)
                        implicitHeight: 18
                        radius: Theme.radiusPill
                        color: window.modelData.front ? Theme.accent : Theme.controlBg
                        border.color: Theme.cardBorder
                        border.width: window.modelData.front ? 0 : 1

                        Text {
                            id: wsText
                            anchors.centerIn: parent
                            // A minimized window has no workspace to name.
                            text: window.modelData.minimized ? "󰖰" : `${window.modelData.workspace}`
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: window.modelData.front ? Theme.accentText : Theme.dockMuted
                        }
                    }
                }

                MouseArea {
                    id: windowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (window.modelData.minimized)
                            HyprlandService.restoreWindow(window.modelData.address)
                        else
                            HyprlandService.focusWindow(window.modelData.address)
                        root.closed()
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 5
            Layout.bottomMargin: 5
            visible: root.item.running && root.actions.length > 0
            color: Theme.hairline
        }

        // ── APPLICATION ─────────────────────────────────────────────────────

        Repeater {
            model: root.actions

            Rectangle {
                id: action

                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: Theme.dockMenuRow
                radius: Theme.radiusPopover
                color: actionMouse.containsMouse ? Theme.veilHoverOf(Theme.dockStyle) : Qt.alpha(Theme.veilHoverOf(Theme.dockStyle), 0)

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    // Aligned with the window titles, not the dots.
                    anchors.leftMargin: 16 + Theme.dockDot
                    text: action.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    // Closing cannot be undone, so it turns red on hover
                    // instead of asking for confirmation.
                    color: action.modelData.warn && actionMouse.containsMouse
                        ? Theme.red : Theme.text
                }

                MouseArea {
                    id: actionMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        switch (action.modelData.id) {
                        case "launch":
                            DockService.launch(root.item)
                            break
                        case "pin":
                            DockService.togglePin(root.item.id)
                            break
                        case "minimize":
                            if (root.focused)
                                root.minimizeRequested(root.focused.address)
                            break
                        case "close":
                            DockService.closeAll(root.item)
                            break
                        }
                        root.closed()
                    }
                }
            }
        }
    }
}
