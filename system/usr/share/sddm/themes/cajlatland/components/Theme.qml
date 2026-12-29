// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   T H E M E                                                              │
// │   login screen design tokens · Graphite Studio                           │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma Singleton

import QtQuick

QtObject {
    id: root

    // ── COLOUR ──────────────────────────────────────────────────────────────

    readonly property color island: "#0D0C0B"
    readonly property color islandSurface: "#1A1816"
    readonly property color islandSurfaceHover: "#24211E"
    readonly property color islandBorder: Qt.rgba(1, 1, 1, 0.06)

    readonly property color text: "#EDE8E3"
    readonly property color textMuted: "#9A938C"
    readonly property color textDim: "#6B6560"

    readonly property color accent: "#E8B98A"
    readonly property color accentHover: "#D9A479"
    readonly property color accentText: "#141210"

    readonly property color indicator: "#EDE8E3"
    readonly property color indicatorDim: "#524C47"
    readonly property color indicatorGood: "#7BAE7F"
    readonly property color indicatorWarn: "#D9B26F"
    readonly property color indicatorBad: "#D46A6A"

    // ── METRIC ──────────────────────────────────────────────────────────────

    readonly property int capsuleHeight: 32
    readonly property int barTopMargin: 16

    readonly property int radiusSmall: 10
    readonly property int radiusMedium: 14
    readonly property int radiusLarge: 16
    readonly property int radiusPill: 999

    // ── TYPE ────────────────────────────────────────────────────────────────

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

    readonly property string fontFamily:
        root.fontOf("Inter, SF Pro Text, sans-serif")
    readonly property string fontMono:
        root.fontOf("JetBrainsMono Nerd Font, monospace")
    readonly property string fontDisplay:
        root.fontOf("Inter Display, Inter, sans-serif")

    readonly property int fontSizeSmall: 11
    readonly property int fontSizeRegular: 13
    readonly property int fontSizeMedium: 14
    readonly property int fontSizeLarge: 16
    readonly property int fontSizeDate: 26
    readonly property int fontSizeClock: 300

    // ── MOTION ──────────────────────────────────────────────────────────────

    readonly property int durationFast: 140
    readonly property int durationMedium: 200
    readonly property int durationMorph: 320
    readonly property int easing: Easing.OutCubic
}
