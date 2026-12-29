// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   C O N T A I N E R S   P A N E L                                        │
// │   docker and podman containers in the island                             │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../../theme"
import "../../services"
import "../../components"

Item {
    id: root

    signal closed()

    Component.onCompleted: ContainersService.subscribe()
    Component.onDestruction: ContainersService.release()

    component ActionGlyph: Rectangle {
        id: btn

        property string icon: ""
        property bool destructive: false
        property bool enabledButton: true
        signal clicked()

        width: 30
        height: 30
        radius: Theme.radiusPill
        color: btn.enabledButton && btnMouse.containsMouse
            ? (btn.destructive ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18) : Theme.surfaceHoverIn(QsWindow.window))
            : Theme.island
        opacity: btn.enabledButton ? 1 : 0.45

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

        Text {
            anchors.centerIn: parent
            text: btn.icon
            font.family: Theme.fontMono
            font.pixelSize: 15
            color: btn.destructive && btnMouse.containsMouse ? Theme.red : Theme.text
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.enabledButton
            cursorShape: btn.enabledButton ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: btn.clicked()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "󰡨"
                font.family: Theme.fontMono
                font.pixelSize: 18
                color: Theme.accent
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: ContainersService.runtime === "podman"
                        ? Tr.t("Podman containers")
                        : (ContainersService.runtime === "docker" ? Tr.t("Docker containers") : Tr.t("Containers"))
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (!ContainersService.loaded)
                            return Tr.t("Checking runtime…")
                        if (!ContainersService.available)
                            return Tr.t("Runtime unavailable")
                        if (ContainersService.containers.length === 0)
                            return Tr.t("No containers")
                        return Tr.t("%1 running · %2 total")
                            .arg(ContainersService.runningCount)
                            .arg(ContainersService.containers.length)
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    color: Theme.barMuted
                }
            }

            IconButton {
                icon: "󰑐"
                iconSize: 14
                onClicked: ContainersService.refresh()
            }
        }

        Text {
            visible: ContainersService.error !== ""
            Layout.fillWidth: true
            text: ContainersService.error
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.red
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: ContainersService.loaded && (!ContainersService.available || ContainersService.containers.length === 0)

            Column {
                anchors.centerIn: parent
                spacing: 6

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "󰡨"
                    font.family: Theme.fontMono
                    font.pixelSize: 30
                    color: Theme.barMuted
                    opacity: 0.6
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: !ContainersService.available
                        ? Tr.t("Docker or Podman daemon is not running")
                        : Tr.t("No containers found")
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.barMuted
                }
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: ContainersService.containers.length > 0
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds

            model: ScriptModel {
                values: ContainersService.containers
                objectProp: "id"
            }

            delegate: Rectangle {
                id: row

                required property var modelData
                readonly property bool busy: ContainersService.busyId === row.modelData.id

                width: list.width
                height: ContainersService.rowHeight
                radius: Theme.radiusMedium
                color: Theme.surfaceCard
                border.color: row.modelData.running ? Theme.accentBorder : Theme.cardBorder
                border.width: 1
                opacity: row.busy ? 0.6 : 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Rectangle {
                        width: 44
                        height: 44
                        radius: 11
                        color: row.modelData.running ? Theme.accentWash : Theme.controlBg
                        border.color: row.modelData.running ? Theme.accentBorder : Theme.cardBorder
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "󰡨"
                            font.family: Theme.fontMono
                            font.pixelSize: 22
                            color: row.modelData.running ? Theme.accent : Theme.barMuted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.image
                            elide: Text.ElideRight
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLabel
                            color: Theme.barMuted
                        }

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.ports
                                ? `${row.modelData.status} · ${row.modelData.ports}`
                                : row.modelData.status
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            color: row.modelData.running ? Theme.accent : Theme.barMuted
                        }
                    }

                    Row {
                        spacing: 6

                        ActionGlyph {
                            icon: row.modelData.running ? "󰓛" : "󰐊"
                            destructive: row.modelData.running
                            enabledButton: !row.busy
                            onClicked: row.modelData.running
                                ? ContainersService.stop(row.modelData.id)
                                : ContainersService.start(row.modelData.id)
                        }

                        ActionGlyph {
                            icon: "󰜉"
                            enabledButton: !row.busy && row.modelData.running
                            onClicked: ContainersService.restart(row.modelData.id)
                        }

                        ActionGlyph {
                            icon: "󰆍"
                            enabledButton: row.modelData.running
                            onClicked: {
                                ContainersService.openShell(row.modelData.id)
                                root.closed()
                            }
                        }

                        ActionGlyph {
                            icon: "󰌑"
                            enabledButton: true
                            onClicked: {
                                ContainersService.openLogs(row.modelData.id)
                                root.closed()
                            }
                        }
                    }
                }
            }
        }
    }
}
