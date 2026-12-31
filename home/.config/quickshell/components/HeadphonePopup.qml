// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   H E A D P H O N E   P O P U P                                          │
// │   iOS-style animated Bluetooth headphone connection card                 │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

import "../theme"
import "../services"

PanelWindow {
    id: root

    property bool live: true
    readonly property bool glassy: Theme.glass

    readonly property bool active: root.live && HeadphonePopupService.shown && !LockService.locked

    property real reveal: root.active ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.active ? Math.max(220, Theme.durationMorph) : Math.max(160, Theme.durationMedium)
            easing.type: root.active ? Easing.OutBack : Easing.InCubic
            easing.overshoot: 0.9
        }
    }

    visible: root.reveal > 0.01
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "cajlatland-headphones"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: root.active ? backdrop : null }

    readonly property color modelAccent: HeadphonePopupService.activeSpec.accent ?? Theme.accent

    // Full-screen transparent backdrop: clicking anywhere on screen dismisses the animation
    MouseArea {
        id: backdrop
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: HeadphonePopupService.hide()
    }

    Rectangle {
        id: card

        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.barReserve + 16 + Math.round((1 - root.reveal) * -22)
        width: 364
        height: contentCol.implicitHeight + 32
        radius: 26
        color: Theme.islandGround
        border.color: Theme.islandRim
        border.width: 1
        opacity: Math.max(0, Math.min(1, root.reveal))
        scale: 0.90 + 0.10 * root.reveal
        transformOrigin: Item.Top

        // In preview mode absorb clicks inside the card; in live mode clicking card also closes
        MouseArea {
            anchors.fill: parent
            enabled: HeadphonePopupService.previewMode
        }

        GlassSheen { shape: card }

        // Subtle top-center ambient tint bar matching the headphone brand
        Rectangle {
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 1
            width: parent.width * 0.56
            height: 2
            radius: 1
            opacity: 0.72
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: root.modelAccent }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        // Track hover so auto-dismiss pauses while inspecting the card
        HoverHandler {
            id: cardHover
            onHoveredChanged: HeadphonePopupService.hovered = cardHover.hovered
        }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 10

            // ── TOP STATUS ROW ──────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: HeadphonePopupService.previewMode ? root.modelAccent : Theme.indicatorGood

                    SequentialAnimation on opacity {
                        running: root.visible && Theme.lively
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.35; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: HeadphonePopupService.previewMode
                        ? (HeadphonePopupService.tourActive ? Tr.t("Previewing all models…") : Tr.t("Animation preview"))
                        : Tr.t("Connected")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    font.weight: Font.Medium
                    color: Theme.barMuted
                    elide: Text.ElideRight
                }

                // Auto-tour button (preview mode only)
                Rectangle {
                    visible: HeadphonePopupService.previewMode
                    implicitWidth: tourBtnRow.implicitWidth + 14
                    height: 26
                    radius: 13
                    color: HeadphonePopupService.tourActive
                        ? Qt.rgba(root.modelAccent.r, root.modelAccent.g, root.modelAccent.b, 0.25)
                        : (tourMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window))
                    border.color: HeadphonePopupService.tourActive ? root.modelAccent : Theme.borderIn(QsWindow.window)
                    border.width: 1

                    RowLayout {
                        id: tourBtnRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: HeadphonePopupService.tourActive ? "󰓛" : "󰐊"
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            color: HeadphonePopupService.tourActive ? root.modelAccent : Theme.text
                        }

                        Text {
                            text: HeadphonePopupService.tourActive ? Tr.t("Stop") : Tr.t("All")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel - 1
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }
                    }

                    MouseArea {
                        id: tourMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (HeadphonePopupService.tourActive)
                                HeadphonePopupService.stopTour()
                            else
                                HeadphonePopupService.startTour()
                        }
                    }
                }

                // Replay opening animation button (preview mode only)
                Rectangle {
                    visible: HeadphonePopupService.previewMode
                    width: 26
                    height: 26
                    radius: 13
                    color: replayMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window)
                    border.color: Theme.borderIn(QsWindow.window)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "󰑐"
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: replayMouse.containsMouse ? Theme.text : Theme.barMuted
                    }

                    MouseArea {
                        id: replayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: HeadphonePopupService.replay()
                    }
                }

                // Quick open Headphone Manager panel button (live connection mode)
                Rectangle {
                    visible: !HeadphonePopupService.previewMode
                    width: 26
                    height: 26
                    radius: 13
                    color: mgrMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window)
                    border.color: Theme.borderIn(QsWindow.window)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "󰺢"
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: mgrMouse.containsMouse ? root.modelAccent : Theme.barMuted
                    }

                    MouseArea {
                        id: mgrMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            HeadphonePopupService.hide()
                            HeadphoneManagerService.openPanel()
                        }
                    }
                }

                // Close button
                Rectangle {
                    width: 26
                    height: 26
                    radius: 13
                    color: closeMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window)
                    border.color: Theme.borderIn(QsWindow.window)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        color: closeMouse.containsMouse ? Theme.text : Theme.barMuted
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: HeadphonePopupService.hide()
                    }
                }
            }

            // ── ANIMATED HEADPHONE STAGE ────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                radius: 18
                color: Qt.rgba(1, 1, 1, 0.03)
                border.color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                clip: true

                HeadphoneArt {
                    id: art
                    anchors.fill: parent
                    modelId: HeadphonePopupService.modelId
                    accentColor: root.modelAccent
                    playSeq: HeadphonePopupService.playSeq
                    active: root.active
                }

                // In preview mode click replays animation; in live mode click closes popup
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (HeadphonePopupService.previewMode)
                            HeadphonePopupService.replay()
                        else
                            HeadphonePopupService.hide()
                    }
                }
            }

            // ── DEVICE TITLE ────────────────────────────────────────────────
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: HeadphonePopupService.deviceName
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.fontSizeLarge + 2
                font.weight: Font.DemiBold
                color: Theme.text
                elide: Text.ElideRight
            }

            // ── BATTERY & CODEC BADGES ──────────────────────────────────────
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                // Battery pill
                Rectangle {
                    id: batteryPill
                    visible: HeadphonePopupService.battery >= 0
                    implicitWidth: batRow.implicitWidth + 18
                    implicitHeight: 28
                    radius: 14
                    color: Theme.surfaceIn(QsWindow.window)
                    border.color: Theme.borderIn(QsWindow.window)
                    border.width: 1

                    readonly property color chargeColor: HeadphonePopupService.battery <= 20
                        ? Theme.indicatorBad
                        : (HeadphonePopupService.battery <= 40 ? Theme.indicatorWarn : Theme.indicatorGood)

                    RowLayout {
                        id: batRow
                        anchors.centerIn: parent
                        spacing: 7

                        // Mini stylized battery gauge
                        Rectangle {
                            width: 20
                            height: 10
                            radius: 3
                            color: "transparent"
                            border.color: Qt.rgba(1, 1, 1, 0.45)
                            border.width: 1

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.margins: 2
                                radius: 1.5
                                width: Math.max(2, (parent.width - 4) * Math.min(1, Math.max(0, HeadphonePopupService.battery / 100)))
                                color: batteryPill.chargeColor

                                Behavior on width {
                                    NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
                                }
                            }
                        }

                        Text {
                            text: `${HeadphonePopupService.battery}%`
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }
                    }
                }

                // Active audio codec pill
                Rectangle {
                    visible: HeadphonePopupService.codecLabel !== ""
                    implicitWidth: codecRow.implicitWidth + 18
                    implicitHeight: 28
                    radius: 14
                    color: Qt.rgba(root.modelAccent.r, root.modelAccent.g, root.modelAccent.b, 0.14)
                    border.color: Qt.rgba(root.modelAccent.r, root.modelAccent.g, root.modelAccent.b, 0.38)
                    border.width: 1

                    RowLayout {
                        id: codecRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: "󰋋"
                            font.family: Theme.fontMono
                            font.pixelSize: 12
                            color: root.modelAccent
                        }

                        Text {
                            text: HeadphonePopupService.codecLabel
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall - 1
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }
                    }
                }
            }

            // ── INTERACTIVE MODEL SWITCHER (PREVIEW MODE) ───────────────────
            GridLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                visible: HeadphonePopupService.previewMode
                columns: 3
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: HeadphonePopupService.catalog

                    Rectangle {
                        id: pill

                        required property var modelData
                        readonly property bool selected: HeadphonePopupService.modelId === pill.modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 28
                        radius: 10
                        color: pill.selected
                            ? Qt.rgba(root.modelAccent.r, root.modelAccent.g, root.modelAccent.b, 0.24)
                            : (pillMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window))
                        border.color: pill.selected ? root.modelAccent : Theme.borderIn(QsWindow.window)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 8
                            horizontalAlignment: Text.AlignHCenter
                            text: pill.modelData.shortLabel
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            font.weight: pill.selected ? Font.DemiBold : Font.Normal
                            color: pill.selected ? Theme.text : Theme.barMuted
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: pillMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: HeadphonePopupService.showPreview(pill.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
