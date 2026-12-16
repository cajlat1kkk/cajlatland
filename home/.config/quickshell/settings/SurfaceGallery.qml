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
        spacing: 8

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
                stageHeight: Math.max(90, Math.min(148, width * 0.62))
                selected: root.layers.every(key => (SettingsService[key] || SettingsService.surfaceStyle) === style)
                onPicked: {
                    for (const key of root.layers)
                        SettingsService.set(key, style)
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 5
                    radius: Theme.radiusSmall
                    gradient: Gradient {
                        GradientStop { position: 0; color: Theme.accent }
                        GradientStop { position: 1; color: Theme.windowBg }
                    }
                    Image {
                        anchors.fill: parent
                        source: root.visible && root.wallpaper ? DesktopService.urlOf(root.wallpaper) : ""
                        // Downsample the poster for a soft backdrop on software renderers too.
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
                        Text {
                            anchors.centerIn: parent
                            text: "10:28"
                            color: "white"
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
                        readonly property bool light: ThemeService.activeId === "catppuccin_latte"
                        readonly property color fileColor: tile.solid ? (light ? "#eff1f5" : "#000000")
                            : tile.style === "glass" ? (light ? "#e6e9ef" : "#202732")
                            : (light ? "#f2f4f8" : "#0f1217")
                        color: !root.files ? Theme.groundOf(tile.style) : Qt.alpha(fileColor,
                            tile.solid ? 1 : SettingsService.fileManagerOpacity / 100)
                        border.color: Theme.rimOf(tile.style)
                        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                        Rectangle {
                            visible: root.files && SettingsService.fileManagerSidebarShade
                            width: parent.width * 0.30
                            height: parent.height
                            radius: parent.radius
                            color: panel.light ? (tile.solid ? "#b8dce0e8" : "#7ad7dce6")
                                : (tile.solid ? "#8c262a30" : "#520a0d12")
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
                                    color: index === 1 ? Theme.accent : (panel.light ? "#80000000" : "#80ffffff")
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
