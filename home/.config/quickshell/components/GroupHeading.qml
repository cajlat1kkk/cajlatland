// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   G R O U P   H E A D I N G                                              │
// │   Graphite Studio 11px uppercase section label (0.08em tracking)         │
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

    property bool opened: false

    readonly property string told:
        [root.note, root.hint].filter(text => text !== "").join(" ")

    Layout.fillWidth: true
    spacing: 5

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 7

        Text {
            text: root.title
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaps
            font.weight: Font.DemiBold
            font.letterSpacing: Theme.letterSpacingCaps
            font.capitalization: Font.AllUppercase
            color: Theme.dimIn(QsWindow.window)
        }

        LucideIcon {
            visible: root.told !== ""
            name: "about"
            size: 13
            color: root.opened ? Theme.accent : Theme.dimIn(QsWindow.window)
            opacity: root.opened || hintMouse.containsMouse ? 1 : 0.7

            Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

            MouseArea {
                id: hintMouse
                anchors.fill: parent
                anchors.margins: -5
                hoverEnabled: true
                cursorShape: Qt.WhatsThisCursor
                onClicked: root.opened = !root.opened
            }
        }

        Item { Layout.fillWidth: true }
    }

    Text {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 20
        Layout.bottomMargin: 2
        visible: root.note !== "" || (root.opened && root.hint !== "")
        text: root.opened ? root.told : root.note
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.mutedIn(QsWindow.window)
    }
}
