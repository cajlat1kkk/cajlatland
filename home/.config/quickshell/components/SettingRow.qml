// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   R O W                                                  │
// │   Graphite Studio list/preference row (46–48px)                          │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts

import "../theme"

Item {
    id: root

    property string label: ""
    property string reading: ""
    property bool alarm: false
    property bool locked: false
    property string reason: ""

    default property alias control: holder.data

    Layout.fillWidth: true
    implicitHeight: Math.max(Theme.listRowHeight, body.implicitHeight + 18)
    opacity: root.locked ? 0.5 : 1

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    SettingDivider {}

    RowLayout {
        id: body

        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 16

        SettingLabel {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            label: root.label
            reading: root.reading
            alarm: root.alarm
            locked: root.locked
            reason: root.reason
        }

        Item {
            id: holder
            readonly property string settingLabel: root.label

            Layout.alignment: Qt.AlignVCenter
            enabled: !root.locked
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
