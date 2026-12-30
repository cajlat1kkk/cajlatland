// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T A B   S T R I P                                                      │
// │   Windows 11 Fluent pivot tabs with bottom accent indicator              │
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
    implicitHeight: root.tabs.length > 1 ? flow.implicitHeight : 0
    visible: root.tabs.length > 1

    Flow {
        id: flow
        width: parent.width
        spacing: 6

        Repeater {
            model: root.tabs

            Rectangle {
                id: pill

                required property var modelData
                readonly property bool active: pill.modelData.id === root.current

                width: caption.implicitWidth + 28
                height: 34
                radius: 6
                color: pill.active
                    ? Theme.controlBg
                    : (pillMouse.containsMouse ? Theme.hoverWash : "transparent")
                border.color: pill.active ? Theme.cardBorder : "transparent"
                border.width: 1

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

                Text {
                    id: caption

                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: pill.active ? -1 : 0
                    text: pill.modelData.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: pill.active ? Font.DemiBold : Font.Medium
                    color: pill.active ? Theme.inkIn(QsWindow.window) : Theme.mutedIn(QsWindow.window)

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                }

                Rectangle {
                    visible: pill.active
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    width: 18
                    height: 3
                    radius: 2
                    color: Theme.accent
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
