// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   Q U I C K   T I L E                                                    │
// │   Graphite Studio control centre toggle tile                             │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"
import "../services"

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string detail: ""
    property bool active: false
    property bool available: true
    property bool expandable: false
    readonly property bool labelOpens: root.expandable

    signal toggled()
    signal expanded()

    radius: Theme.radiusMedium
    opacity: root.available ? 1 : 0.42

    color: mouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window)
    border.color: root.active ? Theme.accentBorder : Theme.borderIn(QsWindow.window)
    border.width: 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    RowLayout {
        z: 1
        anchors.fill: parent
        anchors.margins: 12
        spacing: 11

        Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusPill
            color: root.active ? Theme.accent : Theme.controlBg

            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

            MouseArea {
                anchors.fill: parent
                enabled: root.available && root.labelOpens
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggled()
            }

            Text {
                anchors.centerIn: parent
                text: root.icon
                font.family: Theme.fontMono
                font.pixelSize: 16
                color: root.active ? Theme.accentText : Theme.mutedIn(QsWindow.window)

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1
            Layout.rightMargin: root.expandable ? 16 : 0

            Text {
                Layout.fillWidth: true
                text: root.label
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: Theme.inkIn(QsWindow.window)
            }

            Text {
                Layout.fillWidth: true
                text: root.detail
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLabel
                color: root.active ? Theme.accent : Theme.mutedIn(QsWindow.window)

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.available
        cursorShape: Qt.PointingHandCursor
        onClicked: root.labelOpens ? root.expanded() : root.toggled()
    }

    Item {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 28
        visible: root.expandable

        Text {
            anchors.centerIn: parent
            text: "󰅂"
            font.family: Theme.fontMono
            font.pixelSize: 13
            color: chevron.containsMouse ? Theme.accent : Theme.mutedIn(QsWindow.window)

            Behavior on color { ColorAnimation { duration: Theme.durationFast } }
        }

        MouseArea {
            id: chevron
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded()
        }
    }
}
