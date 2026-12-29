// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   A V A T A R                                                            │
// │   Graphite Studio round avatar with dusty muted tones                    │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import Quickshell
import Quickshell.Widgets

import "../theme"
import "../services"

Item {
    id: root

    property string source: ""
    property string initials: "?"
    property string toneSeed: root.initials
    property color ring: Theme.borderSubtle

    implicitWidth: Theme.avatarListSize
    implicitHeight: Theme.avatarListSize

    ClippingRectangle {
        anchors.fill: parent
        radius: width / 2
        color: Theme.avatarColor(root.toneSeed)
        border.color: root.ring
        border.width: 1
        contentUnderBorder: true

        Image {
            id: picture

            anchors.fill: parent
            source: root.source !== "" ? `file://${root.source}#${AccountService.revision}` : ""
            visible: root.source !== "" && picture.status === Image.Ready
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: Math.round(root.width * 2)
            sourceSize.height: Math.round(root.height * 2)
        }

        Text {
            anchors.centerIn: parent
            visible: !picture.visible
            text: root.initials
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(10, Math.round(root.height * 0.38))
            font.weight: Font.DemiBold
            color: Theme.text
        }
    }
}
