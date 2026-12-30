// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   R O W                                                  │
// │   Windows 11 Fluent preference card row on Graphite Studio tokens        │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"

Item {
    id: root

    property string label: ""
    property string reading: ""
    property string icon: ""
    property bool alarm: false
    property bool locked: false
    property string reason: ""

    default property alias control: holder.data

    readonly property bool standaloneCard: parent !== null && parent.joinedCard === false

    Layout.fillWidth: true
    implicitHeight: Math.max(root.standaloneCard ? 58 : Theme.listRowHeight, body.implicitHeight + 22)
    opacity: root.locked ? 0.5 : 1

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    HoverHandler { id: rowHover }

    Rectangle {
        z: -1
        anchors.fill: parent
        visible: root.standaloneCard
        radius: 8
        color: rowHover.hovered && !root.locked
            ? Qt.tint(Theme.cardBg, Qt.rgba(1, 1, 1, Theme.lightPanels ? 0 : 0.025))
            : Theme.cardBg
        border.color: rowHover.hovered && !root.locked ? Theme.borderStrong : Theme.cardBorder
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    }

    SettingDivider {}

    RowLayout {
        id: body

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 14

        LucideIcon {
            visible: root.icon !== ""
            Layout.alignment: Qt.AlignVCenter
            name: root.icon
            size: 19
            color: Theme.panelMuted
        }

        SettingLabel {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            label: root.label
            reading: root.reading
            alarm: root.alarm
            locked: root.locked
            reason: root.reason
        }

        Item {
            id: holder
            readonly property string settingLabel: root.label

            Layout.alignment: Qt.AlignVCenter
            enabled: !root.locked
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
