// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   C A R D                                                                │
// │   Graphite Studio card surface (14px radius, subtle hairline)            │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell

import "../theme"

Rectangle {
    id: root

    default property alias content: inner.data
    property int padding: Theme.cardPadding
    property bool bare: false

    radius: Theme.radiusMedium
    color: root.bare ? "transparent" : Theme.surfaceIn(QsWindow.window)
    border.color: Theme.borderIn(QsWindow.window)
    border.width: root.bare ? 0 : 1

    Behavior on color { ColorAnimation { duration: Theme.paletteTransition } }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: root.padding
    }
}
