// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T O G G L E   S W I T C H                                              │
// │   Graphite Studio pill toggle switch                                     │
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
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.parent?.settingLabel ?? ""
    Accessible.onPressAction: root.toggled(!root.checked)
    Keys.onReturnPressed: root.toggled(!root.checked)
    Keys.onEnterPressed: root.toggled(!root.checked)
    Keys.onSpacePressed: root.toggled(!root.checked)
    Accessible.checked: root.checked

    property bool checked: false

    signal toggled(bool checked)

    implicitWidth: 42
    implicitHeight: 24
    radius: Theme.radiusPill
    opacity: root.enabled ? 1 : 0.42

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    color: root.checked
        ? (switchMouse.containsMouse ? Theme.accentHover : Theme.accent)
        : (switchMouse.containsMouse ? Theme.controlHover : Theme.surfaceIn(QsWindow.window))
    border.color: activeFocus ? Theme.accent
        : root.checked ? Theme.accent : Theme.borderStrong
    border.width: activeFocus ? 1.5 : 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

    Rectangle {
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        width: root.height - 6
        height: width
        radius: Theme.radiusPill
        color: root.checked ? Theme.accentText : Theme.mutedIn(QsWindow.window)

        Behavior on x {
            NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing }
        }
        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    }

    MouseArea {
        id: switchMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggled(!root.checked)
    }
}
