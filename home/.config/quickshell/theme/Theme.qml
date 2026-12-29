// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T H E M E                                                              │
// │   Graphite Studio design tokens · consumed by every component            │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick
import Quickshell

import "../services"

// Single source of truth for the Graphite Studio design system.
// Every component consumes Theme.<token> rather than hardcoding values.
QtObject {
    id: root

    // ── ACTIVE THEME ────────────────────────────────────────────────────────

    property string activeId: "graphite_studio"
    property string activeName: "Graphite Studio"

    // ── GRAPHITE STUDIO PALETTE CORE ────────────────────────────────────────

    readonly property bool lightPanels:
        SettingsService.panelFinish === "light"
        || root.activeId === "graphite_light"
        || root.activeId === "catppuccin_latte"
        || root.lightPalette

    readonly property bool oledPanels: SettingsService.panelFinish === "oled"

    // App background gradient (#0D0C0B → #141210 dark; warm stone inversion light)
    readonly property color bgDeep: root.lightPanels ? "#F5F2EE"
        : root.oledPanels ? "#000000" : "#0D0C0B"
    readonly property color bgElevated: root.lightPanels ? "#ECE7E1"
        : root.oledPanels ? "#070707" : "#141210"

    // Elevated surfaces and cards (#1A1816 dark)
    readonly property color surfaceCard: root.lightPanels ? "#FFFFFF"
        : root.oledPanels ? "#0B0B0B" : "#1A1816"
    readonly property color surfaceNested: root.lightPanels ? "#EFEAE3"
        : root.oledPanels ? "#090909" : "#131110"
    readonly property color controlSurface: root.lightPanels ? "#E7E1D8"
        : root.oledPanels ? "#161616" : "#211E1B"
    readonly property color popoverBg: root.lightPanels ? "#FFFFFF"
        : root.oledPanels ? "#121212" : "#1D1A17"

    // Quiet hairline borders and subtle hover washes
    readonly property color borderSubtle: root.lightPanels
        ? Qt.rgba(0.08, 0.07, 0.06, 0.08)
        : Qt.rgba(1, 1, 1, 0.06)
    readonly property color borderStrong: root.lightPanels
        ? Qt.rgba(0.08, 0.07, 0.06, 0.14)
        : Qt.rgba(1, 1, 1, 0.11)
    readonly property color hoverWash: root.lightPanels
        ? Qt.rgba(0.08, 0.07, 0.06, 0.05)
        : Qt.rgba(1, 1, 1, 0.04)

    // Warm copper-peach accent (reserved for active states, CTA, badges)
    property color paletteAccent: "#E8B98A"
    property color paletteHover: "#D9A479"

    function saturated(c: color): color {
        if (SettingsService.accentSaturation === 100 || c.hslHue < 0)
            return c
        return Qt.hsla(c.hslHue, Math.max(0, Math.min(1,
            c.hslSaturation * SettingsService.accentSaturation / 100)), c.hslLightness, c.a)
    }

    readonly property color accent: root.saturated(root.paletteAccent)
    readonly property color accentHover: root.saturated(root.paletteHover)
    readonly property color panelAccent: root.lightPanels && root.luminance(root.accent) > 0.42
        ? Qt.darker(root.accent, root.luminance(root.accent) / 0.34) : root.accent
    property color accentText: "#141210"
    readonly property color accentWash: Qt.alpha(root.accent, root.lightPanels ? 0.18 : 0.14)
    readonly property color accentBorder: Qt.alpha(root.accent, root.lightPanels ? 0.42 : 0.34)

    // Text hierarchy (#EDE8E3 / #9A938C / #6B6560 dark; warm ink inversion light)
    property color paletteText: "#EDE8E3"
    readonly property color paletteMuted: "#9A938C"
    readonly property color textPrimary: root.lightPanels ? "#1A1816" : "#EDE8E3"
    readonly property color textSecondary: root.lightPanels ? "#5C5650" : "#9A938C"
    readonly property color textDim: root.lightPanels ? "#8A837C" : "#6B6560"

    readonly property color text: "#EDE8E3"
    readonly property color textMuted: root.paletteMuted

    // Dusty low-saturation avatar tones (olive, slate-plum, terracotta, steel, sand)
    readonly property var avatarTones: [
        "#785A50", // terracotta
        "#4F635B", // dusty olive-sage
        "#65586E", // muted slate-violet
        "#545D6B", // dusty steel
        "#6E624F"  // warm umber
    ]

    function avatarColor(seed: string): color {
        const key = String(seed ?? "")
        let hash = 0
        for (let i = 0; i < key.length; i++)
            hash = ((hash << 5) - hash + key.charCodeAt(i)) | 0
        const idx = Math.abs(hash) % root.avatarTones.length
        return root.avatarTones[idx]
    }

    // ── ISLAND & SURFACES ───────────────────────────────────────────────────

    readonly property string surfaceStyle: SettingsService.gameMode ? "classic" : SettingsService.surfaceStyle
    readonly property bool solid: !root.seeThrough(root.surfaceStyle)
    readonly property bool glass: root.seeThrough(root.surfaceStyle)

    function seeThrough(style: string): bool {
        return style === "glass" || style === "liquid"
    }

    readonly property color island: "#0D0C0B"
    readonly property color islandGround: root.groundOf(root.surfaceStyle)

    readonly property real terminalTint: 0.08
    readonly property real terminalOpacity: 0.90
    readonly property color terminalGround: Qt.rgba(
        0.05 + root.accent.r * root.terminalTint,
        0.047 + root.accent.g * root.terminalTint,
        0.043 + root.accent.b * root.terminalTint,
        root.terminalOpacity)

    readonly property color liquidGround: Qt.rgba(0.055, 0.05, 0.047, 0.72)

    function groundOf(style: string): color {
        return style === "liquid" ? root.liquidGround
            : style === "glass" ? root.terminalGround : root.island
    }

    function groundAt(style: string, fraction: real): color {
        const ground = root.groundOf(style)
        return Qt.rgba(ground.r, ground.g, ground.b, ground.a * fraction)
    }

    function rimOf(style: string): color {
        return style === "liquid" ? Qt.rgba(1, 1, 1, 0.10)
            : style === "glass" ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
    }

    readonly property color islandSurface: "#1A1816"
    readonly property color islandSurfaceHover: Qt.tint(root.islandSurface, Qt.rgba(1, 1, 1, 0.05))
    readonly property color selectionFill: Qt.alpha(root.accent, 0.18)
    readonly property color islandBorder: Qt.rgba(1, 1, 1, 0.06)

    readonly property string deskStyle: SettingsService.gameMode ? "classic"
        : SettingsService.desktopGround || root.surfaceStyle
    readonly property bool deskSolid: !root.seeThrough(root.deskStyle)
    readonly property bool deskGlass: root.seeThrough(root.deskStyle)

    readonly property string dockStyle: SettingsService.gameMode ? "classic"
        : SettingsService.dockGround || root.surfaceStyle
    readonly property bool dockGlass: root.seeThrough(root.dockStyle)

    function veilOf(style: string): color {
        return style === "liquid" ? Qt.rgba(1, 1, 1, 0.06)
            : style === "glass" ? Qt.rgba(1, 1, 1, 0.06) : root.islandSurface
    }

    function veilHoverOf(style: string): color {
        return root.seeThrough(style) ? Qt.rgba(1, 1, 1, 0.08) : root.islandSurfaceHover
    }

    function veilLineOf(style: string): color {
        return style === "liquid" ? Qt.rgba(1, 1, 1, 0.12)
            : style === "glass" ? Qt.rgba(1, 1, 1, 0.09) : root.islandBorder
    }

    function styleIn(window: var): string {
        return !!window && window.glassy === true && !SettingsService.gameMode
            ? (window.groundStyle ?? root.surfaceStyle) : "classic"
    }

    function themedIn(window: var): bool {
        return !!window && window.themedWindow === true && window.glassy !== true
    }

    function surfaceIn(window: var): color {
        return root.themedIn(window) ? root.controlBg : root.veilOf(root.styleIn(window))
    }

    function surfaceHoverIn(window: var): color {
        return root.themedIn(window) ? root.controlHover : root.veilHoverOf(root.styleIn(window))
    }

    function borderIn(window: var): color {
        return root.themedIn(window) ? root.cardBorder : root.veilLineOf(root.styleIn(window))
    }

    readonly property color islandRim: root.rimOf(root.surfaceStyle)
    readonly property color islandGroundLit: Qt.tint(root.islandGround, Qt.rgba(1, 1, 1, 0.06))
    readonly property color barShadow: "#000000"
    readonly property int barShadowReach: 8
    readonly property color barInkDim: Qt.rgba(0.93, 0.91, 0.89, 0.68)
    readonly property real glassEdge: 0.10
    readonly property color glassSheen: Qt.rgba(1, 1, 1, 0.08)

    function edgeOf(style: string): real {
        return style === "liquid" ? 0.56 : root.glassEdge
    }

    function litOf(style: string): bool {
        return style === "liquid"
    }

    readonly property real litRim: Math.max(0, Math.min(1, SettingsService.edgeLight / 100))
    readonly property real litTrace: 0.05

    function sheenOf(style: string): color {
        return style === "liquid" ? Qt.rgba(1, 1, 1, 0.16) : root.glassSheen
    }

    readonly property var appIconAliases: ({
        "vesktop": "Vesktop",
        "org.gnome.Nautilus": "cajlatland-files",
        "org.gnome.nautilus": "cajlatland-files"
    })

    function appIcon(name: string): string {
        return Quickshell.iconPath(root.appIconAliases[name] ?? name, true)
    }

    readonly property int glassSheenDepth: 48

    // ── SEMANTIC COLOURS ────────────────────────────────────────────────────

    property color paletteBackground: "#0D0C0B"
    property color paletteSurface: "#1A1816"
    readonly property bool lightPalette: root.luminance(root.paletteBackground) > 0.5

    property color background: "#0D0C0B"
    property color surface: "#1A1816"
    property color surfaceHover: "#24211E"
    property color border: "#262320"

    function mutedOn(style: string): color {
        return root.litOf(style) ? Qt.tint(root.paletteMuted, Qt.alpha(root.text, root.mutedLift)) : root.paletteMuted
    }
    readonly property color barMuted: root.mutedOn(root.surfaceStyle)
    readonly property color deskMuted: root.mutedOn(root.deskStyle)
    readonly property color dockMuted: root.mutedOn(root.dockStyle)
    readonly property real mutedLift: 0.35

    readonly property real settingsAlpha: SettingsService.gameMode ? 1
        : Math.max(0.8, Math.min(1, SettingsService.settingsOpacity / 100))
    readonly property color panelText: root.textPrimary
    readonly property color panelMuted: root.textSecondary
    readonly property color panelDim: root.textDim
    readonly property color panelField: root.lightPanels ? "#EFEAE3" : "#141210"
    readonly property color panelHover: root.lightPanels
        ? Qt.rgba(0.08, 0.07, 0.06, 0.05)
        : Qt.rgba(1, 1, 1, 0.04)

    function panelColor(base: color, light: color, oled: color, tint: real): color {
        switch (SettingsService.panelFinish) {
        case "light": return light
        case "oled": return oled
        case "adaptive": return Qt.tint(base, Qt.alpha(root.accent, tint))
        default: return root.lightPanels ? light : base
        }
    }

    function inkIn(window: var): color {
        return root.themedIn(window) ? root.panelText : root.text
    }

    function mutedIn(window: var): color {
        return root.themedIn(window) ? root.panelMuted : root.mutedOn(root.styleIn(window))
    }

    function dimIn(window: var): color {
        return root.themedIn(window) ? root.panelDim : "#6B6560"
    }

    readonly property color windowBg: root.panelColor("#11100E", "#F5F2EE", "#000000", 0.02)
    readonly property color sidebarBg: root.panelColor("#0D0C0B", "#ECE7E1", "#000000", 0.015)
    readonly property color cardBg: root.panelColor("#1A1816", "#FFFFFF", "#0B0B0B", 0.025)
    readonly property color cardBorder: root.lightPanels
        ? Qt.rgba(0.08, 0.07, 0.06, 0.08)
        : root.oledPanels ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.06)
    readonly property color controlBg: root.panelColor("#211E1B", "#E7E1D8", "#161616", 0.03)
    readonly property color controlHover: root.lightPanels
        ? Qt.rgba(0.08, 0.07, 0.06, 0.08)
        : Qt.rgba(1, 1, 1, 0.06)

    function luminance(c: color): real {
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
    }

    // Muted studio semantic hues (zero neon)
    property color red: "#D46A6A"
    property color green: "#7BAE7F"
    property color yellow: "#D9B26F"
    property color blue: "#7A9EC2"

    // Fixed indicators (status clarity across themes)
    readonly property color indicator: "#EDE8E3"
    readonly property color indicatorDim: "#524C47"
    readonly property color indicatorGood: "#7BAE7F"
    readonly property color indicatorWarn: "#D9B26F"
    readonly property color indicatorBad: "#D46A6A"
    readonly property color indicatorTimer: "#7A9EC2"

    readonly property color privacyMicrophone: "#D9A479"
    readonly property color privacyCamera: root.indicatorGood
    readonly property color privacyScreen: "#7A9EC2"

    // Muted dusty pet coats
    readonly property color petDot: "#9F8CAB"
    readonly property color petSprout: "#86A88A"
    readonly property color petEmber: "#C28080"
    readonly property color petSol: "#D4BC82"
    readonly property color petDrift: "#7F99B5"

    readonly property color scrim: "#BF0D0C0B"
    readonly property color scrimText: "#EDE8E3"
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.06)

    // Sticky notes & stickers
    readonly property color paperWash: "#C4F5F2EE"
    readonly property color paperInk: "#1A1816"
    readonly property color paperInkMuted: "#8A1A1816"
    readonly property color paperLine: "#221A1816"
    readonly property int paperRadius: 12

    readonly property color stickerPaper: "#F5F2EE"
    readonly property real stickerWash: 0.45
    readonly property real stickerDeep: 0.62
    readonly property real stickerEdge: 0.028
    readonly property real stickerLean: 5

    // Contribution ramp in warm graphite/copper tones
    readonly property var githubLevels: [
        "#23201D", "#4A3A2C", "#7A5B41", "#B0825B", "#E8B98A"
    ]

    readonly property var rankShades: [1, 0.62, 0.4, 0.24]
    readonly property real rankRest: 0.14

    function rankColor(rank: int): color {
        return root.rankColorIn(rank, root.accent, root.text)
    }

    function rankColorIn(rank: int, accent: color, text: color): color {
        return rank >= 0 && rank < root.rankShades.length
            ? Qt.rgba(accent.r, accent.g, accent.b, root.rankShades[rank])
            : Qt.rgba(text.r, text.g, text.b, root.rankRest)
    }

    readonly property int paletteTransition: 220

    Behavior on background    { ColorAnimation { duration: root.paletteTransition } }
    Behavior on surface       { ColorAnimation { duration: root.paletteTransition } }
    Behavior on surfaceHover  { ColorAnimation { duration: root.paletteTransition } }
    Behavior on border        { ColorAnimation { duration: root.paletteTransition } }
    Behavior on paletteAccent { ColorAnimation { duration: root.paletteTransition } }
    Behavior on paletteHover  { ColorAnimation { duration: root.paletteTransition } }
    Behavior on accentText    { ColorAnimation { duration: root.paletteTransition } }

    // ── METRICS & SPACING ───────────────────────────────────────────────────

    readonly property int capsuleHeight: SettingsService.barHeight
    readonly property int barTopMargin: SettingsService.barMargin
    readonly property int capsuleSpacing: 8
    readonly property int barReserve: root.barTopMargin + root.capsuleHeight
    readonly property int barBand: root.barReserve + 8

    readonly property int desktopCell: 86
    readonly property int desktopCellLargest: 108
    readonly property int desktopGutter: 18
    readonly property int desktopStride: root.desktopCell + root.desktopGutter

    readonly property int centreColumns: 6
    readonly property int centreRows: 8
    readonly property int centreButton: 42
    readonly property int centreButtonGap: 8
    readonly property int centreCellWidth: 140
    readonly property int centreCellHeight: 64
    readonly property int centreGutter: 12
    readonly property int centreStrideX: root.centreCellWidth + root.centreGutter
    readonly property int centreStrideY: root.centreCellHeight + root.centreGutter
    readonly property int centrePagerLane: 18

    readonly property int panelPadding: 20
    readonly property int sectionSpacing: 20
    readonly property int iconSizeNav: 20
    readonly property int listRowHeight: 46
    readonly property int avatarListSize: 30

    readonly property int detailHeader: 38
    readonly property int detailTitle: 24
    readonly property int detailRow: 40
    readonly property int detailRowGap: 4
    readonly property int detailGap: 16
    readonly property int detailLabel: 128

    function detailRowsHeight(rows: int): int {
        return rows * root.detailRow + Math.max(0, rows - 1) * root.detailRowGap
    }

    function detailSection(rows: int): int {
        return root.detailGap + root.detailTitle + root.detailRowsHeight(rows)
    }

    readonly property int cardInset: 4
    readonly property int cardPadding: 18
    readonly property int cardMark: 44
    readonly property int cardGap: 16
    readonly property int cardRow: 24
    readonly property int cardRowGap: 8
    readonly property int segmentHeight: 32
    readonly property int cardLabel: 84
    readonly property int cardWidth: 380
    readonly property int cardFigure: 24

    function cardHeight(rows: int, extra: int): int {
        const body = rows * root.cardRow + Math.max(0, rows - 1) * root.cardRowGap + (extra ?? 0)
        return 2 * (root.cardInset + root.cardPadding) + root.cardMark
            + (body > 0 ? root.cardGap + body : 0)
    }

    // ── DOCK ────────────────────────────────────────────────────────────────

    readonly property int dockIcon: SettingsService.dockIconSize
    readonly property int dockPadding: 6
    readonly property int dockGap: root.capsuleSpacing
    readonly property int dockMargin: root.desktopGutter
    readonly property int dockDot: 4
    readonly property int dockInset: 1
    readonly property int dockLauncher: Math.round(root.dockIcon * 0.7)
    readonly property int dockThickness: root.dockIcon + 2 * root.dockPadding
    readonly property int dockReveal: 4
    readonly property int dockMenuWidth: 252
    readonly property int dockMenuRow: 36
    readonly property int dockMenuPadding: 6
    readonly property int dockRadius: root.desktopRadius
    readonly property real dockLift: 1.125

    // ── ON-SCREEN KEYBOARD ──────────────────────────────────────────────────

    readonly property int oskKey: 46
    readonly property int oskFnKey: 32
    readonly property int oskGap: 5
    readonly property int oskPadding: 12
    readonly property int oskButton: 40

    readonly property real dockMagnify: 1.7
    readonly property real dockReach: 2.5

    // Radii: 10px popovers, 12–16px cards/panels, 999px pills
    readonly property int desktopRadius: Math.max(6, Math.min(32, SettingsService.cornerSize))
    readonly property int screenRadius: root.desktopRadius

    readonly property int densityStep: SettingsService.density === "compact" ? 0
        : SettingsService.density === "comfortable" ? 2 : 1
    readonly property int rowHeight: 44 + 4 * root.densityStep
    readonly property int radiusPopover: 10
    readonly property int radiusSmall: 10
    readonly property int radiusMedium: 14
    readonly property int radiusLarge: 16
    readonly property int radiusPill: 999
    readonly property real pictureCorner: 0.24
    readonly property int radiusNotch: 6

    // ── FIXED COLOURS (muted studio palette) ────────────────────────────────

    readonly property var fixedColours: [
        { id: "#141210", label: "Graphite" },
        { id: "#EDE8E3", label: "Stone" },
        { id: "#E8B98A", label: "Copper" },
        { id: "#C27D68", label: "Terracotta" },
        { id: "#D9B26F", label: "Amber" },
        { id: "#7BAE7F", label: "Sage" },
        { id: "#7A9EC2", label: "Slate" },
        { id: "#9A84A8", label: "Plum" },
        { id: "#B87A88", label: "Mauve" }
    ]

    // ── SPECTRUM ────────────────────────────────────────────────────────────

    readonly property int spectrumBar: 10
    readonly property int spectrumGap: 6
    readonly property int spectrumReach: 170
    readonly property int spectrumFloor: 3
    readonly property real spectrumBase: 0.95
    readonly property real spectrumTip: 0.25
    readonly property real spectrumCurve: 0.55

    // ── SHADOW ──────────────────────────────────────────────────────────────

    readonly property int shadowRange: 18
    readonly property real shadowOpacity: Math.max(0, Math.min(1, SettingsService.shadowDepth / 100))
    readonly property color shadowColor: "#000000"
    readonly property color popoverShadow: Qt.rgba(0, 0, 0, 0.42)
    readonly property int shadowSpread: 4
    readonly property real shadowBarScale: 0.6
    readonly property int shadowBarRange: Math.round(root.shadowRange * root.shadowBarScale)
    readonly property int shadowBarSpread: Math.round(root.shadowSpread * root.shadowBarScale)

    // ── TYPOGRAPHY ──────────────────────────────────────────────────────────

    readonly property var installedFonts: Qt.fontFamilies()

    function fontOf(stack: string): string {
        const names = stack.split(",")
        for (const name of names) {
            const family = name.trim()
            if (family !== "" && root.installedFonts.indexOf(family) !== -1)
                return family
        }
        return names[names.length - 1].trim()
    }

    readonly property string fontFamily: root.fontOf(SettingsService.fontFamily)
    readonly property string fontMono: root.fontOf(SettingsService.fontMono)
    readonly property string fontDisplay: root.fontFamily === "Inter"
        ? root.fontOf("Inter Display, Inter") : root.fontFamily
    readonly property string fontSignature:
        root.fontOf(`Grape Nuts, Georgia, ${root.fontFamily}`)
    readonly property string fontHand: SettingsService.notesHandwriting
        ? root.fontSignature : root.fontFamily

    readonly property int fontSizeCaps: 11
    readonly property real letterSpacingCaps: 0.88 // 0.08em at 11px
    readonly property int fontSizeLabel: 11
    readonly property int fontSizeSmall: 12 + (root.densityStep === 2 ? 1 : 0)
    readonly property int fontSizeRegular: 13 + (root.densityStep === 0 ? 0 : 1)
    readonly property int fontSizeMedium: 14 + (root.densityStep === 2 ? 1 : 0)
    readonly property int fontSizeLarge: 16 + (root.densityStep === 2 ? 1 : 0)
    readonly property int fontSizeWidget: 30
    readonly property int fontSizeDisplay: 68

    // ── MOTION ──────────────────────────────────────────────────────────────

    readonly property real motion: SettingsService.gameMode ? 0 : SettingsService.motionScale / 100
    readonly property bool lively: !SettingsService.gameMode
    readonly property bool barShadowShown: SettingsService.barShadow && !SettingsService.gameMode
    readonly property bool dockShadowShown: SettingsService.dockShadow && !SettingsService.gameMode
    readonly property bool widgetShadowShown: SettingsService.widgetShadow && !SettingsService.gameMode

    readonly property var easingCurves: [
        { id: "OutCubic", label: "Smooth",  type: Easing.OutCubic },
        { id: "OutQuint", label: "Snappy",  type: Easing.OutQuint },
        { id: "OutBack",  label: "Springy", type: Easing.OutBack },
        { id: "Linear",   label: "Flat",    type: Easing.Linear }
    ]

    readonly property int easing: {
        const curve = root.easingCurves.find(entry => entry.id === SettingsService.motionCurve)
        return curve ? curve.type : Easing.OutCubic
    }

    readonly property var motionPresets: [
        { id: "smooth",  label: "Smooth",  scale: 100, curve: "OutCubic" },
        { id: "snappy",  label: "Snappy",  scale: 70,  curve: "OutQuint" },
        { id: "springy", label: "Springy", scale: 110, curve: "OutBack" },
        { id: "off",     label: "None",    scale: 0,   curve: "Linear" }
    ]

    function easingTypeOf(id: string): int {
        const curve = root.easingCurves.find(entry => entry.id === id)
        return curve ? curve.type : Easing.OutCubic
    }

    readonly property int durationFast: Math.round(140 * root.motion)
    readonly property int durationMedium: Math.round(200 * root.motion)
    readonly property int durationMorph: Math.round(320 * root.motion)
    readonly property int durationIslandGone: root.durationMorph + 40

    // ── CAPTURE ─────────────────────────────────────────────────────────────

    readonly property color captureWash: "#990D0C0B"
    readonly property int captureBarMargin: root.barTopMargin + 14

    // ── APPLICATION ─────────────────────────────────────────────────────────

    readonly property var tokens: [
        "background", "surface", "surfaceHover", "border",
        "accent", "accentHover", "accentText", "red", "green", "yellow", "blue"
    ]

    function apply(colors: var, name: string): void {
        if (!colors)
            return
        if (name)
            root.activeName = name
        if (colors.background)
            root.paletteBackground = colors.background
        if (colors.surface)
            root.paletteSurface = colors.surface
        if (colors.text)
            root.paletteText = colors.text
        for (const token of root.tokens) {
            if (colors[token])
                root[token === "accent" ? "paletteAccent"
                    : token === "accentHover" ? "paletteHover" : token] = colors[token]
        }
        if (colors.accent) {
            const accentLum = root.luminance(colors.accent)
            if (colors.accentText) {
                const textLum = root.luminance(colors.accentText)
                if (Math.abs(accentLum - textLum) < 0.25)
                    root.accentText = accentLum > 0.45 ? "#141210" : "#EDE8E3"
            } else {
                root.accentText = accentLum > 0.45 ? "#141210" : "#EDE8E3"
            }
        }
    }
}
