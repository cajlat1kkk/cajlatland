// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   H E A D P H O N E   A R T                                              │
// │   high-detail GPU-composited animations at native monitor refresh rate   │
// │                                                                          │
// │   Each hardware part is rasterized ONCE at 2x supersampling onto a GPU   │
// │   texture, then animated purely on Qt Quick's Scene Graph (zero per-     │
// │   frame Canvas repaints -> locked 120/144/165/240 Hz VSync smoothness).  │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick

import "../theme"

Item {
    id: root

    property string modelId: "yandex-drops"
    property color accentColor: Theme.accent
    property int playSeq: 0
    property bool active: true

    implicitWidth: 320
    implicitHeight: 220

    readonly property bool isMax: root.modelId === "airpods-max"

    readonly property var spec: {
        switch (root.modelId) {
        case "airpods":
            return {
                w: 136, h: 90, lidH: 31, r: 25,
                bodyTop: "#ffffff", bodyMid: "#eff2f7", bodyBot: "#cfd6e2",
                lidTop: "#ffffff", lidBot: "#e3e8f0",
                lidInnerTop: "#e6ebf3", lidInnerBot: "#c5cddb",
                innerTray: "#dfe5ef", innerRim: "#ffffff", wellBg: "#1c2028",
                hinge: "#adb6c4", led: "#32d74b", ledW: 5.5, ledH: 5.5, ledY: 21,
                seamColor: "rgba(100, 112, 132, 0.36)",
                auraHex: "#7dd3fc",
                isLight: true,
                budSpread: 40, budLiftDist: 62
            }
        case "yandex-drops":
            return {
                w: 118, h: 92, lidH: 31, r: 28,
                bodyTop: "#3a364e", bodyMid: "#252336", bodyBot: "#141320",
                lidTop: "#474361", lidBot: "#2c2940",
                lidInnerTop: "#201e2e", lidInnerBot: "#11101a",
                innerTray: "#1a1826", innerRim: "#605787", wellBg: "#090810",
                hinge: "#746aa1", led: "#cfc2ff", ledW: 18, ledH: 3.2, ledY: 18,
                seamColor: "rgba(190, 172, 255, 0.26)",
                auraHex: "#a78bfa",
                isLight: false,
                budSpread: 38, budLiftDist: 60
            }
        case "sony-xm3":
            return {
                w: 146, h: 82, lidH: 29, r: 22,
                bodyTop: "#2e2e33", bodyMid: "#1e1e23", bodyBot: "#101014",
                lidTop: "#e8c2a0", lidBot: "#a87954",
                lidInnerTop: "#241e1b", lidInnerBot: "#13100f",
                innerTray: "#1a181a", innerRim: "#b58863", wellBg: "#0a0a0c",
                hinge: "#b3845e", led: "#ff5a3c", ledW: 22, ledH: 3.2, ledY: 16,
                seamColor: "rgba(226, 182, 142, 0.36)",
                auraHex: "#d8a478",
                isLight: false,
                budSpread: 44, budLiftDist: 60
            }
        case "sony-xm4":
            return {
                w: 112, h: 90, lidH: 29, r: 22,
                bodyTop: "#2f2f35", bodyMid: "#1f1f24", bodyBot: "#121216",
                lidTop: "#383840", lidBot: "#222228",
                lidInnerTop: "#1c1c21", lidInnerBot: "#0f0f12",
                innerTray: "#16161b", innerRim: "#6e5a47", wellBg: "#09090b",
                hinge: "#9c7a59", led: "#4ade80", ledW: 18, ledH: 2.6, ledY: 16,
                seamColor: "rgba(210, 162, 114, 0.28)",
                auraHex: "#cc9b6a",
                isLight: false,
                budSpread: 38, budLiftDist: 61
            }
        case "sony-xm5":
            return {
                w: 104, h: 84, lidH: 27, r: 22,
                bodyTop: "#292b32", bodyMid: "#191a20", bodyBot: "#0d0e12",
                lidTop: "#333640", lidBot: "#1d1f26",
                lidInnerTop: "#181a20", lidInnerBot: "#0b0c0f",
                innerTray: "#131419", innerRim: "#7d715c", wellBg: "#07080a",
                hinge: "#b29e7d", led: "#6ee7b7", ledW: 6, ledH: 6, ledY: 16,
                seamColor: "rgba(228, 200, 158, 0.28)",
                auraHex: "#e4c89e",
                isLight: false,
                budSpread: 36, budLiftDist: 60
            }
        case "airpods-max":
            return {
                w: 130, h: 86, lidH: 28, r: 24,
                bodyTop: "#313746", bodyMid: "#20242f", bodyBot: "#12151d",
                lidTop: "#3e4557", lidBot: "#262b38",
                lidInnerTop: "#1c202a", lidInnerBot: "#0f1118",
                innerTray: "#141820", innerRim: "#525c72", wellBg: "#080a0f",
                hinge: "#697690", led: "#cbd5e1", ledW: 8, ledH: 4, ledY: 17,
                seamColor: "rgba(255,255,255,0.18)",
                auraHex: "#cbd5e1",
                isLight: false,
                budSpread: 38, budLiftDist: 60
            }
        default:
            return {
                w: 120, h: 86, lidH: 28, r: 24,
                bodyTop: "#313746", bodyMid: "#20242f", bodyBot: "#12151d",
                lidTop: "#3e4557", lidBot: "#262b38",
                lidInnerTop: "#1c202a", lidInnerBot: "#0f1118",
                innerTray: "#141820", innerRim: "#525c72", wellBg: "#080a0f",
                hinge: "#697690", led: root.accentColor.toString(), ledW: 10, ledH: 4, ledY: 17,
                seamColor: "rgba(255,255,255,0.18)",
                auraHex: root.accentColor.toString(),
                isLight: false,
                budSpread: 38, budLiftDist: 60
            }
        }
    }

    readonly property color auraColor: Qt.color(root.spec.auraHex || root.accentColor.toString())
    readonly property real baseY: 196
    readonly property real hingeY: root.baseY - (root.spec.h - root.spec.lidH)

    // ── GPU-ANIMATED CHOREOGRAPHY PROPERTIES (0..1) ─────────────────────────
    property real caseEnter: 0
    property real lidOpen: 0
    property real budLiftL: 0
    property real budLiftR: 0
    property real bobL: 0
    property real bobR: 0
    property real waveT1: 0
    property real waveT2: 0.5
    property real sheenX: -1

    function repaintTextures(): void {
        auraCanvas.requestPaint()
        if (root.isMax) {
            maxHeadbandCanvas.requestPaint()
            maxLeftCupCanvas.requestPaint()
            maxRightCupCanvas.requestPaint()
            maxSmartCaseCanvas.requestPaint()
        } else {
            lidBackCanvas.requestPaint()
            cradleCanvas.requestPaint()
            leftBudCanvas.requestPaint()
            rightBudCanvas.requestPaint()
            caseBodyCanvas.requestPaint()
            ledHaloCanvas.requestPaint()
            lidFrontCanvas.requestPaint()
        }
    }

    function trigger(): void {
        introAnim.stop()
        if (!Theme.lively) {
            root.caseEnter = 1
            root.lidOpen = 1
            root.budLiftL = 1
            root.budLiftR = 1
            root.sheenX = 1.4
            return
        }
        root.caseEnter = 0
        root.lidOpen = 0
        root.budLiftL = 0
        root.budLiftR = 0
        root.sheenX = -1
        introAnim.restart()
    }

    onModelIdChanged: {
        root.repaintTextures()
    }
    onPlaySeqChanged: {
        root.repaintTextures()
        root.trigger()
    }
    onActiveChanged: {
        if (root.active) {
            root.repaintTextures()
            root.trigger()
        } else {
            introAnim.stop()
        }
    }

    Component.onCompleted: {
        root.repaintTextures()
        if (root.active)
            root.trigger()
    }

    // ── NATIVE GPU SCENE-GRAPH ANIMATIONS (165Hz VSYNC LOCKED) ──────────────

    ParallelAnimation {
        id: introAnim

        // 1. Case / headphones glide smoothly into frame
        NumberAnimation {
            target: root; property: "caseEnter"
            from: 0; to: 1; duration: 440
            easing.type: Easing.OutBack; easing.overshoot: 1.08
        }

        // 2. Lid flips open / Smart Case glides away
        SequentialAnimation {
            PauseAnimation { duration: 190 }
            NumberAnimation {
                target: root; property: "lidOpen"
                from: 0; to: 1; duration: 560
                easing.type: Easing.OutCubic
            }
        }

        // 3a. Left earbud rises out of its charging well
        SequentialAnimation {
            PauseAnimation { duration: 470 }
            NumberAnimation {
                target: root; property: "budLiftL"
                from: 0; to: 1; duration: 700
                easing.type: Easing.OutBack; easing.overshoot: 1.10
            }
        }

        // 3b. Right earbud rises staggered by 80ms
        SequentialAnimation {
            PauseAnimation { duration: 550 }
            NumberAnimation {
                target: root; property: "budLiftR"
                from: 0; to: 1; duration: 700
                easing.type: Easing.OutBack; easing.overshoot: 1.10
            }
        }

        // 4. Specular reflection sweep
        SequentialAnimation {
            PauseAnimation { duration: 860 }
            NumberAnimation {
                target: root; property: "sheenX"
                from: -0.6; to: 1.6; duration: 720
                easing.type: Easing.InOutQuad
            }
        }
    }

    // Continuous smooth GPU levitation bobbing (left & right slightly out of phase)
    SequentialAnimation on bobL {
        running: root.active && root.visible && Theme.lively
        loops: Animation.Infinite
        NumberAnimation { from: -3.2; to: 3.2; duration: 1650; easing.type: Easing.InOutSine }
        NumberAnimation { from: 3.2; to: -3.2; duration: 1650; easing.type: Easing.InOutSine }
    }

    SequentialAnimation on bobR {
        running: root.active && root.visible && Theme.lively
        loops: Animation.Infinite
        NumberAnimation { from: 2.6; to: -3.2; duration: 1450; easing.type: Easing.InOutSine }
        NumberAnimation { from: -3.2; to: 3.2; duration: 1650; easing.type: Easing.InOutSine }
        NumberAnimation { from: 3.2; to: 2.6; duration: 200; easing.type: Easing.InOutSine }
    }

    // Continuous GPU acoustic pulse rings
    NumberAnimation on waveT1 {
        from: 0; to: 1; duration: 3000
        loops: Animation.Infinite
        running: root.active && root.visible && Theme.lively
    }

    SequentialAnimation on waveT2 {
        loops: Animation.Infinite
        running: root.active && root.visible && Theme.lively
        NumberAnimation { from: 0.5; to: 1; duration: 1500 }
        NumberAnimation { from: 0; to: 0.5; duration: 1500 }
    }

    // ── SHARED CANVAS DRAWING UTILITIES (CALLED ONLY ON MODEL CHANGE) ───────

    function rrect(ctx, x, y, w, h, r) {
        const rr = Math.max(0, Math.min(r, w * 0.5, h * 0.5))
        ctx.beginPath()
        ctx.moveTo(x + rr, y)
        ctx.arcTo(x + w, y, x + w, y + h, rr)
        ctx.arcTo(x + w, y + h, x, y + h, rr)
        ctx.arcTo(x, y + h, x, y, rr)
        ctx.arcTo(x, y, x + w, y, rr)
        ctx.closePath()
    }

    function rrectTop(ctx, x, y, w, h, rTop, rBot) {
        const rt = Math.max(0, Math.min(rTop, w * 0.5, h * 0.5))
        const rb = Math.max(0, Math.min(rBot, w * 0.5, h * 0.5))
        ctx.beginPath()
        ctx.moveTo(x + rt, y)
        ctx.arcTo(x + w, y, x + w, y + h, rt)
        ctx.arcTo(x + w, y + h, x, y + h, rb)
        ctx.arcTo(x, y + h, x, y, rb)
        ctx.arcTo(x, y, x + w, y, rt)
        ctx.closePath()
    }

    function drawEllipse(ctx, cx, cy, rx, ry) {
        ctx.beginPath()
        ctx.ellipse(cx - rx, cy - ry, rx * 2, ry * 2)
        ctx.closePath()
    }

    function hexToRgba(hex, alpha) {
        const c = Qt.color(hex)
        return `rgba(${Math.round(c.r * 255)}, ${Math.round(c.g * 255)}, ${Math.round(c.b * 255)}, ${alpha})`
    }

    function drawMicroMesh(ctx, cx, cy, rx, ry, dotColor, step) {
        ctx.fillStyle = dotColor
        const invRx2 = 1.0 / Math.max(0.01, rx * rx)
        const invRy2 = 1.0 / Math.max(0.01, ry * ry)
        for (let y = cy - ry; y <= cy + ry; y += step) {
            const dy2 = (y - cy) * (y - cy) * invRy2
            for (let x = cx - rx; x <= cx + rx; x += step) {
                const dx2 = (x - cx) * (x - cx) * invRx2
                if (dx2 + dy2 <= 0.82) {
                    ctx.beginPath()
                    ctx.arc(x, y, 0.52, 0, Math.PI * 2)
                    ctx.fill()
                }
            }
        }
    }

    function paintEarbud(ctx, model, side) {
        // Painted ONCE into an 88x88 (2x supersampled) texture centered at (44, 44)
        ctx.save()
        ctx.translate(44, 44)
        ctx.scale(side, 1)

        if (model === "airpods") {
            paintAirPodsProBud(ctx)
        } else if (model === "yandex-drops") {
            paintYandexDropsBud(ctx)
        } else if (model === "sony-xm3") {
            paintSonyXm3Bud(ctx)
        } else if (model === "sony-xm4") {
            paintSonyXm4Bud(ctx)
        } else if (model === "sony-xm5") {
            paintSonyXm5Bud(ctx)
        } else {
            paintGenericBud(ctx)
        }
        ctx.restore()
    }

    // 1) Apple AirPods Pro 2
    function paintAirPodsProBud(ctx) {
        ctx.shadowColor = "rgba(0,0,0,0.40)"
        ctx.shadowBlur = 10
        ctx.shadowOffsetY = 5

        ctx.save()
        ctx.rotate(0.06)
        ctx.beginPath()
        ctx.moveTo(-3.8, 3)
        ctx.lineTo(4.6, 3)
        ctx.lineTo(3.6, 30.5)
        ctx.quadraticCurveTo(0.2, 33.8, -3.4, 30.5)
        ctx.closePath()
        const stemGrad = ctx.createLinearGradient(-5, 0, 6, 0)
        stemGrad.addColorStop(0, "#ffffff")
        stemGrad.addColorStop(0.52, "#edf1f7")
        stemGrad.addColorStop(0.85, "#cfd6e3")
        stemGrad.addColorStop(1, "#e6ebf3")
        ctx.fillStyle = stemGrad
        ctx.fill()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        root.rrect(ctx, -3.3, 28.4, 6.8, 3.2, 1.5)
        const chromeGrad = ctx.createLinearGradient(-3.5, 0, 3.5, 0)
        chromeGrad.addColorStop(0, "#8f99a8")
        chromeGrad.addColorStop(0.45, "#f5f8fc")
        chromeGrad.addColorStop(0.7, "#aeb7c6")
        chromeGrad.addColorStop(1, "#7c8696")
        ctx.fillStyle = chromeGrad
        ctx.fill()
        ctx.fillStyle = "#48505e"
        ctx.fillRect(-0.4, 28.5, 0.9, 3.0)

        root.rrect(ctx, -1.6, 12.5, 2.4, 10.5, 1.2)
        ctx.fillStyle = "rgba(155, 166, 184, 0.42)"
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.75)"
        ctx.lineWidth = 0.5
        ctx.stroke()
        ctx.restore()

        ctx.shadowColor = "rgba(0,0,0,0.32)"
        ctx.shadowBlur = 8
        ctx.shadowOffsetY = 4
        const headGrad = ctx.createRadialGradient(-3, -11, 2, -1, -3, 19)
        headGrad.addColorStop(0, "#ffffff")
        headGrad.addColorStop(0.52, "#f2f5fa")
        headGrad.addColorStop(0.84, "#d3dae6")
        headGrad.addColorStop(1, "#b8c1d1")
        ctx.fillStyle = headGrad
        ctx.beginPath()
        ctx.moveTo(1, -17)
        ctx.bezierCurveTo(13, -17, 14, -2, 8, 6.5)
        ctx.bezierCurveTo(2, 11.5, -12, 9.5, -14.5, -1)
        ctx.bezierCurveTo(-16, -11, -8, -17, 1, -17)
        ctx.closePath()
        ctx.fill()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        ctx.strokeStyle = "rgba(145, 156, 175, 0.34)"
        ctx.lineWidth = 0.85
        ctx.beginPath()
        ctx.arc(-5, -3, 10.5, -1.3, 1.2)
        ctx.stroke()

        // Multi-layered translucent-white silicone ear tip
        ctx.save()
        ctx.translate(-14.2, -4.5)
        ctx.rotate(-0.18)
        ctx.fillStyle = "#2b303a"
        root.drawEllipse(ctx, -1.0, 0, 2.5, 4.6)
        ctx.fill()
        const tipGrad = ctx.createRadialGradient(-3, -3, 1, -2, 0, 10)
        tipGrad.addColorStop(0, "rgba(255, 255, 255, 0.98)")
        tipGrad.addColorStop(0.65, "rgba(232, 238, 246, 0.92)")
        tipGrad.addColorStop(1, "rgba(195, 204, 218, 0.90)")
        ctx.fillStyle = tipGrad
        ctx.beginPath()
        ctx.moveTo(1.5, -5.2)
        ctx.bezierCurveTo(-4.5, -10.2, -9.2, -6.2, -8.8, 0)
        ctx.bezierCurveTo(-9.2, 6.2, -4.5, 10.2, 1.5, 5.2)
        ctx.closePath()
        ctx.fill()
        ctx.strokeStyle = "rgba(145, 158, 176, 0.42)"
        ctx.lineWidth = 0.8
        ctx.stroke()
        ctx.strokeStyle = "rgba(255,255,255,0.85)"
        ctx.lineWidth = 0.9
        ctx.beginPath()
        ctx.arc(-3.5, 0, 5.2, -1.1, 1.1)
        ctx.stroke()
        ctx.restore()

        // Curved black outer acoustic mesh vent
        ctx.save()
        ctx.translate(4.8, -8.2)
        ctx.rotate(0.45)
        root.rrect(ctx, -4.8, -2.0, 9.6, 4.0, 2.0)
        ctx.fillStyle = "#181b22"
        ctx.fill()
        root.drawMicroMesh(ctx, 0, 0, 4.2, 1.5, "rgba(120, 130, 148, 0.58)", 1.5)
        ctx.restore()

        // Upper vent & skin-detect optical sensor
        root.rrect(ctx, -3.5, -13.5, 5.4, 2.2, 1.1)
        ctx.fillStyle = "#1e222b"
        ctx.fill()

        ctx.fillStyle = "#181b22"
        root.drawEllipse(ctx, -6.5, -1.0, 2.3, 3.0)
        ctx.fill()
        ctx.fillStyle = "rgba(95, 115, 150, 0.45)"
        ctx.beginPath()
        ctx.arc(-6.9, -1.8, 0.8, 0, Math.PI * 2)
        ctx.fill()

        ctx.fillStyle = "rgba(255,255,255,0.78)"
        root.drawEllipse(ctx, -1.2, -10.5, 5.2, 2.1)
        ctx.fill()
    }

    // 2) Yandex Drops
    function paintYandexDropsBud(ctx) {
        ctx.shadowColor = "rgba(0,0,0,0.48)"
        ctx.shadowBlur = 10
        ctx.shadowOffsetY = 5

        ctx.save()
        ctx.rotate(0.11)
        ctx.beginPath()
        ctx.moveTo(-3.8, 2)
        ctx.lineTo(4.0, 2)
        ctx.lineTo(3.3, 25.5)
        ctx.quadraticCurveTo(0.1, 28.2, -3.1, 25.5)
        ctx.closePath()
        const stemGrad = ctx.createLinearGradient(-4, 2, 5, 26)
        stemGrad.addColorStop(0, "#4c4768")
        stemGrad.addColorStop(0.55, "#28253a")
        stemGrad.addColorStop(1, "#161422")
        ctx.fillStyle = stemGrad
        ctx.fill()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        root.rrect(ctx, -3.1, 22.8, 6.4, 3.6, 1.8)
        const capGrad = ctx.createLinearGradient(-3.2, 0, 3.2, 0)
        capGrad.addColorStop(0, "#7c6ac8")
        capGrad.addColorStop(0.45, "#e6ddff")
        capGrad.addColorStop(0.75, "#a795f2")
        capGrad.addColorStop(1, "#5c4ca6")
        ctx.fillStyle = capGrad
        ctx.fill()

        root.rrect(ctx, -0.9, 10, 1.6, 9, 0.8)
        ctx.fillStyle = "rgba(198, 182, 255, 0.22)"
        ctx.fill()
        ctx.restore()

        ctx.shadowColor = "rgba(0,0,0,0.42)"
        ctx.shadowBlur = 9
        ctx.shadowOffsetY = 4
        const bodyGrad = ctx.createRadialGradient(-3, -11, 2, 0, -2, 20)
        bodyGrad.addColorStop(0, "#5e5782")
        bodyGrad.addColorStop(0.48, "#302c46")
        bodyGrad.addColorStop(0.84, "#1a1828")
        bodyGrad.addColorStop(1, "#100e19")
        ctx.fillStyle = bodyGrad
        ctx.beginPath()
        ctx.moveTo(0.5, -18)
        ctx.bezierCurveTo(14, -18, 15.5, 0, 6, 8.8)
        ctx.bezierCurveTo(-3, 13.5, -14.5, 7, -15, -3.5)
        ctx.bezierCurveTo(-15.2, -13.5, -8.5, -18, 0.5, -18)
        ctx.closePath()
        ctx.fill()
        ctx.strokeStyle = "rgba(196, 180, 255, 0.34)"
        ctx.lineWidth = 0.95
        ctx.stroke()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        ctx.save()
        ctx.translate(-14.6, -3.2)
        ctx.rotate(-0.16)
        ctx.fillStyle = "#12101a"
        root.rrect(ctx, -2.5, -3.5, 4.5, 7, 2)
        ctx.fill()
        const tipGrad = ctx.createRadialGradient(-3, -2, 1, -3, 0, 9)
        tipGrad.addColorStop(0, "#3d3952")
        tipGrad.addColorStop(0.65, "#1f1d2c")
        tipGrad.addColorStop(1, "#100f18")
        ctx.fillStyle = tipGrad
        ctx.beginPath()
        ctx.moveTo(1.2, -4.8)
        ctx.bezierCurveTo(-4.2, -9.5, -8.8, -5.6, -8.4, 0)
        ctx.bezierCurveTo(-8.8, 5.6, -4.2, 9.5, 1.2, 4.8)
        ctx.closePath()
        ctx.fill()
        ctx.strokeStyle = "rgba(182, 166, 245, 0.28)"
        ctx.lineWidth = 0.8
        ctx.stroke()
        ctx.restore()

        const facetGrad = ctx.createLinearGradient(-3, -13, 9, 4)
        facetGrad.addColorStop(0, "#4a4469")
        facetGrad.addColorStop(0.55, "#262338")
        facetGrad.addColorStop(1, "#181626")
        ctx.fillStyle = facetGrad
        root.drawEllipse(ctx, 2.8, -5.2, 6.4, 7.6)
        ctx.fill()
        ctx.strokeStyle = "rgba(196, 178, 255, 0.68)"
        ctx.lineWidth = 1.25
        ctx.stroke()

        root.rrect(ctx, -3.5, -14.2, 5.6, 2.1, 1.05)
        ctx.fillStyle = "#100f18"
        ctx.fill()
        root.drawMicroMesh(ctx, -0.7, -13.15, 2.4, 0.8, "rgba(188, 174, 245, 0.50)", 1.3)

        ctx.fillStyle = "rgba(242, 236, 255, 0.42)"
        root.drawEllipse(ctx, 1.2, -11.5, 5.2, 2.0)
        ctx.fill()
    }

    // 3) Sony WF-1000XM3
    function paintSonyXm3Bud(ctx) {
        ctx.shadowColor = "rgba(0,0,0,0.52)"
        ctx.shadowBlur = 10
        ctx.shadowOffsetY = 5

        ctx.save()
        ctx.translate(-14.2, 3.2)
        ctx.rotate(0.28)
        const tipGrad = ctx.createRadialGradient(-3, -2, 1, -2, 0, 9.5)
        tipGrad.addColorStop(0, "#37373d")
        tipGrad.addColorStop(0.65, "#1b1b20")
        tipGrad.addColorStop(1, "#0d0d10")
        ctx.fillStyle = tipGrad
        ctx.beginPath()
        ctx.moveTo(1.5, -5.0)
        ctx.bezierCurveTo(-4.5, -9.8, -9.2, -5.8, -8.8, 0)
        ctx.bezierCurveTo(-9.2, 5.8, -4.5, 9.8, 1.5, 5.0)
        ctx.closePath()
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.14)"
        ctx.lineWidth = 0.8
        ctx.stroke()
        ctx.restore()

        ctx.save()
        ctx.rotate(-0.22)
        root.rrect(ctx, -12, -21, 25, 43, 12.5)
        const bodyGrad = ctx.createLinearGradient(-12, -21, 13, 22)
        bodyGrad.addColorStop(0, "#404047")
        bodyGrad.addColorStop(0.45, "#232328")
        bodyGrad.addColorStop(0.85, "#131317")
        bodyGrad.addColorStop(1, "#1e1e23")
        ctx.fillStyle = bodyGrad
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.13)"
        ctx.lineWidth = 0.95
        ctx.stroke()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        root.rrect(ctx, -9.8, -18.8, 20.6, 38.6, 10.3)
        ctx.strokeStyle = "rgba(0,0,0,0.45)"
        ctx.lineWidth = 1.0
        ctx.stroke()

        const padGrad = ctx.createRadialGradient(-1, -9.5, 1, 0.8, -8.0, 9.0)
        padGrad.addColorStop(0, "#383840")
        padGrad.addColorStop(0.7, "#1f1f24")
        padGrad.addColorStop(1, "#141418")
        ctx.fillStyle = padGrad
        ctx.beginPath()
        ctx.arc(0.8, -8.2, 7.6, 0, Math.PI * 2)
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.13)"
        ctx.lineWidth = 0.9
        ctx.stroke()

        ctx.strokeStyle = "rgba(220, 172, 130, 0.20)"
        ctx.lineWidth = 0.6
        ctx.beginPath()
        ctx.arc(0.8, -8.2, 5.4, 0, Math.PI * 2)
        ctx.stroke()

        const copGrad = ctx.createLinearGradient(-5.5, 4, 7.5, 12)
        copGrad.addColorStop(0, "#f5cea8")
        copGrad.addColorStop(0.5, "#cf9b70")
        copGrad.addColorStop(1, "#8c613e")
        root.rrect(ctx, -5.2, 4.8, 12.2, 6.8, 3.4)
        ctx.fillStyle = "#121114"
        ctx.fill()
        ctx.strokeStyle = copGrad
        ctx.lineWidth = 2.0
        ctx.stroke()

        root.drawMicroMesh(ctx, 0.9, 8.2, 4.4, 2.0, "rgba(180, 145, 115, 0.58)", 1.5)

        const btGlow = ctx.createRadialGradient(0.9, 16.5, 0.4, 0.9, 16.5, 4.5)
        btGlow.addColorStop(0, "rgba(96, 165, 250, 0.95)")
        btGlow.addColorStop(1, "rgba(96, 165, 250, 0)")
        ctx.fillStyle = btGlow
        ctx.fillRect(-4, 12, 10, 9)
        ctx.fillStyle = "#93c5fd"
        ctx.beginPath()
        ctx.arc(0.9, 16.5, 1.35, 0, Math.PI * 2)
        ctx.fill()

        ctx.fillStyle = "rgba(255, 236, 218, 0.30)"
        root.drawEllipse(ctx, -3.2, -15, 4.2, 1.7)
        ctx.fill()
        ctx.restore()
    }

    // 4) Sony WF-1000XM4
    function paintSonyXm4Bud(ctx) {
        ctx.shadowColor = "rgba(0,0,0,0.52)"
        ctx.shadowBlur = 10
        ctx.shadowOffsetY = 5

        ctx.save()
        ctx.translate(-14.8, 2.0)
        ctx.rotate(0.12)
        const foamGrad = ctx.createRadialGradient(-2, -2, 1, -2, 0, 10)
        foamGrad.addColorStop(0, "#2f2f35")
        foamGrad.addColorStop(0.7, "#1a1a1f")
        foamGrad.addColorStop(1, "#0d0d10")
        ctx.fillStyle = foamGrad
        root.rrect(ctx, -9.2, -8.2, 11.2, 16.4, 5.2)
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.10)"
        ctx.lineWidth = 0.8
        ctx.stroke()
        ctx.restore()

        const bodyGrad = ctx.createRadialGradient(-2, -10, 2, 1, 0, 22)
        bodyGrad.addColorStop(0, "#42424a")
        bodyGrad.addColorStop(0.50, "#24242a")
        bodyGrad.addColorStop(0.86, "#131317")
        bodyGrad.addColorStop(1, "#0c0c0f")
        ctx.fillStyle = bodyGrad
        ctx.beginPath()
        ctx.moveTo(0.5, -18.5)
        ctx.bezierCurveTo(16.5, -18.5, 18.5, 4.5, 9, 16.5)
        ctx.bezierCurveTo(-1, 22, -14.5, 15.5, -15.5, 1)
        ctx.bezierCurveTo(-16.2, -12, -9.5, -18.5, 0.5, -18.5)
        ctx.closePath()
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.14)"
        ctx.lineWidth = 0.95
        ctx.stroke()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        ctx.strokeStyle = "rgba(0,0,0,0.48)"
        ctx.lineWidth = 1.1
        ctx.beginPath()
        ctx.arc(-1, -1, 13.5, 2.2, 4.2)
        ctx.stroke()

        const touchGrad = ctx.createRadialGradient(-2, -5, 1, -0.5, -2.5, 9.5)
        touchGrad.addColorStop(0, "#35353d")
        touchGrad.addColorStop(1, "#1e1e23")
        ctx.fillStyle = touchGrad
        ctx.beginPath()
        ctx.arc(-0.5, -2.5, 9.0, 0, Math.PI * 2)
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.11)"
        ctx.lineWidth = 0.9
        ctx.stroke()

        // Protruding bronze cylindrical feedforward mic ring
        ctx.fillStyle = "rgba(0,0,0,0.48)"
        ctx.beginPath()
        ctx.arc(9.8, 9.4, 6.2, 0, Math.PI * 2)
        ctx.fill()

        const outerRing = ctx.createLinearGradient(3.5, 2.5, 15.5, 14.5)
        outerRing.addColorStop(0, "#fae0be")
        outerRing.addColorStop(0.38, "#d49f6c")
        outerRing.addColorStop(0.75, "#9c6c41")
        outerRing.addColorStop(1, "#6b4728")
        ctx.fillStyle = outerRing
        ctx.beginPath()
        ctx.arc(9.4, 8.4, 6.0, 0, Math.PI * 2)
        ctx.fill()

        ctx.strokeStyle = "rgba(255, 240, 218, 0.72)"
        ctx.lineWidth = 0.7
        ctx.beginPath()
        ctx.arc(9.4, 8.4, 4.8, 0, Math.PI * 2)
        ctx.stroke()

        ctx.fillStyle = "#151210"
        ctx.beginPath()
        ctx.arc(9.4, 8.4, 3.6, 0, Math.PI * 2)
        ctx.fill()
        root.drawMicroMesh(ctx, 9.4, 8.4, 3.1, 3.1, "rgba(195, 152, 108, 0.62)", 1.4)

        ctx.fillStyle = "rgba(255, 246, 232, 0.72)"
        ctx.beginPath()
        ctx.arc(7.1, 6.1, 1.45, 0, Math.PI * 2)
        ctx.fill()
    }

    // 5) Sony WF-1000XM5
    function paintSonyXm5Bud(ctx) {
        ctx.shadowColor = "rgba(0,0,0,0.52)"
        ctx.shadowBlur = 10
        ctx.shadowOffsetY = 5

        ctx.save()
        ctx.translate(-13.6, 1.6)
        ctx.rotate(0.10)
        const tipGrad = ctx.createRadialGradient(-2, -1.5, 1, -2, 0, 8.5)
        tipGrad.addColorStop(0, "#2f3138")
        tipGrad.addColorStop(1, "#0d0e11")
        ctx.fillStyle = tipGrad
        root.rrect(ctx, -8.2, -7.2, 9.8, 14.4, 4.6)
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.11)"
        ctx.lineWidth = 0.75
        ctx.stroke()
        ctx.restore()

        const glossyGrad = ctx.createRadialGradient(-4.5, -11, 1, 0, 0, 21)
        glossyGrad.addColorStop(0, "#666d80")
        glossyGrad.addColorStop(0.24, "#2c303b")
        glossyGrad.addColorStop(0.58, "#101218")
        glossyGrad.addColorStop(0.86, "#08090c")
        glossyGrad.addColorStop(1, "#2a2e38")
        ctx.fillStyle = glossyGrad
        ctx.beginPath()
        ctx.moveTo(0.2, -16.8)
        ctx.bezierCurveTo(14.8, -16.8, 16.4, 3.2, 7.6, 14.8)
        ctx.bezierCurveTo(-1, 19.8, -13.2, 13.8, -14.2, 0.2)
        ctx.bezierCurveTo(-14.6, -11, -8.6, -16.8, 0.2, -16.8)
        ctx.closePath()
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.22)"
        ctx.lineWidth = 0.95
        ctx.stroke()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        ctx.strokeStyle = "rgba(255, 255, 255, 0.62)"
        ctx.lineWidth = 1.9
        ctx.lineCap = "round"
        ctx.beginPath()
        ctx.arc(-0.5, -1.0, 13.4, -2.42, -0.92)
        ctx.stroke()

        ctx.strokeStyle = "rgba(255, 255, 255, 0.16)"
        ctx.lineWidth = 1.2
        ctx.beginPath()
        ctx.arc(0.5, 0.5, 13.0, 0.55, 1.55)
        ctx.stroke()

        const faceGrad = ctx.createLinearGradient(-7, -10, 8, 8)
        faceGrad.addColorStop(0, "#2b2d35")
        faceGrad.addColorStop(1, "#181a20")
        ctx.fillStyle = faceGrad
        root.drawEllipse(ctx, 0.2, -1.4, 8.2, 9.5)
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.09)"
        ctx.lineWidth = 0.8
        ctx.stroke()

        const goldGrad = ctx.createLinearGradient(4.5, 2.5, 11.5, 9.5)
        goldGrad.addColorStop(0, "#f5dfb8")
        goldGrad.addColorStop(0.5, "#d8bc8e")
        goldGrad.addColorStop(1, "#9a8158")
        ctx.fillStyle = goldGrad
        ctx.beginPath()
        ctx.arc(8.2, 5.8, 3.8, 0, Math.PI * 2)
        ctx.fill()
        ctx.fillStyle = "#141210"
        ctx.beginPath()
        ctx.arc(8.2, 5.8, 2.4, 0, Math.PI * 2)
        ctx.fill()
        root.drawMicroMesh(ctx, 8.2, 5.8, 2.0, 2.0, "rgba(220, 194, 148, 0.68)", 1.2)

        ctx.save()
        ctx.translate(4.8, -11.4)
        ctx.rotate(0.42)
        root.rrect(ctx, -3.5, -1.2, 7.0, 2.4, 1.2)
        ctx.fillStyle = goldGrad
        ctx.fill()
        root.rrect(ctx, -2.5, -0.55, 5.0, 1.1, 0.55)
        ctx.fillStyle = "#171512"
        ctx.fill()
        ctx.restore()
    }

    // 6) Generic modern earbud
    function paintGenericBud(ctx) {
        ctx.shadowColor = "rgba(0,0,0,0.45)"
        ctx.shadowBlur = 10
        ctx.shadowOffsetY = 5

        root.rrect(ctx, -3.6, 3, 7.2, 25, 3.6)
        const stGrad = ctx.createLinearGradient(-4, 0, 4, 0)
        stGrad.addColorStop(0, "#3b4254")
        stGrad.addColorStop(1, "#1e222c")
        ctx.fillStyle = stGrad
        ctx.fill()

        const headGrad = ctx.createRadialGradient(-3, -9, 2, 0, -3, 16)
        headGrad.addColorStop(0, "#505a72")
        headGrad.addColorStop(1, "#1c202b")
        ctx.fillStyle = headGrad
        root.drawEllipse(ctx, -1, -4, 13, 11.8)
        ctx.fill()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0
        ctx.fillStyle = root.accentColor.toString()
        ctx.beginPath()
        ctx.arc(2.5, -4, 2.8, 0, Math.PI * 2)
        ctx.fill()
    }

    // AirPods Max single earcup painter (dir: -1 left, +1 right)
    function paintMaxCup(ctx, dir) {
        ctx.save()
        ctx.translate(48, 55)

        // Plush sculpted memory-foam ear cushion (inward side)
        ctx.shadowColor = "rgba(0,0,0,0.48)"
        ctx.shadowBlur = 12
        ctx.shadowOffsetY = 5
        const cushX = dir === -1 ? 4 : -24
        const cushGrad = ctx.createLinearGradient(cushX, 0, cushX + 20, 0)
        if (dir === -1) {
            cushGrad.addColorStop(0, "#23262f")
            cushGrad.addColorStop(0.55, "#424856")
            cushGrad.addColorStop(1, "#292d36")
        } else {
            cushGrad.addColorStop(0, "#292d36")
            cushGrad.addColorStop(0.45, "#424856")
            cushGrad.addColorStop(1, "#23262f")
        }
        ctx.fillStyle = cushGrad
        root.rrect(ctx, cushX, -35, 20, 70, 10)
        ctx.fill()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        ctx.fillStyle = "#161920"
        root.rrect(ctx, dir === -1 ? 15 : -21, -24, 6, 48, 3)
        ctx.fill()

        // Brushed anodized aluminum oval shell
        const cupW = 31
        const cupX = dir === -1 ? -cupW + 8 : -8
        ctx.shadowColor = "rgba(0,0,0,0.38)"
        ctx.shadowBlur = 9
        ctx.shadowOffsetY = 5
        const cupGrad = ctx.createLinearGradient(cupX, -36, cupX + cupW, 36)
        cupGrad.addColorStop(0, "#e9eef5")
        cupGrad.addColorStop(0.35, "#c5cdd9")
        cupGrad.addColorStop(0.75, "#929bab")
        cupGrad.addColorStop(1, "#747d8d")
        ctx.fillStyle = cupGrad
        root.rrect(ctx, cupX, -37, cupW, 74, 14.5)
        ctx.fill()

        ctx.shadowBlur = 0
        ctx.shadowOffsetY = 0

        // Curvature specular reflection
        const refGrad = ctx.createLinearGradient(cupX, 0, cupX + cupW, 0)
        refGrad.addColorStop(0, "rgba(255,255,255,0.42)")
        refGrad.addColorStop(0.28, "rgba(255,255,255,0.08)")
        refGrad.addColorStop(0.75, "rgba(0,0,0,0.14)")
        refGrad.addColorStop(1, "rgba(255,255,255,0.22)")
        ctx.fillStyle = refGrad
        root.rrect(ctx, cupX, -37, cupW, 74, 14.5)
        ctx.fill()

        ctx.strokeStyle = "rgba(255,255,255,0.62)"
        ctx.lineWidth = 1.15
        ctx.stroke()

        // Acoustic mic slit near bottom
        root.rrect(ctx, cupX + cupW * 0.36, 26.5, cupW * 0.28, 2.0, 1.0)
        ctx.fillStyle = "rgba(45, 52, 66, 0.55)"
        ctx.fill()

        // Right earcup: knurled Digital Crown + Noise Control button
        if (dir === 1) {
            const crownX = cupX + cupW * 0.44
            root.rrect(ctx, crownX, -42.5, 9.5, 6.2, 2.4)
            const crownGrad = ctx.createLinearGradient(crownX, -43, crownX + 9.5, -36)
            crownGrad.addColorStop(0, "#ffffff")
            crownGrad.addColorStop(0.5, "#c5cdd9")
            crownGrad.addColorStop(1, "#7b8494")
            ctx.fillStyle = crownGrad
            ctx.fill()
            ctx.strokeStyle = "rgba(65, 72, 86, 0.45)"
            ctx.lineWidth = 0.7
            ctx.stroke()
            ctx.strokeStyle = "rgba(70, 78, 92, 0.42)"
            ctx.lineWidth = 0.65
            for (let kx = crownX + 2.2; kx <= crownX + 7.5; kx += 1.7) {
                ctx.beginPath()
                ctx.moveTo(kx, -42.0)
                ctx.lineTo(kx, -36.8)
                ctx.stroke()
            }

            root.rrect(ctx, cupX + cupW * 0.08, -40.2, 8.0, 3.6, 1.8)
            ctx.fillStyle = "#c9d1de"
            ctx.fill()
            ctx.strokeStyle = "rgba(255,255,255,0.6)"
            ctx.lineWidth = 0.6
            ctx.stroke()
        }
        ctx.restore()
    }

    // ── SCALED LOGICAL 320x220 GPU STAGE ────────────────────────────────────

    Item {
        id: stage
        width: 320
        height: 220
        anchors.centerIn: parent
        scale: Math.min(root.width / 320, root.height / 220)

        // 0. STATIC RADIAL AURA + FLOOR GLOW (painted once per model, pulsed on GPU!)
        Canvas {
            id: auraCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.smooth: true
            opacity: Math.min(1, root.caseEnter * 1.2) * (0.72 + 0.28 * Math.max(root.budLiftL, root.budLiftR))
            scale: 0.94 + 0.08 * Math.max(root.budLiftL, root.budLiftR)

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const col = root.spec.auraHex || root.accentColor.toString()

                const grad = ctx.createRadialGradient(160, 110, 10, 160, 110, 115)
                grad.addColorStop(0, root.hexToRgba(col, 0.30))
                grad.addColorStop(0.55, root.hexToRgba(col, 0.10))
                grad.addColorStop(1, root.hexToRgba(col, 0))
                ctx.fillStyle = grad
                ctx.fillRect(0, 0, 320, 220)

                const floorGrad = ctx.createRadialGradient(160, 202, 8, 160, 202, 105)
                floorGrad.addColorStop(0, root.hexToRgba(col, 0.11))
                floorGrad.addColorStop(1, root.hexToRgba(col, 0))
                ctx.fillStyle = floorGrad
                root.drawEllipse(ctx, 160, 202, 105, 14)
                ctx.fill()
            }
        }

        // 0b. GPU CONCENTRIC ACOUSTIC PULSE ELLIPSES (static ring texture scaled on GPU at 165Hz!)
        Repeater {
            model: [0, 1]
            Canvas {
                id: pulseRing
                required property int index
                readonly property real t: index === 0 ? root.waveT1 : root.waveT2
                readonly property real liftAmt: Math.max(0, (Math.max(root.budLiftL, root.budLiftR) - 0.32) / 0.68)
                readonly property color ringColor: root.auraColor

                width: 240
                height: 146
                x: 160 - width * 0.5
                y: 84 - height * 0.5
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                visible: liftAmt > 0.01
                scale: 0.44 + t * 0.60
                opacity: Math.sin(Math.PI * t) * 0.28 * liftAmt

                onRingColorChanged: requestPaint()
                Component.onCompleted: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.strokeStyle = root.auraColor.toString()
                    ctx.lineWidth = 1.6
                    root.drawEllipse(ctx, width * 0.5, height * 0.5, width * 0.48, height * 0.48)
                    ctx.stroke()
                }
            }
        }

        // ── TWS LAYERED GPU SCENE ───────────────────────────────────────────

        Item {
            id: twsStage
            anchors.fill: parent
            visible: !root.isMax
            opacity: Math.min(1, root.caseEnter * 1.45)
            y: (1 - root.caseEnter) * 34 + Math.max(root.budLiftL, root.budLiftR) * 14
            scale: 0.86 + root.caseEnter * 0.14
            transformOrigin: Item.Center

            // Layer 1: Opened lid concave interior + chrome hinge (painted ONCE!)
            Canvas {
                id: lidBackCanvas
                anchors.fill: parent
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                visible: root.lidOpen > 0.34
                transform: Scale {
                    origin.x: 160
                    origin.y: root.hingeY
                    yScale: Math.max(0.001, Math.min(1, (root.lidOpen - 0.34) / 0.66))
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const s = root.spec
                    const cx = 160
                    const caseX = cx - s.w * 0.5
                    const hy = root.hingeY
                    const openH = s.lidH + 17

                    root.rrectTop(ctx, caseX + 2, hy - openH, s.w - 4, openH + 6, s.r * 0.92, 6)
                    const lidBackGrad = ctx.createLinearGradient(caseX, hy - openH, caseX + s.w, hy)
                    lidBackGrad.addColorStop(0, s.lidTop)
                    lidBackGrad.addColorStop(0.5, s.lidBot)
                    lidBackGrad.addColorStop(1, s.lidTop)
                    ctx.fillStyle = lidBackGrad
                    ctx.fill()
                    ctx.strokeStyle = s.seamColor
                    ctx.lineWidth = 1.0
                    ctx.stroke()

                    // Concave interior cavity
                    root.rrectTop(ctx, caseX + 7.5, hy - openH + 5, s.w - 15, openH - 4, s.r * 0.72, 4)
                    const inLidGrad = ctx.createLinearGradient(0, hy - openH + 5, 0, hy)
                    inLidGrad.addColorStop(0, s.lidInnerTop)
                    inLidGrad.addColorStop(1, s.lidInnerBot)
                    ctx.fillStyle = inLidGrad
                    ctx.fill()

                    // Inner bud-head depressions
                    ctx.fillStyle = s.isLight ? "rgba(130, 142, 162, 0.22)" : "rgba(0, 0, 0, 0.36)"
                    root.drawEllipse(ctx, cx - s.w * 0.21, hy - openH * 0.45, s.w * 0.13, openH * 0.24)
                    ctx.fill()
                    root.drawEllipse(ctx, cx + s.w * 0.21, hy - openH * 0.45, s.w * 0.13, openH * 0.24)
                    ctx.fill()

                    ctx.strokeStyle = s.isLight ? "rgba(255,255,255,0.85)" : "rgba(255,255,255,0.12)"
                    ctx.lineWidth = 1.0
                    ctx.stroke()

                    // Metallic hinge bar
                    root.rrect(ctx, cx - s.w * 0.22, hy - 4.5, s.w * 0.44, 5.5, 2.5)
                    const hGrad = ctx.createLinearGradient(cx - s.w * 0.22, 0, cx + s.w * 0.22, 0)
                    hGrad.addColorStop(0, s.hinge)
                    hGrad.addColorStop(0.5, s.isLight ? "#eef2f8" : "rgba(255,255,255,0.32)")
                    hGrad.addColorStop(1, s.hinge)
                    ctx.fillStyle = hGrad
                    ctx.fill()
                }
            }

            // Layer 2: Molded charging cradle & gold pogo pins (painted ONCE!)
            Canvas {
                id: cradleCanvas
                anchors.fill: parent
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                visible: root.lidOpen > 0.04
                transform: Scale {
                    origin.x: 160
                    origin.y: root.hingeY + 1
                    yScale: Math.max(0.001, Math.min(1, root.lidOpen * 1.45))
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const s = root.spec
                    const cx = 160
                    const hy = root.hingeY

                    root.drawEllipse(ctx, cx, hy + 1, s.w * 0.48, 15.5)
                    ctx.fillStyle = s.innerTray
                    ctx.fill()
                    ctx.strokeStyle = s.innerRim
                    ctx.lineWidth = 1.2
                    ctx.stroke()

                    ctx.fillStyle = s.wellBg
                    root.drawEllipse(ctx, cx - s.w * 0.215, hy + 2, s.w * 0.145, 9.2)
                    ctx.fill()
                    root.drawEllipse(ctx, cx + s.w * 0.215, hy + 2, s.w * 0.145, 9.2)
                    ctx.fill()

                    // Gold pogo charging pins
                    ctx.fillStyle = "rgba(235, 200, 126, 0.82)"
                    const pinCount = (root.modelId.indexOf("sony-") === 0) ? 3 : 2
                    for (const side of [-1, 1]) {
                        const wx = cx + side * s.w * 0.215
                        for (let p = 0; p < pinCount; p++) {
                            const px = wx + (p - (pinCount - 1) * 0.5) * 4.2
                            ctx.beginPath()
                            ctx.arc(px, hy + 2.5, 1.25, 0, Math.PI * 2)
                            ctx.fill()
                        }
                    }
                }
            }

            // Layer 3: Hardware-clipped emerging Left & Right earbuds (165Hz GPU transforms!)
            Item {
                x: 0
                y: 0
                width: 320
                height: root.hingeY + 14
                clip: true

                Canvas {
                    id: leftBudCanvas
                    width: 88
                    height: 88
                    antialiasing: true
                    layer.enabled: true
                    layer.smooth: true
                    visible: root.lidOpen > 0.12

                    readonly property real inSlotX: root.spec.w * 0.215
                    x: 160 - inSlotX - (root.spec.budSpread - inSlotX) * root.budLiftL - 44
                    y: (root.hingeY + 20) - (root.spec.budLiftDist + 18) * root.budLiftL + (root.bobL * root.budLiftL) - 44
                    rotation: -8.6 * root.budLiftL + (root.bobL * 0.45 * root.budLiftL)
                    scale: 0.80 + 0.30 * root.budLiftL

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        root.paintEarbud(ctx, root.modelId, -1)
                    }
                }

                Canvas {
                    id: rightBudCanvas
                    width: 88
                    height: 88
                    antialiasing: true
                    layer.enabled: true
                    layer.smooth: true
                    visible: root.lidOpen > 0.12

                    readonly property real inSlotX: root.spec.w * 0.215
                    x: 160 + inSlotX + (root.spec.budSpread - inSlotX) * root.budLiftR - 44
                    y: (root.hingeY + 20) - (root.spec.budLiftDist + 18) * root.budLiftR + (root.bobR * root.budLiftR) - 44
                    rotation: 8.6 * root.budLiftR - (root.bobR * 0.45 * root.budLiftR)
                    scale: 0.80 + 0.30 * root.budLiftR

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        root.paintEarbud(ctx, root.modelId, 1)
                    }
                }
            }

            // Layer 4: Lower front case shell + contact shadow (painted ONCE!)
            Canvas {
                id: caseBodyCanvas
                anchors.fill: parent
                antialiasing: true
                layer.enabled: true
                layer.smooth: true

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const s = root.spec
                    const cx = 160
                    const caseX = cx - s.w * 0.5
                    const hy = root.hingeY
                    const by = root.baseY
                    const lowerH = s.h - s.lidH

                    // Ground shadow
                    const shW = s.w * 0.58
                    const shGrad = ctx.createRadialGradient(cx, by + 4, 4, cx, by + 4, shW)
                    shGrad.addColorStop(0, "rgba(0, 0, 0, 0.58)")
                    shGrad.addColorStop(0.55, "rgba(0, 0, 0, 0.24)")
                    shGrad.addColorStop(1, "rgba(0, 0, 0, 0)")
                    ctx.fillStyle = shGrad
                    root.drawEllipse(ctx, cx, by + 4, shW, 12)
                    ctx.fill()

                    // Front body shell
                    root.rrectTop(ctx, caseX, hy, s.w, lowerH, 4, s.r)
                    const bodyGrad = ctx.createLinearGradient(caseX, hy, caseX + s.w, by)
                    bodyGrad.addColorStop(0, s.bodyTop)
                    bodyGrad.addColorStop(0.52, s.bodyMid)
                    bodyGrad.addColorStop(1, s.bodyBot)
                    ctx.fillStyle = bodyGrad
                    ctx.fill()

                    const curveGrad = ctx.createLinearGradient(caseX, 0, caseX + s.w, 0)
                    curveGrad.addColorStop(0, s.isLight ? "rgba(255,255,255,0.55)" : "rgba(255,255,255,0.16)")
                    curveGrad.addColorStop(0.14, s.isLight ? "rgba(255,255,255,0.22)" : "rgba(255,255,255,0.06)")
                    curveGrad.addColorStop(0.48, "rgba(255,255,255,0)")
                    curveGrad.addColorStop(0.86, s.isLight ? "rgba(120,132,155,0.16)" : "rgba(0,0,0,0.22)")
                    curveGrad.addColorStop(1, s.isLight ? "rgba(255,255,255,0.35)" : "rgba(255,255,255,0.09)")
                    ctx.fillStyle = curveGrad
                    ctx.fill()

                    const botBounce = ctx.createLinearGradient(0, by - 14, 0, by)
                    botBounce.addColorStop(0, "rgba(255,255,255,0)")
                    botBounce.addColorStop(1, s.isLight ? "rgba(255,255,255,0.35)" : "rgba(255,255,255,0.06)")
                    ctx.fillStyle = botBounce
                    ctx.fill()

                    ctx.strokeStyle = s.seamColor
                    ctx.lineWidth = 1.1
                    ctx.stroke()

                    // Top front lip highlight
                    ctx.beginPath()
                    ctx.moveTo(caseX + 8, hy + 1)
                    ctx.lineTo(caseX + s.w - 8, hy + 1)
                    ctx.strokeStyle = s.isLight ? "rgba(255,255,255,0.95)" : "rgba(255,255,255,0.18)"
                    ctx.lineWidth = 1.2
                    ctx.stroke()

                    // Thumb opening recess
                    root.rrect(ctx, cx - 17, hy + 1.5, 34, 3.6, 1.8)
                    ctx.fillStyle = s.isLight ? "rgba(145, 158, 178, 0.48)" : "rgba(0, 0, 0, 0.48)"
                    ctx.fill()

                    // AirPods Pro 2 metallic lanyard loop
                    if (root.modelId === "airpods") {
                        root.rrect(ctx, caseX + s.w - 1.5, hy + 14, 3.2, 16, 1.5)
                        const loopGrad = ctx.createLinearGradient(0, hy + 14, 0, hy + 30)
                        loopGrad.addColorStop(0, "#eef2f8")
                        loopGrad.addColorStop(0.5, "#9ea8b8")
                        loopGrad.addColorStop(1, "#dce2ec")
                        ctx.fillStyle = loopGrad
                        ctx.fill()
                    }
                }
            }

            // Smooth Gaussian-radial LED glow (painted ONCE per model, pulsed on GPU at 165Hz!)
            Canvas {
                id: ledHaloCanvas
                width: 48
                height: 40
                x: 160 - width * 0.5
                y: root.hingeY + root.spec.ledY + root.spec.ledH * 0.5 - height * 0.5
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                opacity: 0.38 + 0.62 * Math.min(1, root.lidOpen * 1.6)

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const s = root.spec
                    const cx = width * 0.5
                    const cy = height * 0.5

                    const halo = ctx.createRadialGradient(cx, cy, 1, cx, cy, 18)
                    halo.addColorStop(0, root.hexToRgba(s.led, 0.72))
                    halo.addColorStop(0.42, root.hexToRgba(s.led, 0.24))
                    halo.addColorStop(1, root.hexToRgba(s.led, 0))
                    ctx.fillStyle = halo
                    ctx.fillRect(0, 0, width, height)

                    root.rrect(ctx, cx - s.ledW * 0.5, cy - s.ledH * 0.5, s.ledW, s.ledH, s.ledH * 0.5)
                    ctx.fillStyle = s.led
                    ctx.fill()

                    root.rrect(ctx, cx - s.ledW * 0.28, cy - s.ledH * 0.28, s.ledW * 0.56, s.ledH * 0.56, s.ledH * 0.3)
                    ctx.fillStyle = "rgba(255,255,255,0.72)"
                    ctx.fill()
                }
            }

            // Layer 5: Closed front lid (painted ONCE, foreshortens smoothly on GPU!)
            Canvas {
                id: lidFrontCanvas
                anchors.fill: parent
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                visible: root.lidOpen < 0.52
                transform: Scale {
                    origin.x: 160
                    origin.y: root.hingeY
                    yScale: Math.max(0.01, 1 - root.lidOpen / 0.52)
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const s = root.spec
                    const cx = 160
                    const caseX = cx - s.w * 0.5
                    const hy = root.hingeY
                    const lidY = hy - s.lidH

                    root.rrectTop(ctx, caseX, lidY, s.w, s.lidH, s.r, 3)
                    const lGrad = ctx.createLinearGradient(caseX, lidY, caseX + s.w, hy)
                    lGrad.addColorStop(0, s.lidTop)
                    lGrad.addColorStop(1, s.lidBot)
                    ctx.fillStyle = lGrad
                    ctx.fill()

                    const topSheen = ctx.createLinearGradient(0, lidY, 0, hy)
                    topSheen.addColorStop(0, s.isLight ? "rgba(255,255,255,0.85)" : "rgba(255,255,255,0.26)")
                    topSheen.addColorStop(0.55, "rgba(255,255,255,0)")
                    ctx.fillStyle = topSheen
                    ctx.fill()

                    ctx.strokeStyle = s.seamColor
                    ctx.lineWidth = 1.0
                    ctx.stroke()

                    if (root.modelId.indexOf("sony-") === 0) {
                        ctx.fillStyle = root.modelId === "sony-xm3" ? "rgba(75, 45, 25, 0.45)" : "rgba(224, 186, 140, 0.58)"
                        root.rrect(ctx, cx - 12, lidY + s.lidH * 0.44, 24, 2.2, 1.1)
                        ctx.fill()
                    }
                }
            }
        }

        // ── APPLE AIRPODS MAX GPU SCENE ─────────────────────────────────────

        Item {
            id: maxStage
            anchors.fill: parent
            visible: root.isMax
            opacity: Math.min(1, root.caseEnter * 1.45)
            y: (1 - root.caseEnter) * 34 - root.budLiftL * 6 + (root.bobL * root.budLiftL)
            scale: 0.85 + root.caseEnter * 0.15
            transformOrigin: Item.Center

            // Layer 1: Woven knit-mesh canopy + stainless-steel arch + telescoping chrome arms (painted ONCE!)
            Canvas {
                id: maxHeadbandCanvas
                anchors.fill: parent
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                transform: Scale {
                    origin.x: 160
                    origin.y: 108
                    xScale: 0.90 + 0.10 * root.lidOpen
                    yScale: 1.0
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const cx = 160
                    const cy = 108
                    const spread = 55

                    // Ground shadow
                    const shGrad = ctx.createRadialGradient(cx, 194, 6, cx, 194, 76)
                    shGrad.addColorStop(0, "rgba(0,0,0,0.52)")
                    shGrad.addColorStop(0.55, "rgba(0,0,0,0.20)")
                    shGrad.addColorStop(1, "rgba(0,0,0,0)")
                    ctx.fillStyle = shGrad
                    root.drawEllipse(ctx, cx, 194, 76, 11)
                    ctx.fill()

                    // Knit-mesh canopy arch
                    ctx.save()
                    ctx.beginPath()
                    ctx.arc(cx, cy - 2, spread + 4, Math.PI * 1.14, Math.PI * 1.86, false)
                    ctx.arc(cx, cy + 7, spread - 6.5, Math.PI * 1.84, Math.PI * 1.16, true)
                    ctx.closePath()
                    const meshGrad = ctx.createLinearGradient(cx - 56, cy - 68, cx + 56, cy - 30)
                    meshGrad.addColorStop(0, "#757f90")
                    meshGrad.addColorStop(0.5, "#acb6c6")
                    meshGrad.addColorStop(1, "#6b7485")
                    ctx.fillStyle = meshGrad
                    ctx.fill()
                    ctx.clip()

                    ctx.strokeStyle = "rgba(255,255,255,0.24)"
                    ctx.lineWidth = 0.85
                    for (let a = 1.16; a <= 1.84; a += 0.045) {
                        const x1 = cx + Math.cos(Math.PI * a) * (spread + 6)
                        const y1 = (cy - 2) + Math.sin(Math.PI * a) * (spread + 6)
                        const x2 = cx + Math.cos(Math.PI * a) * (spread - 10)
                        const y2 = (cy + 7) + Math.sin(Math.PI * a) * (spread - 10)
                        ctx.beginPath()
                        ctx.moveTo(x1, y1)
                        ctx.lineTo(x2, y2)
                        ctx.stroke()
                    }
                    ctx.strokeStyle = "rgba(35, 42, 54, 0.22)"
                    ctx.lineWidth = 0.75
                    for (let rOff = -3; rOff <= 4; rOff += 2.6) {
                        ctx.beginPath()
                        ctx.arc(cx, cy + 2, spread - 1 + rOff, Math.PI * 1.14, Math.PI * 1.86, false)
                        ctx.stroke()
                    }
                    ctx.restore()

                    // Stainless-steel arch
                    ctx.beginPath()
                    ctx.arc(cx, cy - 2, spread + 6, Math.PI * 1.05, Math.PI * 1.95, false)
                    const archGrad = ctx.createLinearGradient(cx - 60, cy - 65, cx + 60, cy - 10)
                    archGrad.addColorStop(0, "#b8c1cf")
                    archGrad.addColorStop(0.5, "#eef3fa")
                    archGrad.addColorStop(1, "#8e97a7")
                    ctx.strokeStyle = archGrad
                    ctx.lineWidth = 8.2
                    ctx.lineCap = "round"
                    ctx.stroke()

                    ctx.beginPath()
                    ctx.arc(cx, cy - 2, spread + 8.0, Math.PI * 1.16, Math.PI * 1.84, false)
                    ctx.strokeStyle = "rgba(255,255,255,0.82)"
                    ctx.lineWidth = 1.8
                    ctx.stroke()

                    // Telescoping stainless-steel arms + collars
                    for (const dir of [-1, 1]) {
                        const ax = cx + dir * (spread + 5.5)
                        const armGrad = ctx.createLinearGradient(ax - 3.5, 0, ax + 3.5, 0)
                        armGrad.addColorStop(0, "#858f9f")
                        armGrad.addColorStop(0.42, "#ffffff")
                        armGrad.addColorStop(0.72, "#b8c1cf")
                        armGrad.addColorStop(1, "#707988")
                        ctx.fillStyle = armGrad
                        root.rrect(ctx, ax - 3.5, cy - 13, 7.0, 34, 3.5)
                        ctx.fill()

                        root.rrect(ctx, ax - 4.4, cy - 8, 8.8, 5.5, 2.2)
                        ctx.fillStyle = "#d5dce6"
                        ctx.fill()
                        ctx.strokeStyle = "rgba(60, 68, 82, 0.35)"
                        ctx.lineWidth = 0.7
                        ctx.stroke()
                    }
                }
            }

            // Layer 2: Left anodized aluminum earcup (painted ONCE, swivels on GPU!)
            Canvas {
                id: maxLeftCupCanvas
                width: 96
                height: 110
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                x: 160 - (49 + root.lidOpen * 8.5) - 48
                y: 108 + 31 + root.budLiftL * 4 - 55
                rotation: -4.2 * root.lidOpen
                transform: Scale {
                    origin.x: 48
                    origin.y: 55
                    xScale: 0.62 + 0.38 * root.lidOpen
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    root.paintMaxCup(ctx, -1)
                }
            }

            // Layer 3: Right anodized aluminum earcup + Digital Crown (painted ONCE, swivels on GPU!)
            Canvas {
                id: maxRightCupCanvas
                width: 96
                height: 110
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                x: 160 + (49 + root.lidOpen * 8.5) - 48
                y: 108 + 31 + root.budLiftL * 4 - 55
                rotation: 4.2 * root.lidOpen
                transform: Scale {
                    origin.x: 48
                    origin.y: 55
                    xScale: 0.62 + 0.38 * root.lidOpen
                }

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    root.paintMaxCup(ctx, 1)
                }
            }

            // Layer 4: Magnetic Smart Case sleeve gliding off on GPU!
            Canvas {
                id: maxSmartCaseCanvas
                anchors.fill: parent
                antialiasing: true
                layer.enabled: true
                layer.smooth: true
                visible: root.lidOpen < 0.96
                y: root.lidOpen * 58
                opacity: Math.max(0, 1 - root.lidOpen * 1.14)

                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const cx = 160
                    const cy = 108
                    const scW = 152
                    const scH = 74
                    const scX = cx - scW * 0.5
                    const scY = cy + 6

                    root.rrectTop(ctx, scX, scY, scW, scH, 11, 28)
                    const smartGrad = ctx.createLinearGradient(scX, scY, scX, scY + scH)
                    smartGrad.addColorStop(0, "#414755")
                    smartGrad.addColorStop(0.5, "#2b303a")
                    smartGrad.addColorStop(1, "#1c2028")
                    ctx.fillStyle = smartGrad
                    ctx.fill()
                    ctx.strokeStyle = "rgba(255,255,255,0.20)"
                    ctx.lineWidth = 1.1
                    ctx.stroke()

                    ctx.fillStyle = "rgba(15, 17, 22, 0.58)"
                    root.rrect(ctx, cx - 24, scY, 48, 20, 9)
                    ctx.fill()
                    ctx.strokeStyle = "rgba(255,255,255,0.12)"
                    ctx.lineWidth = 0.9
                    ctx.beginPath()
                    ctx.moveTo(scX + 12, scY + 26)
                    ctx.lineTo(scX + scW - 12, scY + 26)
                    ctx.stroke()
                }
            }
        }
    }
}
