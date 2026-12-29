// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   C A R D   H E A D I N G                                                │
// │   a group's title on a card, in the height of a row                      │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell
import QtQuick.Layouts

import "../theme"

// Small capitals over a group of rows, sat on the row's baseline so the gap
// above it reads as the break between groups.
Text {
    Layout.fillWidth: true
    Layout.preferredHeight: Theme.cardRow
    verticalAlignment: Text.AlignBottom
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeCaps
    font.weight: Font.DemiBold
    font.letterSpacing: Theme.letterSpacingCaps
    font.capitalization: Font.AllUppercase
    color: Theme.dimIn(QsWindow.window)
}
