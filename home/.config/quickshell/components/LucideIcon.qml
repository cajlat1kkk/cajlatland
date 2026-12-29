// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   L U C I D E   I C O N                                                  │
// │   linear 20px / 1.5px stroke SVG icon tinted via design tokens           │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Effects

import "../theme"

Item {
    id: root

    property string name: ""
    property int size: Theme.iconSizeNav
    property color color: Theme.textPrimary

    implicitWidth: root.size
    implicitHeight: root.size
    width: root.size
    height: root.size

    Image {
        id: img
        anchors.fill: parent
        source: root.name !== "" ? Qt.resolvedUrl("../theme/icons/" + root.name + ".svg") : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        smooth: true
        visible: false
    }

    MultiEffect {
        anchors.fill: img
        source: img
        visible: img.status === Image.Ready
        colorization: 1.0
        colorizationColor: root.color
    }
}
