// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   L A B E L                                              │
// │   Graphite Studio row label and secondary reading                        │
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

    property string label: ""
    property string reading: ""
    property bool alarm: false
    property bool locked: false
    property string reason: ""

    spacing: 2

    Text {
        Layout.fillWidth: true
        text: root.label
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeRegular
        font.weight: Font.Medium
        color: Theme.inkIn(QsWindow.window)
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.locked ? root.reason !== "" : root.reading !== ""
        spacing: 5

        Text {
            visible: root.locked
            text: "󰌾"
            font.family: Theme.fontMono
            font.pixelSize: 10
            color: Theme.dimIn(QsWindow.window)
        }

        Text {
            Layout.fillWidth: true
            text: root.locked ? root.reason : root.reading
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: root.alarm && !root.locked ? Theme.red : Theme.mutedIn(QsWindow.window)
        }
    }
}
