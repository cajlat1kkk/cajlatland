// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   H E A D P H O N E   C O N T R O L   P A N E L                          │
// │   floating headphone companion · ANC modes & 6-band PipeWire equalizer   │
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

    readonly property bool active: root.live && HeadphoneManagerService.open && !LockService.locked

    property real reveal: root.active ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.active ? Math.max(220, Theme.durationMorph) : Math.max(150, Theme.durationMedium)
            easing.type: root.active ? Easing.OutBack : Easing.InCubic
            easing.overshoot: 0.85
        }
    }

    visible: root.reveal > 0.01
    anchors { top: true; right: true }
    margins.top: Theme.barReserve + 10
    margins.right: 12
    implicitWidth: card.width + 16
    implicitHeight: card.height + 32
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "cajlatland-headphone-panel"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: card }

    readonly property color accent: HeadphoneManagerService.modelAccent

    Rectangle {
        id: card

        anchors.right: parent.right
        anchors.rightMargin: 4
        y: Math.round((1 - root.reveal) * -18)
        width: 398
        height: contentCol.implicitHeight + 32
        radius: 26
        color: Theme.islandGround
        border.color: Theme.islandRim
        border.width: 1
        opacity: Math.max(0, Math.min(1, root.reveal))
        scale: 0.93 + 0.07 * root.reveal
        transformOrigin: Item.TopRight

        Behavior on height {
            NumberAnimation { duration: Theme.durationMedium; easing.type: Easing.OutCubic }
        }

        GlassSheen { shape: card }

        // Ambient top highlight bar tinted to the active headphones
        Rectangle {
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 1
            width: parent.width * 0.54
            height: 2
            radius: 1
            opacity: 0.72
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: root.accent }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 12

            // ── TOP BAR ─────────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: HeadphoneManagerService.hasDevice ? Theme.indicatorGood : Theme.barMuted
                }

                Text {
                    Layout.fillWidth: true
                    text: Tr.t("Headphone controls")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                    color: Theme.barMuted
                }

                // Button to open the animations showcase
                Rectangle {
                    implicitWidth: animRow.implicitWidth + 14
                    height: 26
                    radius: 13
                    color: animMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window)
                    border.color: Theme.borderIn(QsWindow.window)
                    border.width: 1

                    RowLayout {
                        id: animRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: "󰐊"
                            font.family: Theme.fontMono
                            font.pixelSize: 11
                            color: root.accent
                        }
                        Text {
                            text: Tr.t("Animations")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel - 1
                            font.weight: Font.Medium
                            color: Theme.text
                        }
                    }

                    MouseArea {
                        id: animMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            HeadphoneManagerService.closePanel()
                            HeadphonePopupService.showPreview("")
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
                        onClicked: HeadphoneManagerService.closePanel()
                    }
                }
            }

            // ── HERO DEVICE HEADER (MINI 165Hz ART + BATTERY + CODEC) ───────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 106
                radius: 18
                color: Qt.rgba(1, 1, 1, 0.035)
                border.color: Qt.rgba(1, 1, 1, 0.07)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 12

                    // Compact live animated headphone preview
                    Rectangle {
                        Layout.preferredWidth: 126
                        Layout.fillHeight: true
                        radius: 13
                        color: Qt.rgba(0, 0, 0, 0.30)
                        border.color: Qt.rgba(1, 1, 1, 0.05)
                        border.width: 1
                        clip: true

                        HeadphoneArt {
                            anchors.fill: parent
                            modelId: HeadphoneManagerService.modelId
                            accentColor: root.accent
                            playSeq: HeadphoneManagerService.artPlaySeq
                            active: root.active
                            opacity: HeadphoneManagerService.hasDevice ? 1.0 : 0.45
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: HeadphoneManagerService.artPlaySeq += 1
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: HeadphoneManagerService.deviceName
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.fontSizeMedium + 1
                            font.weight: Font.DemiBold
                            color: Theme.text
                            elide: Text.ElideRight
                        }

                        // Battery (individual L/R/Case when available, else standard pill) + Codec
                        RowLayout {
                            spacing: 5
                            visible: HeadphoneManagerService.hasDevice

                            // Split Left / Right earbud battery pill (Yandex Drops!)
                            Rectangle {
                                id: splitBatPill
                                visible: HeadphoneManagerService.hasSplitBattery
                                implicitWidth: splitBatRow.implicitWidth + 14
                                implicitHeight: 24
                                radius: 12
                                color: Theme.surfaceIn(QsWindow.window)
                                border.color: Theme.borderIn(QsWindow.window)
                                border.width: 1

                                function colorFor(pct: int): color {
                                    return pct <= 20 ? Theme.indicatorBad
                                        : (pct <= 40 ? Theme.indicatorWarn : Theme.indicatorGood)
                                }

                                RowLayout {
                                    id: splitBatRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    RowLayout {
                                        visible: HeadphoneManagerService.batteryLeft >= 0
                                        spacing: 3
                                        Text {
                                            text: "L"
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: splitBatPill.colorFor(HeadphoneManagerService.batteryLeft)
                                        }
                                        Text {
                                            text: `${HeadphoneManagerService.batteryLeft}%`
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeLabel - 1
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                    }

                                    Rectangle {
                                        visible: HeadphoneManagerService.batteryLeft >= 0 && HeadphoneManagerService.batteryRight >= 0
                                        width: 1
                                        height: 10
                                        color: Qt.rgba(1, 1, 1, 0.16)
                                    }

                                    RowLayout {
                                        visible: HeadphoneManagerService.batteryRight >= 0
                                        spacing: 3
                                        Text {
                                            text: "R"
                                            font.family: Theme.fontMono
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: splitBatPill.colorFor(HeadphoneManagerService.batteryRight)
                                        }
                                        Text {
                                            text: `${HeadphoneManagerService.batteryRight}%`
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeLabel - 1
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                    }

                                    Rectangle {
                                        visible: HeadphoneManagerService.batteryCase >= 0
                                        width: 1
                                        height: 10
                                        color: Qt.rgba(1, 1, 1, 0.16)
                                    }

                                    RowLayout {
                                        visible: HeadphoneManagerService.batteryCase >= 0
                                        spacing: 3
                                        Text {
                                            text: "󰂄"
                                            font.family: Theme.fontMono
                                            font.pixelSize: 10
                                            color: splitBatPill.colorFor(HeadphoneManagerService.batteryCase)
                                        }
                                        Text {
                                            text: `${HeadphoneManagerService.batteryCase}%`
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeLabel - 1
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                    }
                                }
                            }

                            // Fallback single battery pill
                            Rectangle {
                                id: panelBatPill
                                visible: !HeadphoneManagerService.hasSplitBattery && HeadphoneManagerService.battery >= 0
                                implicitWidth: panelBatRow.implicitWidth + 14
                                implicitHeight: 24
                                radius: 12
                                color: Theme.surfaceIn(QsWindow.window)
                                border.color: Theme.borderIn(QsWindow.window)
                                border.width: 1

                                readonly property color chargeColor: HeadphoneManagerService.battery <= 20
                                    ? Theme.indicatorBad
                                    : (HeadphoneManagerService.battery <= 40 ? Theme.indicatorWarn : Theme.indicatorGood)

                                RowLayout {
                                    id: panelBatRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Rectangle {
                                        width: 16
                                        height: 9
                                        radius: 2.5
                                        color: "transparent"
                                        border.color: Qt.rgba(1, 1, 1, 0.45)
                                        border.width: 1

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 1.5
                                            radius: 1
                                            width: Math.max(2, (parent.width - 3) * Math.min(1, Math.max(0, HeadphoneManagerService.battery / 100)))
                                            color: panelBatPill.chargeColor
                                        }
                                    }

                                    Text {
                                        text: `${HeadphoneManagerService.battery}%`
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLabel
                                        font.weight: Font.DemiBold
                                        color: Theme.text
                                    }
                                }
                            }

                            Rectangle {
                                visible: HeadphoneManagerService.codecLabel !== ""
                                implicitWidth: panelCodecText.implicitWidth + 14
                                implicitHeight: 24
                                radius: 12
                                color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.14)
                                border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.36)
                                border.width: 1

                                Text {
                                    id: panelCodecText
                                    anchors.centerIn: parent
                                    text: HeadphoneManagerService.codecLabel
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLabel - 1
                                    font.weight: Font.DemiBold
                                    color: Theme.text
                                }
                            }
                        }

                        // Quick A2DP / HFP profile toggle when available
                        RowLayout {
                            spacing: 5
                            visible: HeadphoneManagerService.audioCard !== null
                                && HeadphoneManagerService.audioCard.a2dp !== ""
                                && HeadphoneManagerService.audioCard.headset !== ""

                            Repeater {
                                model: [
                                    { id: "a2dp", label: Tr.t("Music (A2DP)") },
                                    { id: "headset", label: Tr.t("Headset (HFP)") }
                                ]

                                Rectangle {
                                    id: profBtn
                                    required property var modelData
                                    readonly property bool sel: HeadphoneManagerService.audioCard
                                        && HeadphoneManagerService.audioCard.mode === profBtn.modelData.id

                                    implicitWidth: profTxt.implicitWidth + 12
                                    implicitHeight: 22
                                    radius: 8
                                    color: profBtn.sel
                                        ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.24)
                                        : (profMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window))
                                    border.color: profBtn.sel ? root.accent : Theme.borderIn(QsWindow.window)
                                    border.width: 1

                                    Text {
                                        id: profTxt
                                        anchors.centerIn: parent
                                        text: profBtn.modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLabel - 1
                                        font.weight: profBtn.sel ? Font.DemiBold : Font.Normal
                                        color: profBtn.sel ? Theme.text : Theme.barMuted
                                    }

                                    MouseArea {
                                        id: profMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const c = HeadphoneManagerService.audioCard
                                            if (!c) return
                                            const target = profBtn.modelData.id === "a2dp" ? c.a2dp : c.headset
                                            if (target)
                                                BluetoothService.setAudioProfile(c.card, target)
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: !HeadphoneManagerService.hasDevice
                            Layout.fillWidth: true
                            text: Tr.t("Connect Bluetooth headphones — the equalizer works right now.")
                            wrapMode: Text.WordWrap
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            color: Theme.barMuted
                        }
                    }
                }
            }

            // ── ACTIVE NOISE CANCELLATION (SHOWN WHEN SUPPORTED OR WITH COMPACT NOTE) ──
            Rectangle {
                visible: HeadphoneManagerService.hasDevice
                Layout.fillWidth: true
                implicitHeight: ancCol.implicitHeight + 20
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.03)
                border.color: Qt.rgba(1, 1, 1, 0.07)
                border.width: 1

                ColumnLayout {
                    id: ancCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "󰂛"
                            font.family: Theme.fontMono
                            font.pixelSize: 13
                            color: HeadphoneManagerService.ancSupported ? root.accent : Theme.barMuted
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Tr.t("Noise cancellation (ANC)")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            visible: HeadphoneManagerService.ancBusy
                            text: "…"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.accent
                        }
                    }

                    // ANC mode selector (3 modes standard, or 4 with Adaptive on Yandex Drops!)
                    GridLayout {
                        visible: HeadphoneManagerService.ancSupported
                        Layout.fillWidth: true
                        columns: HeadphoneManagerService.ancModes.length > 3 ? 2 : 3
                        columnSpacing: 6
                        rowSpacing: 6

                        Repeater {
                            model: {
                                const catalog = {
                                    "anc":          { id: "anc",          icon: "󰂛", label: Tr.t("ANC") },
                                    "off":          { id: "off",          icon: "󰋐", label: Tr.t("Off") },
                                    "transparency": { id: "transparency", icon: "󰕾", label: Tr.t("Transparency") },
                                    "adaptive":     { id: "adaptive",     icon: "󰖐", label: Tr.t("Adaptive") }
                                }
                                return HeadphoneManagerService.ancModes.map(k => catalog[k]).filter(x => !!x)
                            }

                            Rectangle {
                                id: ancBtn
                                required property var modelData
                                readonly property bool selected: HeadphoneManagerService.ancMode === ancBtn.modelData.id

                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 11
                                color: ancBtn.selected
                                    ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.25)
                                    : (ancBtnMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window))
                                border.color: ancBtn.selected ? root.accent : Theme.borderIn(QsWindow.window)
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Text {
                                        text: ancBtn.modelData.icon
                                        font.family: Theme.fontMono
                                        font.pixelSize: 13
                                        color: ancBtn.selected ? root.accent : Theme.barMuted
                                    }

                                    Text {
                                        text: ancBtn.modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLabel
                                        font.weight: ancBtn.selected ? Font.DemiBold : Font.Normal
                                        color: ancBtn.selected ? Theme.text : Theme.barMuted
                                    }
                                }

                                MouseArea {
                                    id: ancBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: HeadphoneManagerService.setAncMode(ancBtn.modelData.id)
                                }
                            }
                        }
                    }

                    // Honest explanation if current headphone doesn't expose an open Linux ANC protocol
                    Text {
                        visible: !HeadphoneManagerService.ancSupported && HeadphoneManagerService.ancReason !== ""
                        Layout.fillWidth: true
                        text: HeadphoneManagerService.ancReason
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLabel - 1
                        color: Theme.barMuted
                    }

                    Text {
                        visible: HeadphoneManagerService.ancError !== ""
                        Layout.fillWidth: true
                        text: HeadphoneManagerService.ancError
                        wrapMode: Text.WordWrap
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLabel - 1
                        color: Theme.indicatorWarn
                    }
                }
            }

            // ── 6-BAND PARAMETRIC EQUALIZER WITH PRESETS ────────────────────
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: eqCol.implicitHeight + 22
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.03)
                border.color: Qt.rgba(1, 1, 1, 0.07)
                border.width: 1

                ColumnLayout {
                    id: eqCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 11
                    spacing: 10

                    // Equalizer header + Reset + Toggle
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "󰺢"
                            font.family: Theme.fontMono
                            font.pixelSize: 14
                            color: HeadphoneManagerService.eqEnabled ? root.accent : Theme.barMuted
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Tr.t("Equalizer")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        // Reset 0 dB button
                        Rectangle {
                            implicitWidth: resetTxt.implicitWidth + 12
                            height: 22
                            radius: 8
                            color: resetMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window)
                            border.color: Theme.borderIn(QsWindow.window)
                            border.width: 1

                            Text {
                                id: resetTxt
                                anchors.centerIn: parent
                                text: Tr.t("Reset")
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeLabel - 1
                                color: resetMouse.containsMouse ? Theme.text : Theme.barMuted
                            }

                            MouseArea {
                                id: resetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: HeadphoneManagerService.resetEq()
                            }
                        }

                        ToggleSwitch {
                            checked: HeadphoneManagerService.eqEnabled
                            onToggled: checked => HeadphoneManagerService.setEqEnabled(checked)
                        }
                    }

                    // 8 Preset pills (4 x 2)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 5
                        rowSpacing: 5

                        Repeater {
                            model: HeadphoneManagerService.presets

                            Rectangle {
                                id: presetBtn
                                required property var modelData
                                readonly property bool selected: HeadphoneManagerService.eqEnabled
                                    && HeadphoneManagerService.eqPreset === presetBtn.modelData.id

                                Layout.fillWidth: true
                                implicitHeight: 26
                                radius: 9
                                color: presetBtn.selected
                                    ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.26)
                                    : (presetMouse.containsMouse ? Theme.surfaceHoverIn(QsWindow.window) : Theme.surfaceIn(QsWindow.window))
                                border.color: presetBtn.selected ? root.accent : Theme.borderIn(QsWindow.window)
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 6
                                    horizontalAlignment: Text.AlignHCenter
                                    text: presetBtn.modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLabel - 1
                                    font.weight: presetBtn.selected ? Font.DemiBold : Font.Normal
                                    color: presetBtn.selected ? Theme.text : Theme.barMuted
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    id: presetMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: HeadphoneManagerService.selectPreset(presetBtn.modelData.id)
                                }
                            }
                        }
                    }

                    // 6-Band Vertical Parametric EQ Sliders (-12 .. +12 dB) with live spline response curve
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 124
                        opacity: HeadphoneManagerService.eqEnabled ? 1.0 : 0.42
                        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

                        // Live smooth spline frequency-response curve behind sliders (zero idle CPU!)
                        Canvas {
                            id: eqCurveCanvas
                            anchors.left: parent.left
                            anchors.right: parent.right
                            y: 18
                            height: 84
                            antialiasing: true

                            readonly property var bandsRef: HeadphoneManagerService.eqBands
                            readonly property color curveAccent: root.accent
                            readonly property bool curveOn: HeadphoneManagerService.eqEnabled
                            onBandsRefChanged: requestPaint()
                            onCurveAccentChanged: requestPaint()
                            onCurveOnChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            Component.onCompleted: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d")
                                ctx.reset()
                                const W = width
                                const H = height
                                const midY = H * 0.5
                                const bands = HeadphoneManagerService.eqBands
                                if (!bands || bands.length < 6 || W <= 0)
                                    return

                                const colW = W / 6.0
                                const pts = []
                                for (let i = 0; i < 6; i++) {
                                    const db = Number(bands[i]) || 0
                                    const norm = (db + 12.0) / 24.0
                                    const px = colW * (i + 0.5)
                                    const py = 4 + (H - 8) * (1.0 - norm)
                                    pts.push({ x: px, y: py })
                                }

                                // Soft gradient fill between curve and 0 dB centerline
                                const c = root.accent
                                const rgba = (a) => `rgba(${Math.round(c.r*255)},${Math.round(c.g*255)},${Math.round(c.b*255)},${a})`

                                ctx.beginPath()
                                ctx.moveTo(0, pts[0].y)
                                ctx.lineTo(pts[0].x, pts[0].y)
                                for (let i = 0; i < pts.length - 1; i++) {
                                    const p0 = pts[i]
                                    const p1 = pts[i + 1]
                                    const mx = (p0.x + p1.x) * 0.5
                                    ctx.bezierCurveTo(mx, p0.y, mx, p1.y, p1.x, p1.y)
                                }
                                ctx.lineTo(W, pts[pts.length - 1].y)

                                // Fill to centerline
                                ctx.save()
                                ctx.lineTo(W, midY)
                                ctx.lineTo(0, midY)
                                ctx.closePath()
                                const grad = ctx.createLinearGradient(0, 0, 0, H)
                                grad.addColorStop(0.0, rgba(0.26))
                                grad.addColorStop(0.5, rgba(0.04))
                                grad.addColorStop(1.0, rgba(0.22))
                                ctx.fillStyle = grad
                                ctx.fill()
                                ctx.restore()

                                // Crisp glowing spline stroke
                                ctx.beginPath()
                                ctx.moveTo(0, pts[0].y)
                                ctx.lineTo(pts[0].x, pts[0].y)
                                for (let i = 0; i < pts.length - 1; i++) {
                                    const p0 = pts[i]
                                    const p1 = pts[i + 1]
                                    const mx = (p0.x + p1.x) * 0.5
                                    ctx.bezierCurveTo(mx, p0.y, mx, p1.y, p1.x, p1.y)
                                }
                                ctx.lineTo(W, pts[pts.length - 1].y)
                                ctx.strokeStyle = rgba(0.62)
                                ctx.lineWidth = 1.8
                                ctx.stroke()
                            }
                        }

                        // Subtle horizontal 0 dB center guide line
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            y: 18 + 42
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.10)
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 4

                            Repeater {
                                model: 6

                                ColumnLayout {
                                    id: bandCol
                                    required property int index
                                    readonly property real db: HeadphoneManagerService.eqBands[bandCol.index] ?? 0
                                    readonly property real norm: (bandCol.db + 12.0) / 24.0   // 0..1

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 4

                                    // Live dB reading
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: (bandCol.db > 0 ? "+" : "") + bandCol.db.toFixed(1)
                                        font.family: Theme.fontMono
                                        font.pixelSize: 9
                                        color: Math.abs(bandCol.db) > 0.1 && HeadphoneManagerService.eqEnabled
                                            ? root.accent : Theme.barMuted
                                    }

                                    // Interactive vertical fader track
                                    Item {
                                        id: trackBox
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 84

                                        Rectangle {
                                            id: rail
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 4
                                            width: 6
                                            height: parent.height - 8
                                            radius: 3
                                            color: Theme.surfaceIn(QsWindow.window)

                                            // Center-zero bipolar gain bar
                                            Rectangle {
                                                readonly property real midY: rail.height * 0.5
                                                readonly property real thumbY: rail.height * (1.0 - bandCol.norm)
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: parent.width
                                                radius: 3
                                                y: Math.min(midY, thumbY)
                                                height: Math.max(2, Math.abs(thumbY - midY))
                                                color: root.accent

                                                Behavior on y { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                                Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                            }
                                        }

                                        // Thumb handle
                                        Rectangle {
                                            readonly property real targetY: 4 + (rail.height) * (1.0 - bandCol.norm) - height * 0.5
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: targetY
                                            width: bandMouse.pressed || bandMouse.containsMouse ? 14 : 12
                                            height: width
                                            radius: width * 0.5
                                            color: "#ffffff"
                                            border.color: root.accent
                                            border.width: 2

                                            Behavior on y { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                            Behavior on width { NumberAnimation { duration: 90 } }
                                        }

                                        MouseArea {
                                            id: bandMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor

                                            function updateFromY(py: real): void {
                                                const t = 1.0 - Math.max(0, Math.min(1, (py - 4) / Math.max(1, rail.height)))
                                                const val = t * 24.0 - 12.0
                                                HeadphoneManagerService.setBand(bandCol.index, val)
                                            }

                                            onPressed: mouse => updateFromY(mouse.y)
                                            onDoubleClicked: HeadphoneManagerService.setBand(bandCol.index, 0.0)
                                            onPositionChanged: mouse => {
                                                if (pressed)
                                                    updateFromY(mouse.y)
                                            }
                                            onWheel: wheel => {
                                                const step = wheel.angleDelta.y > 0 ? 1.0 : -1.0
                                                HeadphoneManagerService.setBand(bandCol.index, bandCol.db + step)
                                            }
                                        }
                                    }

                                    // Frequency label
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: HeadphoneManagerService.bandLabels[bandCol.index]
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        color: Theme.barMuted
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
