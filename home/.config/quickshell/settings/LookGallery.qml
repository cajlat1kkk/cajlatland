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

    function pathFor(item): string {
        return WallpaperService.wallpapers.find(w => w.path.endsWith("/" + item.file))?.path ?? ""
    }

    SettingBlock {
        GridLayout {
            Layout.fillWidth: true
            columns: width < 600 ? 2 : 5
            columnSpacing: 8
            rowSpacing: 8
            Repeater {
                model: Looks.collection
                PreviewTile {
                    id: tile
                    required property int index
                    required property var modelData
                    readonly property string path: root.pathFor(modelData)
                    enabled: path !== ""
                    opacity: enabled ? 1 : 0.4
                    caption: modelData.name
                    stageHeight: Math.min(115, width * 0.66)
                    selected: root.choice === index
                    onPicked: root.choice = index
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 5
                        radius: Theme.radiusSmall
                        color: Theme.controlBg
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
                        anchors.margins: 5
                        source: root.visible && tile.path ? DesktopService.urlOf(tile.path) : ""
                        sourceSize.width: 440
                        asynchronous: true
                        clip: true
                        fillMode: Image.PreserveAspectCrop
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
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
