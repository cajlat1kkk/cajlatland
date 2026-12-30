// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   T H E M E   S W A T C H                              │
// │   Windows 11 Personalization quick theme preview tile                    │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../theme"
import "../services"
import "../components"

Rectangle {
    id: swatch

    property string paletteId: "graphite_studio"
    readonly property bool isAdaptive: swatch.paletteId === "adaptive"
    readonly property var pal: swatch.isAdaptive ? null : Palettes.byId(swatch.paletteId)
    readonly property bool active: ThemeService.activeId === swatch.paletteId
    readonly property color cBg: swatch.isAdaptive
        ? (ThemeService.adaptiveSwatches[0] ?? Theme.bgDeep)
        : (swatch.pal?.colors.background ?? Theme.bgDeep)
    readonly property color cSurface: swatch.isAdaptive
        ? (ThemeService.adaptiveSwatches[1] ?? Theme.cardBg)
        : (swatch.pal?.colors.surface ?? Theme.cardBg)
    readonly property color cAccent: swatch.isAdaptive
        ? (ThemeService.adaptiveSwatches[2] ?? Theme.accent)
        : (swatch.pal?.colors.accent ?? Theme.accent)
    readonly property color cText: swatch.isAdaptive
        ? (ThemeService.adaptiveSwatches[3] ?? Theme.text)
        : (swatch.pal?.colors.text ?? Theme.text)
    readonly property string label: swatch.isAdaptive
        ? Tr.t("Adaptive") : (swatch.pal?.name ?? swatch.paletteId)

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 92
    radius: 8
    color: Theme.surfaceNested
    border.color: swatch.active ? Theme.accent : (swatchMouse.containsMouse ? Theme.borderStrong : Theme.cardBorder)
    border.width: swatch.active ? 2 : 1
    scale: swatchMouse.pressed && Theme.motion > 0 ? 0.98 : 1

    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on scale { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing } }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 5
            color: swatch.cBg
            border.color: Qt.alpha(swatch.cText, 0.10)
            border.width: 1
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 5
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.52
                height: 4
                radius: 2
                color: swatch.cSurface
            }

            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                width: parent.width * 0.62
                height: 26
                radius: 4
                color: swatch.cSurface
                border.color: Qt.alpha(swatch.cText, 0.08)
                border.width: 1

                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 5
                    anchors.top: parent.top
                    anchors.topMargin: 6
                    width: 18
                    height: 4
                    radius: 2
                    color: swatch.cAccent
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 5
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    width: parent.width - 14
                    height: 3
                    radius: 1
                    color: Qt.alpha(swatch.cText, 0.36)
                }
            }

            Rectangle {
                visible: swatch.active
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 4
                width: 18
                height: 18
                radius: Theme.radiusPill
                color: Theme.accent

                LucideIcon {
                    anchors.centerIn: parent
                    name: "check"
                    size: 11
                    color: Theme.accentText
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            text: swatch.label
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: swatch.active ? Font.DemiBold : Font.Normal
            color: swatch.active ? Theme.panelText : Theme.panelMuted
        }
    }

    MouseArea {
        id: swatchMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ThemeService.setTheme(swatch.paletteId, true)
    }
}
