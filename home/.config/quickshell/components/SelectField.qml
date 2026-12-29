// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E L E C T   F I E L D                                                │
// │   Graphite Studio custom dropdown select (no native chrome)              │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell

import "../theme"

Item {
    id: root

    // Entries: [{ id, label, subtitle? }]
    property var options: []
    property string current: ""
    property string placeholder: ""
    property int minWidth: 200
    property bool pill: false

    signal selected(string id)

    readonly property var activeOption:
        root.options.find(opt => opt.id === root.current) ?? null

    implicitWidth: Math.max(root.minWidth, triggerRow.implicitWidth + 32)
    implicitHeight: 34

    Rectangle {
        id: trigger
        anchors.fill: parent
        radius: root.pill ? Theme.radiusPill : Theme.radiusSmall
        color: popup.visible || triggerMouse.containsMouse
            ? Theme.controlHover : Theme.surfaceIn(QsWindow.window)
        border.color: popup.visible ? Theme.accent
            : (triggerMouse.containsMouse ? Theme.borderStrong : Theme.borderIn(QsWindow.window))
        border.width: 1

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

        RowLayout {
            id: triggerRow
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.activeOption ? root.activeOption.label : root.placeholder
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                color: root.activeOption ? Theme.inkIn(QsWindow.window) : Theme.dimIn(QsWindow.window)
            }

            LucideIcon {
                name: "chevron-down"
                size: 16
                color: popup.visible ? Theme.accent : Theme.mutedIn(QsWindow.window)
                rotation: popup.visible ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing } }
            }
        }

        MouseArea {
            id: triggerMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.enabled
            cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: popup.visible ? popup.close() : popup.open()
        }
    }

    Popup {
        id: popup
        y: root.height + 6
        width: Math.max(root.width, 220)
        padding: 6
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        background: Item {
            Rectangle {
                id: popBg
                anchors.fill: parent
                radius: Theme.radiusPopover
                color: Theme.popoverBg
                border.color: Theme.borderSubtle
                border.width: 1
            }

            MultiEffect {
                source: popBg
                anchors.fill: popBg
                shadowEnabled: true
                shadowColor: Theme.popoverShadow
                shadowBlur: 0.7
                shadowVerticalOffset: 8
            }
        }

        contentItem: ListView {
            implicitHeight: Math.min(264, contentHeight)
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: root.options

            delegate: Rectangle {
                id: optRow
                required property var modelData
                readonly property bool isCurrent: optRow.modelData.id === root.current

                width: ListView.view.width
                height: (optRow.modelData.subtitle ?? "") !== "" ? 46 : 38
                radius: Theme.radiusSmall - 2
                color: optRow.isCurrent ? Theme.accentWash
                    : (optMouse.containsMouse ? Theme.hoverWash : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: optRow.modelData.label ?? ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: optRow.isCurrent ? Font.DemiBold : Font.Normal
                            color: optRow.isCurrent ? Theme.accent : Theme.inkIn(QsWindow.window)
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: (optRow.modelData.subtitle ?? "") !== ""
                            text: optRow.modelData.subtitle ?? ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            color: Theme.mutedIn(QsWindow.window)
                        }
                    }

                    LucideIcon {
                        visible: optRow.isCurrent
                        name: "check"
                        size: 16
                        color: Theme.accent
                    }
                }

                MouseArea {
                    id: optMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popup.close()
                        root.selected(optRow.modelData.id)
                    }
                }
            }
        }
    }
}
