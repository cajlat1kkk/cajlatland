// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   D I V I D E R                                          │
// │   Graphite Studio quiet hairline divider (rgba(255,255,255,0.06))        │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell

import "../theme"

Rectangle {
    visible: parent !== null && parent.y > 0
    x: 16
    width: parent ? Math.max(0, parent.width - 32) : 0
    height: 1
    color: Theme.borderIn(QsWindow.window)
}
