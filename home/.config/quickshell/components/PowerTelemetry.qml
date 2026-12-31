// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   P O W E R   T E L E M E T R Y                                          │
// │   hardware temperature, fan and battery wattage cards                    │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../services"
import "../theme"

GridLayout {
    Layout.fillWidth: true
    columns: 2
    rowSpacing: 6
    columnSpacing: 6

    Repeater {
        model: LaptopPowerService.readings

        Rectangle {
            required property var modelData

            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.preferredHeight: 58
            radius: 8
            color: Theme.cardBg
            border.color: Theme.cardBorder
            border.width: 1

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 11

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Theme.controlBg
                    border.color: Theme.borderSubtle
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: modelData.glyph
                        font.family: Theme.fontMono
                        font.pixelSize: 15
                        color: Theme.panelAccent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.panelMuted
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.value
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.panelText
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
