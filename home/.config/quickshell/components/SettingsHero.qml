// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   H E R O                                              │
// │   settings page heading                                                  │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell
import QtQuick.Layouts

import "../theme"

// Settings page header: mark and name, left-aligned, a step larger than the
// group headings.
RowLayout {
    id: root

    property string icon: ""
    property string sectionId: ""
    property string title: ""

    spacing: 12

    Rectangle {
        Layout.preferredWidth: 34
        Layout.preferredHeight: 34
        radius: Theme.radiusPopover
        color: Theme.accentWash
        border.color: Theme.accentBorder
        border.width: 1

        LucideIcon {
            anchors.centerIn: parent
            visible: root.sectionId !== ""
            name: root.sectionId
            size: 18
            color: Theme.accent
        }

        Text {
            anchors.centerIn: parent
            visible: root.sectionId === ""
            text: root.icon
            font.family: Theme.fontMono
            font.pixelSize: 16
            color: Theme.accent
        }
    }

    Text {
        Layout.fillWidth: true
        text: root.title
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Font.DemiBold
        color: Theme.inkIn(QsWindow.window)
    }
}
