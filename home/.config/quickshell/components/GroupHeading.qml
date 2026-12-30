// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   G R O U P   H E A D I N G                                              │
// │   Windows 11 Fluent section title on Graphite Studio tokens              │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../theme"

ColumnLayout {
    id: root

    property string title: ""
    property string note: ""
    property string hint: ""
    property bool collapsible: false
    property bool expanded: true

    signal toggled()

    property bool opened: false

    readonly property string told:
        [root.note, root.hint].filter(text => text !== "").join(" ")

    Layout.fillWidth: true
    Layout.topMargin: 4
    spacing: 4

    Item {
        Layout.fillWidth: true
        implicitHeight: Math.max(26, headerRow.implicitHeight)

        MouseArea {
            anchors.fill: parent
            enabled: root.collapsible
            cursorShape: root.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.toggled()
        }

        RowLayout {
            id: headerRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 2
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                text: root.title
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
                color: Theme.inkIn(QsWindow.window)
            }

            LucideIcon {
                visible: root.told !== ""
                name: "about"
                size: 14
                color: root.opened ? Theme.accent : Theme.dimIn(QsWindow.window)
                opacity: root.opened || hintMouse.containsMouse ? 1 : 0.72

                Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

                MouseArea {
                    id: hintMouse
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    cursorShape: Qt.WhatsThisCursor
                    onClicked: root.opened = !root.opened
                }
            }

            Item { Layout.fillWidth: true }

            LucideIcon {
                visible: root.collapsible
                name: root.expanded ? "chevron-down" : "chevron-right"
                size: 16
                color: Theme.mutedIn(QsWindow.window)
            }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.leftMargin: 2
        Layout.rightMargin: 20
        Layout.bottomMargin: 2
        visible: root.note !== "" || (root.opened && root.hint !== "")
        text: root.opened ? root.told : root.note
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.mutedIn(QsWindow.window)
    }
}
