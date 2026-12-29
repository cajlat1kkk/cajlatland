// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P I L L   B U T T O N                                                  │
// │   Graphite Studio capsule action button                                  │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell
import QtQuick.Layouts

import "../theme"

Rectangle {
    id: root
    activeFocusOnTab: true
    scale: mouse.pressed && Theme.motion > 0 ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.Button
    Accessible.name: root.text || root.icon
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    property string text: ""
    property string icon: ""
    property string lucideIcon: ""
    property bool active: false
    property bool destructive: false
    property int horizontalPadding: 14

    signal clicked()

    readonly property bool filled: root.active
    readonly property color foreground: root.filled
        ? Theme.accentText
        : (root.destructive ? Theme.red : Theme.inkIn(QsWindow.window))

    implicitHeight: 32
    implicitWidth: layout.implicitWidth + root.horizontalPadding * 2
    radius: Theme.radiusPill
    opacity: root.enabled ? 1 : 0.42

    color: root.filled
        ? (mouse.containsMouse ? Theme.accentHover : Theme.accent)
        : (mouse.containsMouse ? Theme.hoverWash : Theme.surfaceIn(QsWindow.window))
    border.color: activeFocus ? Theme.accent
        : root.filled ? (mouse.containsMouse ? Theme.accentHover : Theme.accent)
        : (root.destructive ? Qt.alpha(Theme.red, 0.35)
            : (mouse.containsMouse ? Theme.borderStrong : Theme.borderIn(QsWindow.window)))
    border.width: activeFocus ? 1.5 : 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    RowLayout {
        id: layout
        anchors.centerIn: parent
        spacing: 7

        LucideIcon {
            visible: root.lucideIcon !== ""
            name: root.lucideIcon
            size: 16
            color: root.filled ? Theme.accentText : (root.destructive ? Theme.red : Theme.mutedIn(QsWindow.window))
        }

        Text {
            visible: root.lucideIcon === "" && root.icon !== ""
            text: root.icon
            font.family: Theme.fontMono
            font.pixelSize: 13
            color: root.filled ? Theme.accentText : (root.destructive ? Theme.red : Theme.accent)
        }

        Text {
            visible: root.text !== ""
            text: root.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: root.filled ? Font.DemiBold : Font.Medium
            color: root.foreground
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
