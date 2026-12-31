// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   A C T I O N   C A R D                                │
// │   Windows 11 Fluent hub, search and inline-control card                  │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../theme"
import "../components"

Rectangle {
    id: card

    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property string breadcrumb: ""
    property string badge: ""
    property bool compact: false
    property bool richTitle: false
    property Component inlineControl: null

    signal triggered()

    Layout.fillWidth: true
    implicitHeight: Math.max(card.compact ? 58 : 66, cardRow.implicitHeight + 22)
    radius: 8
    color: cardMouse.containsMouse
        ? Qt.tint(Theme.cardBg, Qt.rgba(1, 1, 1, Theme.lightPanels ? 0 : 0.03))
        : Theme.cardBg
    border.color: cardMouse.containsMouse ? Theme.borderStrong : Theme.cardBorder
    border.width: 1
    scale: cardMouse.pressed && card.inlineControl === null && Theme.motion > 0 ? 0.994 : 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing } }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: card.inlineControl === null ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (card.inlineControl === null)
                card.triggered()
        }
    }

    RowLayout {
        id: cardRow
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 14

        Rectangle {
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            Layout.alignment: Qt.AlignVCenter
            radius: 8
            color: cardMouse.containsMouse ? Theme.accentWash : Theme.controlBg
            border.color: cardMouse.containsMouse ? Theme.accentBorder : Theme.borderSubtle
            border.width: 1

            Behavior on color { ColorAnimation { duration: Theme.durationFast } }

            LucideIcon {
                anchors.centerIn: parent
                name: card.icon
                size: 18
                color: cardMouse.containsMouse ? Theme.panelAccent : Theme.panelText
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: card.breadcrumb === ""
                    textFormat: card.richTitle ? Text.StyledText : Text.PlainText
                    text: card.title
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.panelText
                }

                Text {
                    visible: card.breadcrumb !== ""
                    Layout.fillWidth: true
                    text: card.breadcrumb
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.panelDim
                }
            }

            Text {
                visible: card.subtitle !== ""
                Layout.fillWidth: true
                text: card.subtitle
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: 12
                color: Theme.panelMuted
            }
        }

        Rectangle {
            visible: card.badge !== ""
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: badgeTxt.implicitWidth + 14
            implicitHeight: 22
            radius: Theme.radiusPill
            color: Theme.accentWash
            border.color: Theme.accentBorder
            border.width: 1

            Text {
                id: badgeTxt
                anchors.centerIn: parent
                text: card.badge
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                color: Theme.panelAccent
            }
        }

        Loader {
            Layout.alignment: Qt.AlignVCenter
            active: card.inlineControl !== null
            visible: card.inlineControl !== null
            sourceComponent: card.inlineControl
        }

        LucideIcon {
            visible: card.inlineControl === null
            Layout.alignment: Qt.AlignVCenter
            name: "chevron-right"
            size: 16
            color: cardMouse.containsMouse ? Theme.panelText : Theme.panelDim
        }
    }
}
