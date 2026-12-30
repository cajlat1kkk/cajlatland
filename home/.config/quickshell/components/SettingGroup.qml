// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   G R O U P                                              │
// │   Windows 11 Fluent card stack (separate row cards with 5px gap)         │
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
    property bool joined: false
    property bool collapsible: false
    property bool expanded: true

    default property alias rows: list.data

    Layout.fillWidth: true
    spacing: 8

    GroupHeading {
        visible: root.title !== ""
        title: root.title
        note: root.note
        hint: root.hint
        collapsible: root.collapsible
        expanded: root.expanded
        onToggled: root.expanded = !root.expanded
    }

    Rectangle {
        Layout.fillWidth: true
        visible: !root.collapsible || root.expanded
        implicitHeight: visible ? list.implicitHeight : 0
        radius: 8
        color: root.joined && !root.bare ? Theme.cardBg : "transparent"
        border.color: Theme.cardBorder
        border.width: root.joined && !root.bare ? 1 : 0
        clip: root.joined && !root.bare

        ColumnLayout {
            id: list
            readonly property bool joinedCard: root.joined && !root.bare

            width: parent.width
            spacing: root.bare ? 12 : (root.joined ? 0 : 5)
        }
    }
}
