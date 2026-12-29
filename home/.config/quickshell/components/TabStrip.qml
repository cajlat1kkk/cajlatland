// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T A B   S T R I P                                                      │
// │   Graphite Studio pill tabs within a page                                │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"

Item {
    id: root

    property var tabs: []
    property string current: ""

    signal picked(string id)

    Layout.fillWidth: true
    implicitHeight: root.tabs.length > 1 ? 34 : 0
    visible: root.tabs.length > 1

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Repeater {
            model: root.tabs

            Rectangle {
                id: pill

                required property var modelData
                readonly property bool active: pill.modelData.id === root.current

                width: caption.implicitWidth + 26
                height: 30
                radius: Theme.radiusPill
                color: pill.active
                    ? (pillMouse.containsMouse ? Theme.accentHover : Theme.accent)
                    : (pillMouse.containsMouse ? Theme.hoverWash : Theme.surfaceIn(QsWindow.window))
                border.color: pill.active ? Theme.accent : Theme.borderIn(QsWindow.window)
                border.width: 1

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

                Text {
                    id: caption

                    anchors.centerIn: parent
                    text: pill.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: pill.active ? Font.DemiBold : Font.Medium
                    color: pill.active ? Theme.accentText : Theme.mutedIn(QsWindow.window)

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                }

                MouseArea {
                    id: pillMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(pill.modelData.id)
                }
            }
        }
    }
}
