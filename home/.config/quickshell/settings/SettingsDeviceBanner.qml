// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E T T I N G S   D E V I C E   B A N N E R                            │
// │   Windows 11 Home & System hero header with live desktop preview         │
// │                                                                          │
// │   github.com/cajlat1kkk/cajlatland                                       │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

import "../theme"
import "../services"
import "../components"

Rectangle {
    id: banner

    property string hostName: "cajlatland"
    property bool hasUpdatesAttention: false
    property bool showChips: true

    signal openMachine()
    signal openNetwork()
    signal openPersonalization()
    signal openUpdates()

    readonly property var statusChips: [
        {
            id: "network",
            icon: "island",
            dot: false,
            title: NetworkService.connectionName,
            subtitle: NetworkService.online ? Tr.t("Connected") : Tr.t("Offline"),
            attention: false
        },
        {
            id: "theme",
            icon: "",
            dot: true,
            title: Theme.activeName,
            subtitle: Tr.t("Personalization"),
            attention: false
        },
        {
            id: "updates",
            icon: "refresh",
            dot: false,
            title: VersionService.behind > 0 ? Tr.t("Updates waiting")
                : ((VersionService.unsynced || VersionService.pendingFilesCount > 0)
                    ? Tr.t("Changes pending") : Tr.t("Up to date")),
            subtitle: Tr.t("Update & Recovery"),
            attention: banner.hasUpdatesAttention
        }
    ]

    Layout.fillWidth: true
    implicitHeight: bannerFlow.implicitHeight + 36
    radius: 10
    color: Theme.cardBg
    border.color: Theme.cardBorder
    border.width: 1

    RowLayout {
        id: bannerFlow
        anchors.fill: parent
        anchors.margins: 18
        spacing: 18

        // Live desktop wallpaper monitor thumbnail
        ClippingRectangle {
            Layout.preferredWidth: 136
            Layout.preferredHeight: 82
            Layout.alignment: Qt.AlignVCenter
            radius: 7
            color: Theme.bgDeep
            border.color: Theme.borderStrong
            border.width: 2
            contentUnderBorder: true

            Image {
                id: wallPreview
                anchors.fill: parent
                source: WallpaperService.currentWallpaper !== ""
                    ? DesktopService.urlOf(WallpaperService.currentWallpaper) : ""
                visible: source !== "" && status === Image.Ready
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                sourceSize.width: 320
                sourceSize.height: 200
            }

            Rectangle {
                anchors.fill: parent
                visible: !wallPreview.visible
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.bgElevated }
                    GradientStop { position: 1.0; color: Theme.surfaceNested }
                }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.topMargin: 5
                anchors.horizontalCenter: parent.horizontalCenter
                width: 48
                height: 4
                radius: 2
                color: Qt.alpha(Theme.text, 0.78)
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                anchors.horizontalCenter: parent.horizontalCenter
                width: 42
                height: 5
                radius: 2
                color: Qt.alpha(Theme.accent, 0.88)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            RowLayout {
                spacing: 8

                Text {
                    text: banner.hostName
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: Theme.panelText
                }

                Rectangle {
                    visible: VersionService.version !== ""
                    implicitWidth: verTag.implicitWidth + 12
                    implicitHeight: 20
                    radius: Theme.radiusPill
                    color: Theme.controlBg
                    border.color: Theme.cardBorder
                    border.width: 1

                    Text {
                        id: verTag
                        anchors.centerIn: parent
                        text: VersionService.version
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                        color: Theme.panelMuted
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: {
                    const parts = []
                    if (StatsService.cpuModel)
                        parts.push(StatsService.cpuModel)
                    if (StatsService.memoryTotal > 0)
                        parts.push(Tr.t("%1 GiB").arg((StatsService.memoryTotal / 1073741824).toFixed(0)))
                    return parts.length > 0 ? parts.join(" · ") : "Cajlatland · Hyprland"
                }
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: 12
                color: Theme.panelMuted
            }

            Text {
                text: Tr.t("System details")
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                color: sysLinkMouse.containsMouse ? Theme.accentHover : Theme.panelAccent

                MouseArea {
                    id: sysLinkMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: banner.openMachine()
                }
            }
        }

        // Windows 11 quick status chips
        Row {
            visible: banner.showChips && banner.width >= 660
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Repeater {
                model: banner.statusChips

                Rectangle {
                    id: chip
                    required property var modelData

                    implicitWidth: Math.max(124, chipRow.implicitWidth + 20)
                    implicitHeight: 48
                    radius: 8
                    color: chipMouse.containsMouse ? Theme.hoverWash : "transparent"
                    border.color: chipMouse.containsMouse ? Theme.cardBorder : "transparent"
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                    RowLayout {
                        id: chipRow
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Item {
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26

                            Rectangle {
                                visible: chip.modelData.dot
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                radius: Theme.radiusPill
                                color: Theme.accent
                                border.color: Theme.borderStrong
                                border.width: 1
                            }

                            LucideIcon {
                                visible: chip.modelData.icon !== ""
                                anchors.centerIn: parent
                                name: chip.modelData.icon
                                size: 19
                                color: chip.modelData.attention ? Theme.panelAccent : Theme.panelText
                            }

                            Rectangle {
                                visible: chip.modelData.attention
                                anchors.top: parent.top
                                anchors.right: parent.right
                                width: 7
                                height: 7
                                radius: Theme.radiusPill
                                color: Theme.accent
                            }
                        }

                        ColumnLayout {
                            spacing: 1

                            Text {
                                text: chip.modelData.title
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.panelText
                            }

                            Text {
                                text: chip.modelData.subtitle
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.panelMuted
                            }
                        }
                    }

                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (chip.modelData.id === "network")
                                banner.openNetwork()
                            else if (chip.modelData.id === "theme")
                                banner.openPersonalization()
                            else if (chip.modelData.id === "updates")
                                banner.openUpdates()
                        }
                    }
                }
            }
        }
    }
}
