import QtQuick
import QtQuick.Layouts
import "../theme"
import "../theme/Looks.js" as Looks
import "../services"
import "../components"

SettingGroup {
    id: root
    title: Tr.t("Style gallery")
    note: Tr.t("Choose a wallpaper, palette, surfaces, shadows, lock clock and motion together.")
    property int choice: -1
    readonly property var look: choice < 0 ? null : Looks.collection[choice]

    // Clear any unapplied live preview when leaving the gallery
    Component.onDestruction: ThemeService.clearPreview()
    onVisibleChanged: {
        if (!visible)
            ThemeService.clearPreview()
    }

    function pathFor(item): string {
        return WallpaperService.wallpapers.find(w => w.path.endsWith("/" + item.file))?.path ?? ""
    }

    SettingBlock {
        GridLayout {
            Layout.fillWidth: true
            columns: width < 600 ? 2 : 5
            columnSpacing: 10
            rowSpacing: 10
            Repeater {
                model: Looks.collection
                PreviewTile {
                    id: tile
                    required property int index
                    required property var modelData
                    readonly property string path: root.pathFor(modelData)
                    readonly property var pal: Palettes.byId(modelData.palette)
                    enabled: path !== ""
                    opacity: enabled ? 1 : 0.4
                    caption: modelData.name
                    stageHeight: Math.min(115, width * 0.66)
                    selected: root.choice === index
                    onPicked: {
                        root.choice = index
                        ThemeService.previewPalette(modelData.palette)
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: Theme.radiusSmall
                        color: Theme.surfaceNested
                        visible: poster.status !== Image.Ready
                        SequentialAnimation on opacity {
                            running: root.visible && poster.status === Image.Loading && Theme.motion > 0
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.4; duration: 540 }
                            NumberAnimation { to: 1; duration: 540 }
                        }
                    }
                    Image {
                        id: poster
                        anchors.fill: parent
                        anchors.margins: 6
                        source: root.visible && tile.path ? DesktopService.urlOf(tile.path) : ""
                        sourceSize.width: 440
                        sourceSize.height: 280
                        cache: false
                        asynchronous: true
                        clip: true
                        fillMode: Image.PreserveAspectCrop
                    }
                    // Inline swatch pills previewing the palette tokens
                    Row {
                        visible: tile.pal !== null
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 10
                        spacing: 4
                        Repeater {
                            model: tile.pal ? tile.pal.swatches : []
                            Rectangle {
                                required property string modelData
                                width: 10
                                height: 10
                                radius: 5
                                color: modelData
                                border.color: Theme.borderSubtle
                                border.width: 1
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeRegular
                color: Theme.panelText
                text: root.look ? root.look.name + "  ·  " + (Palettes.byId(root.look.palette)?.name ?? Tr.t("Adaptive"))
                    : Tr.t("Style gallery")
            }
            PillButton {
                visible: ThemeService.previewId !== ""
                text: Tr.t("Cancel")
                onClicked: {
                    root.choice = -1
                    ThemeService.clearPreview()
                }
            }
            PillButton {
                text: Tr.t("Apply style")
                active: true
                enabled: root.look !== null && root.pathFor(root.look) !== "" && SettingsService.arrived
                    && !WallpaperService.asked && !WallpaperService.applyProcess.running && !WallpaperService.currentProcess.running
                    && !ThemeService.persistProcess.running
                onClicked: WallpaperService.apply(root.pathFor(root.look), root.look)
            }
        }
    }
}
