import QtQuick
import QtQuick.Layouts
import "../theme"
import "../components"
import "../services"

SettingBlock {
    id: root
    property bool files: false
    readonly property string wallpaper: WallpaperService.currentWallpaper
    readonly property var layers: files ? ["fileManagerGround"] : ["surfaceStyle", "desktopGround", "dockGround"]

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Repeater {
            model: [
                { key: "classic", name: Tr.t("Classic") },
                { key: "glass", name: Tr.t("Glass") },
                { key: "liquid", name: Tr.t("Liquid") }
            ]

            PreviewTile {
                id: tile
                required property var modelData
                readonly property string style: modelData.key
                readonly property bool solid: style === "classic"
                caption: (selected ? "✓  " : "") + modelData.name
                stageHeight: Math.max(92, Math.min(148, width * 0.62))
                selected: root.layers.every(key => (SettingsService[key] || SettingsService.surfaceStyle) === style)
                onPicked: {
                    for (const key of root.layers)
                        SettingsService.set(key, style)
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: Theme.radiusSmall
                    gradient: Gradient {
                        GradientStop { position: 0; color: Theme.bgElevated }
                        GradientStop { position: 1; color: Theme.bgDeep }
                    }
                    Image {
                        anchors.fill: parent
                        source: root.visible && root.wallpaper ? DesktopService.urlOf(root.wallpaper) : ""
                        smooth: true
                        asynchronous: true
                        sourceSize.width: root.files && !tile.solid ? (tile.style === "liquid" ? 28 : 48) : 512
                        fillMode: Image.PreserveAspectCrop
                        clip: true
                    }

                    Rectangle {
                        visible: !root.files
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width * 0.48
                        height: 20
                        y: -4
                        radius: 7
                        color: Theme.groundOf(tile.style)
                        border.color: Theme.rimOf(tile.style)
                        Text {
                            anchors.centerIn: parent
                            text: "10:28"
                            color: Theme.text
                            font.pixelSize: 9
                            font.family: Theme.fontFamily
                        }
                    }

                    Rectangle {
                        id: panel
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: root.files ? parent.height * 0.13 : 7
                        width: parent.width * (root.files ? 0.82 : 0.68)
                        height: root.files ? parent.height * 0.74 : 26
                        radius: Math.min(Theme.desktopRadius / 2, height / 2)
                        color: !root.files ? Theme.groundOf(tile.style)
                            : Qt.alpha(tile.solid ? Theme.bgDeep : Theme.surfaceCard,
                                tile.solid ? 1 : SettingsService.fileManagerOpacity / 100)
                        border.color: Theme.rimOf(tile.style)
                        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                        Rectangle {
                            visible: root.files && SettingsService.fileManagerSidebarShade
                            width: parent.width * 0.30
                            height: parent.height
                            radius: parent.radius
                            color: Qt.alpha(Theme.sidebarBg, tile.solid ? 0.92 : 0.68)
                        }
                        Column {
                            visible: root.files
                            x: panel.width * 0.06
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5
                            Repeater {
                                model: 4
                                Rectangle {
                                    required property int index
                                    width: panel.width * 0.18
                                    height: 3
                                    radius: 1.5
                                    color: index === 1 ? Theme.accent : Qt.alpha(Theme.textPrimary, 0.36)
                                }
                            }
                        }
                        Grid {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: root.files ? panel.width * 0.15 : 0
                            columns: root.files ? 3 : 4
                            spacing: 4
                            Repeater {
                                model: root.files ? 6 : 4
                                Rectangle {
                                    required property int index
                                    width: Math.min(14, panel.width * 0.14)
                                    height: width
                                    radius: 3
                                    color: root.files || index === 0 ? Theme.accent
                                        : [Theme.accent, Theme.green, Theme.red, Theme.text][index]
                                    Rectangle {
                                        visible: root.files
                                        width: parent.width * 0.5
                                        height: 3
                                        y: -1
                                        radius: 1
                                        color: parent.color
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
