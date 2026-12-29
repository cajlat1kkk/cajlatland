// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   I C O N   B U T T O N                                                  │
// │   Graphite Studio circular/pill icon button                              │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell

import "../theme"

Rectangle {
    id: root
    activeFocusOnTab: true
    scale: mouse.pressed && Theme.motion > 0 ? 0.95 : 1
    Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.Button
    Accessible.name: root.icon || root.lucideIcon
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    property string icon: ""
    property string lucideIcon: ""
    property int iconSize: 16
    property color iconColor: Theme.mutedIn(QsWindow.window)
    property bool active: false

    signal clicked()

    implicitWidth: 32
    implicitHeight: 32
    radius: Theme.radiusPill

    color: root.active ? Theme.accent
        : (mouse.containsMouse ? Theme.hoverWash : "transparent")
    border.color: activeFocus ? Theme.accent
        : root.active ? Theme.accent
        : (mouse.containsMouse ? Theme.borderIn(QsWindow.window) : "transparent")
    border.width: activeFocus ? 1.5 : 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

    LucideIcon {
        visible: root.lucideIcon !== ""
        anchors.centerIn: parent
        name: root.lucideIcon
        size: root.iconSize
        color: root.active ? Theme.accentText
            : (mouse.containsMouse ? Theme.inkIn(QsWindow.window) : root.iconColor)
    }

    Text {
        visible: root.lucideIcon === ""
        anchors.centerIn: parent
        text: root.icon
        font.family: Theme.fontMono
        font.pixelSize: root.iconSize
        color: root.active ? Theme.accentText
            : (mouse.containsMouse ? Theme.inkIn(QsWindow.window) : root.iconColor)

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
