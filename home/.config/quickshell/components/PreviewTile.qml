// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P R E V I E W   T I L E                                                │
// │   Graphite Studio preview card                                           │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"

Rectangle {
    id: root
    activeFocusOnTab: true
    scale: mouse.pressed && Theme.motion > 0 ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.Button
    Accessible.name: root.caption
    Accessible.onPressAction: root.picked()
    Keys.onReturnPressed: root.picked()
    Keys.onEnterPressed: root.picked()
    Keys.onSpacePressed: root.picked()

    property bool selected: false
    property string caption: ""
    property int stageHeight: 62

    default property alias stage: stage.data

    signal picked()

    readonly property alias hovered: mouse.containsMouse

    implicitWidth: 128
    implicitHeight: root.stageHeight + 36
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    radius: Theme.radiusMedium
    color: root.selected ? Theme.accentWash
        : (mouse.containsMouse ? Theme.hoverWash : Theme.surfaceNested)
    border.color: activeFocus ? Theme.accent
        : root.selected ? Theme.accent
        : (mouse.containsMouse ? Theme.borderStrong : Theme.borderSubtle)
    border.width: activeFocus || root.selected ? 1.5 : 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

    Item {
        id: stage

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 2
        height: root.stageHeight
        clip: true
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        text: root.caption
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.weight: root.selected ? Font.DemiBold : Font.Normal
        color: root.selected ? Theme.panelAccent : Theme.mutedIn(QsWindow.window)
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.picked()
    }
}
