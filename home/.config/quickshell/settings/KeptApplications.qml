// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   K E P T   A P P L I C A T I O N S                                      │
// │   pinned applications list · shared by dock and launcher                 │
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

// The kept (pinned) applications, one row each, and a row to add one, whose
// matches open under it as you type. Stored as the dock's pinned list, but
// the launcher also ranks them first, so the rows stay editable while the
// dock is off. Sits in a `SettingGroup`'s card.
ColumnLayout {
    id: root

    readonly property string term: search.text.trim().toLowerCase()

    // Every application the launcher indexes, minus those already kept.
    readonly property var offered: {
        if (root.term === "")
            return []
        const list = []
        for (const app of LauncherService.applications) {
            if (DockService.isPinned(app.id))
                continue
            const nameLower = String(app.name ?? "").toLowerCase()
            const kw = String(app.keywords ?? "").toLowerCase()
            if (!nameLower.includes(root.term)
                    && !kw.includes(root.term)
                    && LauncherService.fuzzyScore(nameLower, root.term, app.name) < 0)
                continue
            list.push(app)
        }
        return list
    }

    Layout.fillWidth: true
    spacing: 0

    SettingBlock {
        visible: DockService.pinnedCount === 0

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Tr.t("Nothing kept yet.")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.panelMuted
        }
    }

    Repeater {
        model: ScriptModel {
            values: DockService.pinned
        }

        Item {
            id: kept

            required property string modelData
            required property int index

            readonly property var entry: DockService.entryOf(kept.modelData)
            readonly property string picture: kept.entry && kept.entry.icon
                ? Theme.appIcon(kept.entry.icon) : ""

            Layout.fillWidth: true
            implicitHeight: 48

            SettingDivider {}

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 12

                Text {
                    Layout.preferredWidth: 14
                    text: `${kept.index + 1}`
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeLabel
                    color: Theme.panelDim
                }

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 8
                    color: Theme.controlBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        width: 20
                        height: 20
                        source: kept.picture
                        sourceSize: Qt.size(40, 40)
                        fillMode: Image.PreserveAspectFit
                        visible: kept.picture !== "" && status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: kept.picture === ""
                        text: "󰀻"
                        font.family: Theme.fontMono
                        font.pixelSize: 15
                        color: Theme.panelMuted
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: kept.entry ? kept.entry.name
                            : kept.modelData.replace(/\.desktop$/, "")
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.panelText
                    }

                    // An uninstalled entry keeps its place and says so.
                    Text {
                        Layout.fillWidth: true
                        text: kept.entry ? kept.modelData
                            : Tr.t("This application is no longer installed")
                        elide: Text.ElideRight
                        font.family: kept.entry ? Theme.fontMono : Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLabel
                        color: kept.entry ? Theme.panelMuted : Theme.yellow
                    }
                }

                IconButton {
                    Layout.alignment: Qt.AlignVCenter
                    icon: "󰅖"
                    iconSize: 12
                    onClicked: DockService.unpin(kept.modelData)
                }
            }
        }
    }

    // ── ADD ─────────────────────────────────────────────────────────────────

    SettingRow {
        label: Tr.t("Add an application")

        Rectangle {
            implicitWidth: 300
            implicitHeight: 36
            radius: Theme.radiusPill
            color: Theme.controlBg
            border.color: search.activeFocus ? Theme.accent : Theme.cardBorder
            border.width: 1

            Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                LucideIcon {
                    name: "search"
                    size: 15
                    color: search.activeFocus ? Theme.accent : Theme.panelDim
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

                    Keys.onEscapePressed: event => {
                        if (search.text === "") {
                            event.accepted = false
                            return
                        }
                        search.text = ""
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text === ""
                        text: Tr.t("Search applications")
                        font: search.font
                        color: Theme.panelMuted
                    }
                }
            }
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        Layout.bottomMargin: root.offered.length > 0 ? 6 : 0
        Layout.preferredHeight: Math.min(root.offered.length, 6) * 42
        visible: root.offered.length > 0
        clip: true
        model: ScriptModel {
            values: root.offered
        }
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: option

            required property var modelData

            readonly property string picture: option.modelData.icon
                ? Theme.appIcon(option.modelData.icon) : ""

            width: ListView.view.width
            height: 42
            radius: Theme.radiusPopover
            color: optionMouse.containsMouse ? Theme.panelHover : Qt.alpha(Theme.panelHover, 0)

            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 8
                    color: Theme.controlBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: option.picture
                        sourceSize: Qt.size(36, 36)
                        fillMode: Image.PreserveAspectFit
                        visible: option.picture !== "" && status === Image.Ready
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: option.picture === ""
                        text: "󰀻"
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: Theme.panelMuted
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: option.modelData.name
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.panelText
                }

                Rectangle {
                    visible: optionMouse.containsMouse
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    radius: Theme.radiusPill
                    color: Theme.accent

                    LucideIcon {
                        anchors.centerIn: parent
                        name: "plus"
                        size: 13
                        color: Theme.accentText
                    }
                }
            }

            MouseArea {
                id: optionMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: DockService.pin(option.modelData.id)
            }
        }
    }
}
