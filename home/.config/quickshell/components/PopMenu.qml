// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P O P   M E N U                                                        │
// │   Graphite Studio popover context menu                                   │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell

import "../theme"

Item {
    id: root

    property var rows: []

    signal chosen(string id)

    implicitWidth: Theme.dockMenuWidth
    implicitHeight: column.implicitHeight + 2 * Theme.dockMenuPadding
    width: implicitWidth
    height: implicitHeight

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Theme.radiusPopover
        color: Theme.popoverBg
        border.color: Theme.borderSubtle
        border.width: 1
    }

    MultiEffect {
        source: bg
        anchors.fill: bg
        shadowEnabled: true
        shadowColor: Theme.popoverShadow
        shadowBlur: 0.7
        shadowVerticalOffset: 8
    }

    ColumnLayout {
        id: column

        anchors.fill: parent
        anchors.margins: Theme.dockMenuPadding
        spacing: 2

        Repeater {
            model: ScriptModel {
                values: root.rows
            }

            Rectangle {
                id: row

                required property var modelData

                Layout.fillWidth: true
                Layout.preferredHeight: Theme.dockMenuRow
                radius: Theme.radiusSmall - 2
                color: rowMouse.containsMouse ? Theme.hoverWash : "transparent"

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Text {
                        Layout.preferredWidth: 16
                        horizontalAlignment: Text.AlignHCenter
                        text: row.modelData.icon ?? ""
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: row.modelData.warn && rowMouse.containsMouse
                            ? Theme.red : Theme.mutedIn(QsWindow.window)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.label
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: row.modelData.warn && rowMouse.containsMouse
                            ? Theme.red : Theme.inkIn(QsWindow.window)
                    }
                }

                MouseArea {
                    id: rowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.chosen(row.modelData.id)
                }
            }
        }
    }
}
