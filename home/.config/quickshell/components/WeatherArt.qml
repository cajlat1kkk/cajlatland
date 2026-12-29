// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   W E A T H E R   A R T                                                  │
// │   the weather in full colour, over the glyph it stands in for            │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick

import "../services"
import "../theme"

// Breeze's full-colour weather icon, by the name `WeatherService` gives
// ("few-clouds", "showers-night"…), drawn over the glyph Text it is a child
// of. The glyph hides itself while `shown`; without Breeze, or without a
// name, it stays.
Image {
    id: root

    property string name: ""
    // How much larger than the glyph's type the picture is drawn.
    property real grow: 1.2

    readonly property bool wanted: root.name !== ""
    readonly property bool shown: root.wanted && root.status === Image.Ready

    anchors.centerIn: parent
    width: Math.round(parent.font.pixelSize * root.grow)
    height: root.width
    sourceSize: Qt.size(root.width * 2, root.width * 2)
    source: root.wanted ? `file://${WeatherService.breezeIcons}/weather-${root.name}.svg` : ""
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    smooth: true
    visible: root.shown

    // Keep tiny panel icons still. Larger weather cards animate precipitation.
    Repeater {
        model: root.width >= 32 && Theme.motion > 0 && /snow|rain|shower|storm/.test(root.name) ? 5 : 0
        Rectangle {
            required property int index
            readonly property bool frost: root.name.includes("snow")
            width: frost ? 3 : 1.5
            height: frost ? 3 : 6
            radius: 1.5
            color: frost ? Theme.text : Theme.blue
            property real phase: 0
            readonly property real t: (phase + index * 0.38) % 1
            x: root.width * (0.25 + 0.13 * index) - t * 3
            y: root.height * (0.53 + 0.4 * t)
            opacity: Math.sin(Math.PI * t)
            rotation: frost ? 0 : 15
            NumberAnimation on phase {
                from: 0; to: 1
                running: root.visible
                duration: root.name.includes("snow") ? 1800 : 750
                loops: Animation.Infinite
            }
        }
    }
}
