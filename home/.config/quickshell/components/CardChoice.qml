// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   C A R D   C H O I C E                                                  │
// │   one of several on a card · a mark on the one chosen                    │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell
import QtQuick.Layouts

import "../theme"

// One option of a list on a card — an output, an input — in the height of a
// row. The chosen one is marked in the accent; a click on another is `picked`.
Item {
    id: root

    property string text: ""
    property bool chosen: false

    signal picked()

    Layout.fillWidth: true
    Layout.preferredHeight: Theme.cardRow

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        radius: Theme.radiusPopover
        color: root.chosen ? Theme.accentWash : Theme.surfaceHoverIn(QsWindow.window)
        border.color: Theme.accentBorder
        border.width: root.chosen ? 1 : 0
        opacity: root.chosen || mouse.containsMouse ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: -4
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: 12
        radius: 2
        color: Theme.accent
        visible: root.chosen
    }

    Text {
        anchors.left: parent.left
        anchors.leftMargin: root.chosen ? 6 : 0
        anchors.right: check.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.weight: root.chosen ? Font.DemiBold : Font.Normal
        color: root.chosen ? Theme.inkIn(QsWindow.window) : Theme.mutedIn(QsWindow.window)
    }

    Text {
        id: check

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: root.chosen
        text: "󰄬"
        font.family: Theme.fontMono
        font.pixelSize: Theme.fontSizeRegular
        color: Theme.accent
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.chosen ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            if (!root.chosen)
                root.picked()
        }
    }
}
