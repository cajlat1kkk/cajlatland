// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E G M E N T E D   C O N T R O L                                      │
// │   Graphite Studio pill segmented picker                                  │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell

import "../theme"

Rectangle {
    id: root

    property var options: []
    property string current: ""
    property int iconSize: Theme.fontSizeRegular + 2
    property bool labelled: false
    property bool stretch: false
    property int tipGap: 8

    signal selected(string id)

    property Item hovered: null

    implicitWidth: layout.implicitWidth + 6
    implicitHeight: Theme.segmentHeight
    radius: Theme.radiusPill
    opacity: root.enabled ? 1 : 0.42

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
    color: Theme.themedIn(QsWindow.window) ? Theme.surfaceNested : Theme.surfaceIn(QsWindow.window)
    border.color: Theme.borderIn(QsWindow.window)
    border.width: 1

    RowLayout {
        id: layout
        anchors.centerIn: parent
        width: root.stretch ? root.width - 6 : implicitWidth
        spacing: 2

        Repeater {
            model: root.options

            Rectangle {
                id: segment
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: segment.modelData.label ?? ""
                Accessible.onPressAction: root.selected(segment.modelData.id)
                Keys.onReturnPressed: root.selected(segment.modelData.id)
                Keys.onEnterPressed: root.selected(segment.modelData.id)
                Keys.onSpacePressed: root.selected(segment.modelData.id)
                border.width: activeFocus ? 1.5 : 0
                border.color: Theme.accent

                required property var modelData
                readonly property bool active: segment.modelData.id === root.current
                readonly property bool glyph: (segment.modelData.icon ?? "") !== ""
                readonly property bool iconOnly: segment.glyph && !root.labelled

                Layout.preferredHeight: root.implicitHeight - 6
                Layout.fillWidth: root.stretch
                Layout.preferredWidth: segment.iconOnly
                    ? Layout.preferredHeight
                    : Math.max(60, content.implicitWidth + 22)
                radius: Theme.radiusPill
                color: segment.active
                    ? (segmentMouse.containsMouse ? Theme.accentHover : Theme.accent)
                    : (segmentMouse.containsMouse ? Theme.hoverWash : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                Row {
                    id: content

                    readonly property color ink: segment.active ? Theme.accentText
                        : (segmentMouse.containsMouse ? Theme.inkIn(QsWindow.window) : Theme.mutedIn(QsWindow.window))

                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: segment.glyph
                        text: segment.modelData.icon ?? ""
                        font.family: Theme.fontMono
                        font.pixelSize: root.iconSize
                        font.weight: segment.active ? Font.DemiBold : Font.Normal
                        color: content.ink
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !segment.iconOnly
                        text: segment.modelData.label ?? ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: segment.active ? Font.DemiBold : Font.Medium
                        color: content.ink
                    }
                }

                MouseArea {
                    id: segmentMouse
                    anchors.fill: parent
                    enabled: root.enabled
                    hoverEnabled: true
                    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.selected(segment.modelData.id)
                    onContainsMouseChanged: {
                        if (containsMouse)
                            root.hovered = segment
                        else if (root.hovered === segment)
                            root.hovered = null
                    }
                }
            }
        }
    }

    Item {
        id: tip

        property Item target: null

        Binding on target {
            when: root.hovered !== null && root.hovered.iconOnly
            value: root.hovered
            restoreMode: Binding.RestoreNone
        }

        visible: opacity > 0
        opacity: root.hovered !== null && root.hovered.iconOnly ? 1 : 0
        x: tip.target === null ? 0
            : layout.x + tip.target.x + (tip.target.width - tip.width) / 2
        y: -tip.height - root.tipGap
        width: tipText.implicitWidth + 20
        height: 28

        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
        Behavior on x {
            enabled: tip.opacity > 0
            NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing }
        }

        Rectangle {
            id: tipBg
            anchors.fill: parent
            radius: Theme.radiusPopover
            color: Theme.popoverBg
            border.color: Theme.borderSubtle
            border.width: 1
        }

        MultiEffect {
            source: tipBg
            anchors.fill: tipBg
            shadowEnabled: true
            shadowColor: Theme.popoverShadow
            shadowBlur: 0.55
            shadowVerticalOffset: 4
        }

        Text {
            id: tipText
            anchors.centerIn: parent
            text: tip.target === null ? "" : tip.target.modelData.label
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.Medium
            color: Theme.inkIn(QsWindow.window)
        }
    }
}
