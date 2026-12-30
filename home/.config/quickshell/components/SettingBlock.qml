// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   B L O C K                                              │
// │   settings · free content in a group                                     │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../theme"

// Anything in a `SettingGroup` that is not a row — a preview, a list, a
// canvas — padded like a row and ruled off from the one above. Children lay
// themselves out in a column and fill its width with `Layout.fillWidth`.
Item {
    id: root

    property int padding: 18

    default property alias content: body.data

    readonly property bool standaloneCard: parent !== null && parent.joinedCard === false

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 2 * root.padding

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

        x: root.padding
        y: root.padding
        width: root.width - 2 * root.padding
        spacing: 10
    }
}
