// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   D I V I D E R                                          │
// │   Hairline divider inside joined card groups                             │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell

import "../theme"

Rectangle {
    readonly property bool inSeparateCards:
        parent !== null && parent.parent !== null && parent.parent.joinedCard === false
    visible: parent !== null && parent.y > 0 && !inSeparateCards
    x: 16
    width: parent ? Math.max(0, parent.width - 32) : 0
    height: 1
    color: Theme.borderIn(QsWindow.window)
}
