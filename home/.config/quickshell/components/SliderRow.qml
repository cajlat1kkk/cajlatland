// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S L I D E R   R O W                                                    │
// │   Graphite Studio capsule level slider                                   │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

import "../theme"

Item {
    id: root

    property string icon: ""
    property int value: 0
    property int from: 0
    property int to: 100
    property string unit: "%"
    property bool available: true
    property bool dimmed: false
    property bool expandable: false

    signal moved(int value)
    signal iconClicked()
    signal expandClicked()

    implicitHeight: 42

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusPill
        color: Theme.surfaceIn(QsWindow.window)
        border.color: slider.hovered ? Theme.borderStrong : Theme.borderIn(QsWindow.window)
        border.width: 1
        opacity: root.available ? 1 : 0.42

        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(parent.height, parent.width * slider.position)
            radius: Theme.radiusPill
            color: root.dimmed ? Theme.controlHover : Theme.accent
            opacity: root.dimmed ? 1 : 0.92

            Behavior on width {
                NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing }
            }
            Behavior on color { ColorAnimation { duration: Theme.durationFast } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            Text {
                text: root.icon
                font.family: Theme.fontMono
                font.pixelSize: 15
                color: root.dimmed ? Theme.mutedIn(QsWindow.window) : Theme.accentText

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.iconClicked()
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                text: `${root.value}${root.unit}`
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: root.dimmed ? Theme.mutedIn(QsWindow.window) : Theme.inkIn(QsWindow.window)
            }

            Text {
                visible: root.expandable
                text: "󰅂"
                font.family: Theme.fontMono
                font.pixelSize: 13
                color: more.containsMouse ? Theme.inkIn(QsWindow.window) : Theme.mutedIn(QsWindow.window)

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
            }
        }

        Slider {
            id: slider
            anchors.fill: parent
            anchors.rightMargin: root.expandable ? 32 : 0
            from: root.from
            to: root.to
            value: root.value
            enabled: root.available
            opacity: 0
            onMoved: root.moved(Math.round(slider.value))
        }

        MouseArea {
            id: more

            anchors.right: parent.right
            width: 32
            height: parent.height
            visible: root.expandable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expandClicked()
        }
    }
}
