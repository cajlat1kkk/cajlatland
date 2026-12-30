// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   T I L E S                                              │
// │   settings choice as preview tiles                                       │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../theme"

// A setting whose options are shapes: the name above, then a row of
// `PreviewTile`s sharing the card's width evenly. The one row in a group that
// needs more than a line.
Item {
    id: root

    property string label: ""

    // Only when it says more than the chosen tile's caption.
    property string reading: ""

    // Same meaning as in `SettingRow`.
    property bool locked: false
    property string reason: ""

    default property alias tiles: flow.data

    readonly property bool standaloneCard: parent !== null && parent.joinedCard === false

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 32
    opacity: root.locked ? 0.55 : 1

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    Rectangle {
        z: -1
        anchors.fill: parent
        visible: root.standaloneCard
        radius: 8
        color: Theme.cardBg
        border.color: Theme.cardBorder
        border.width: 1
    }

    SettingDivider {}

    ColumnLayout {
        id: body

        x: 18
        y: 16
        width: root.width - 36
        spacing: 0

        SettingLabel {
            Layout.fillWidth: true
            label: root.label
            reading: root.reading
            locked: root.locked
            reason: root.reason
        }

        RowLayout {
            id: flow

            Layout.fillWidth: true
            Layout.topMargin: 10
            spacing: 10
            enabled: !root.locked
        }
    }
}
