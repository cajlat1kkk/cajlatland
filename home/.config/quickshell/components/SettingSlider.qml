// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G   S L I D E R                                            │
// │   Graphite Studio slider with inline numeric input                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

import "../theme"

Item {
    id: root

    property string label: ""
    property real value: 0
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property int decimals: 0
    property string unit: ""
    property string reading: `${root.value.toFixed(root.decimals)}${root.unit}`
    property bool locked: false
    property string reason: ""

    signal moved(real value)

    readonly property bool standaloneCard: parent !== null && parent.joinedCard === false

    Layout.fillWidth: true
    implicitHeight: Math.max(root.standaloneCard ? 58 : 48, body.implicitHeight + 20)
    opacity: root.locked ? 0.5 : 1

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    HoverHandler { id: rowHover }

    Rectangle {
        z: -1
        anchors.fill: parent
        visible: root.standaloneCard
        radius: 8
        color: rowHover.hovered && !root.locked
            ? Qt.tint(Theme.cardBg, Qt.rgba(1, 1, 1, Theme.lightPanels ? 0 : 0.025))
            : Theme.cardBg
        border.color: rowHover.hovered && !root.locked ? Theme.borderStrong : Theme.cardBorder
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    }

    SettingDivider {}

    RowLayout {
        id: body

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 14

        SettingLabel {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            label: root.label
            locked: root.locked
            reason: root.reason
        }

        Item {
            Layout.preferredWidth: 224
            Layout.preferredHeight: 20
            Layout.alignment: Qt.AlignVCenter
            enabled: !root.locked

            Rectangle {
                id: track

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 5
                radius: Theme.radiusPill
                color: Theme.themedIn(QsWindow.window) ? Theme.controlBg : Theme.surfaceHoverIn(QsWindow.window)

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * slider.position
                    radius: Theme.radiusPill
                    color: Theme.accent
                }
            }

            Rectangle {
                x: track.width * slider.position - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: slider.pressed || slider.hovered ? 16 : 14
                height: width
                radius: Theme.radiusPill
                color: Theme.accent
                border.color: Theme.themedIn(QsWindow.window) ? Theme.cardBg : Theme.island
                border.width: 2

                Behavior on width {
                    NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing }
                }
            }

            Slider {
                id: slider

                anchors.fill: parent
                from: root.from
                to: root.to
                stepSize: root.stepSize
                opacity: 0
                onMoved: root.moved(slider.value)
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse
                onWheel: event => {
                    const direction = event.angleDelta.y > 0 ? 1 : -1
                    root.moved(Math.min(root.to, Math.max(root.from,
                        root.value + direction * root.stepSize)))
                }
            }

            Binding {
                target: slider
                property: "value"
                value: root.value
                when: !slider.pressed
                restoreMode: Binding.RestoreBindingOrValue
            }
        }

        Item {
            id: readingSlot

            property bool editing: false

            Layout.preferredWidth: readingSlot.editing
                ? 68 : Math.max(48, readout.implicitWidth)
            Layout.preferredHeight: 24
            Layout.alignment: Qt.AlignVCenter
            enabled: !root.locked

            function commit(entered: string): void {
                const parsed = parseFloat(entered.replace(",", "."))
                if (isNaN(parsed))
                    return
                let wanted = Math.min(root.to, Math.max(root.from, parsed))
                if (root.stepSize > 0)
                    wanted = root.from + Math.round(
                        (wanted - root.from) / root.stepSize) * root.stepSize
                wanted = Math.min(root.to, Math.max(root.from, wanted))
                root.moved(wanted)
            }

            function nudge(direction: int): void {
                const wanted = Math.min(root.to, Math.max(root.from,
                    root.value + direction * root.stepSize))
                root.moved(wanted)
                editor.text = wanted.toFixed(root.decimals)
            }

            Text {
                id: readout

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !readingSlot.editing
                text: root.reading
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSmall
                color: readingMouse.containsMouse ? Theme.inkIn(QsWindow.window) : Theme.mutedIn(QsWindow.window)

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
            }

            MouseArea {
                id: readingMouse

                anchors.fill: parent
                visible: !readingSlot.editing
                hoverEnabled: true
                cursorShape: Qt.IBeamCursor
                onClicked: {
                    readingSlot.editing = true
                    editor.text = root.value.toFixed(root.decimals)
                    editor.forceActiveFocus()
                    editor.selectAll()
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: readingSlot.editing
                radius: Theme.radiusSmall - 3
                color: Theme.themedIn(QsWindow.window) ? Theme.surfaceNested : Theme.island
                border.color: Theme.accent
                border.width: 1

                TextInput {
                    id: editor

                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.inkIn(QsWindow.window)
                    selectByMouse: true
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    clip: true
                    validator: RegularExpressionValidator {
                        regularExpression: /-?[0-9]*[.,]?[0-9]*/
                    }

                    Keys.onEscapePressed: readingSlot.editing = false
                    Keys.onUpPressed: readingSlot.nudge(1)
                    Keys.onDownPressed: readingSlot.nudge(-1)

                    onEditingFinished: {
                        if (!readingSlot.editing)
                            return
                        readingSlot.editing = false
                        readingSlot.commit(editor.text)
                    }
                }
            }
        }
    }
}
