// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   G R O U P                                              │
// │   Graphite Studio card container (14px radius, subtle hairline)          │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"

ColumnLayout {
    id: root

    property string title: ""
    property string note: ""
    property string hint: ""
    property bool bare: false

    default property alias rows: list.data

    Layout.fillWidth: true
    spacing: 10

    GroupHeading {
        visible: root.title !== ""
        title: root.title
        note: root.note
        hint: root.hint
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: list.implicitHeight
        radius: Theme.radiusMedium
        color: root.bare ? "transparent" : Theme.cardBg
        border.color: Theme.cardBorder
        border.width: root.bare ? 0 : 1
        clip: !root.bare

        ColumnLayout {
            id: list

            width: parent.width
            spacing: root.bare ? 12 : 0
        }
    }
}
