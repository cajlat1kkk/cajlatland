// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   F I E L D                                              │
// │   Graphite Studio text input row                                         │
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

    property string label: ""
    property string reading: ""
    property bool alarm: false
    property string placeholder: ""
    property string value: ""

    signal edited(string value)

    readonly property bool standaloneCard: parent !== null && parent.joinedCard === false

    Layout.fillWidth: true
    implicitHeight: Math.max(root.standaloneCard ? 60 : Theme.listRowHeight + 10, body.implicitHeight + 20)

    HoverHandler { id: rowHover }

    Rectangle {
        z: -1
        anchors.fill: parent
        visible: root.standaloneCard
        radius: 8
        color: rowHover.hovered
            ? Qt.tint(Theme.cardBg, Qt.rgba(1, 1, 1, Theme.lightPanels ? 0 : 0.025))
            : Theme.cardBg
        border.color: rowHover.hovered ? Theme.borderStrong : Theme.cardBorder
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    }

    SettingDivider {}

    RowLayout {
        id: body

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 16

        SettingLabel {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            label: root.label
            reading: root.reading
            alarm: root.alarm
        }

        Rectangle {
            Layout.preferredWidth: 288
            Layout.preferredHeight: 36
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radiusSmall
            color: Theme.themedIn(QsWindow.window) ? Theme.surfaceNested : Theme.surfaceIn(QsWindow.window)
            border.color: input.activeFocus ? Theme.accent : Theme.borderIn(QsWindow.window)
            border.width: 1

            Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

            TextInput {
                id: input

                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                text: root.value
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.inkIn(QsWindow.window)
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                clip: true

                onTextEdited: root.edited(input.text)
                Keys.onEscapePressed: { input.text = ""; root.edited("") }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    visible: input.text === ""
                    text: root.placeholder
                    elide: Text.ElideRight
                    font: input.font
                    color: Theme.dimIn(QsWindow.window)
                }
            }
        }
    }
}
