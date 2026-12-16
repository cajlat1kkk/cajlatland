// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   I C O N   B U T T O N                                                  │
// │   square icon action                                                     │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick

import Quickshell
import "../theme"

// Square icon button, transparent until hovered.
Rectangle {
    id: root
    activeFocusOnTab: true
    scale: mouse.pressed && Theme.motion > 0 ? 0.96 : 1
    Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.Button
    Accessible.name: root.icon
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    property string icon: ""
    property int iconSize: 13
    property color iconColor: Theme.inkIn(QsWindow.window)
    property bool active: false

    signal clicked()

    implicitWidth: 32
    implicitHeight: 28
    radius: Theme.radiusSmall

    color: root.active ? Theme.accent
        : (mouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Qt.alpha(Theme.surfaceHoverIn(QsWindow.window), 0))
    border.color: activeFocus ? Theme.inkIn(QsWindow.window) : root.active ? Theme.accent
        : (mouse.containsMouse ? Theme.borderIn(QsWindow.window) : Qt.alpha(Theme.borderIn(QsWindow.window), 0))
    border.width: activeFocus ? 2 : 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

    Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: Theme.fontMono
        font.pixelSize: root.iconSize
        color: root.active ? Theme.accentText
            : (mouse.containsMouse ? Theme.accent : root.iconColor)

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
