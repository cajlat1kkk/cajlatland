// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   F O N T   P I C K E R                                                  │
// │   Graphite Studio virtualized font picker                                │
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

    property var families: []
    property string current: ""
    property string sample: ""
    property string warning: ""

    signal picked(string family)

    color: "transparent"
    clip: true

    readonly property string preferred: root.current.split(",")[0].trim()

    Text {
        anchors.centerIn: parent
        visible: root.families.length === 0
        text: Tr.t("Reading installed fonts…")
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.panelMuted
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 2
        spacing: 4
        visible: root.families.length > 0

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: ScriptModel {
                values: root.families
            }
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: root.families.indexOf(root.preferred)

            delegate: Rectangle {
                id: row

                required property string modelData
                readonly property bool active: row.modelData === root.preferred

                width: ListView.view.width
                height: 36
                radius: Theme.radiusSmall
                color: row.active ? Theme.accentWash
                    : (rowMouse.containsMouse ? Theme.hoverWash : "transparent")
                border.color: row.active ? Theme.accentBorder : "transparent"
                border.width: 1

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Text {
                        text: row.modelData
                        font.family: row.modelData
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: row.active ? Font.DemiBold : Font.Normal
                        color: row.active ? Theme.panelAccent : Theme.panelText
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: root.sample
                        font.family: row.modelData
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.panelMuted
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: row.active
                        text: "󰄬"
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: Theme.panelAccent
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(row.modelData)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.warning === "" ? 0 : 26
            visible: root.warning !== ""
            radius: Theme.radiusSmall
            color: Theme.surfaceNested
            border.color: Theme.cardBorder
            border.width: 1

            Text {
                anchors.fill: parent
                anchors.leftMargin: 12
                verticalAlignment: Text.AlignVCenter
                text: root.warning
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaps
                color: Theme.yellow
            }
        }
    }
}
