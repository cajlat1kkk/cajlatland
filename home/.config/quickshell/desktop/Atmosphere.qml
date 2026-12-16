import QtQuick
import QtQuick.Shapes
import "../theme"
import "../services"

Item {
    id: root
    required property point pointer
    readonly property string effect: SettingsService.deskEffect
    clip: true

    Image {
        visible: root.effect === "parallax" && !WallpaperService.currentMotion
        source: visible && WallpaperService.currentWallpaper
            ? DesktopService.urlOf(WallpaperService.currentWallpaper) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize: Qt.size(root.width + 48, root.height + 48)
        width: root.width + 48
        height: root.height + 48
        x: -8 - 32 * root.pointer.x / Math.max(1, root.width)
        y: -8 - 32 * root.pointer.y / Math.max(1, root.height)
        Behavior on x { SmoothedAnimation { velocity: 52 } }
        Behavior on y { SmoothedAnimation { velocity: 52 } }
    }

    Shape {
        visible: root.effect === "glow"
        x: root.pointer.x - 230
        y: root.pointer.y - 230
        width: 460
        height: 460
        ShapePath {
            strokeWidth: 0
            fillGradient: RadialGradient {
                centerX: 230; centerY: 230; focalX: 230; focalY: 230; centerRadius: 230
                GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.24) }
                GradientStop { position: 1; color: Qt.alpha(Theme.accent, 0) }
            }
            PathRectangle { width: 460; height: 460 }
        }
    }

    Repeater {
        model: ["snow", "rain"].includes(root.effect) ? Math.min(140, Math.ceil(root.width / 14)) : 0
        Rectangle {
            id: particle
            required property int index
            readonly property bool rain: root.effect === "rain"
            readonly property real seed: ((index * 7919) % 101) / 101
            property real phase: 0
            readonly property real t: (phase + (index * 0.618034)) % 1
            width: rain ? 1 : 2 + seed * 3
            height: rain ? 12 + seed * 17 : width
            radius: width / 2
            color: "white"
            opacity: (0.18 + seed * 0.45) * Math.sin(Math.PI * t)
            rotation: rain ? 11 : 0
            x: ((index * 0.414214) % 1) * root.width
                + (rain ? (0.5 - t) * root.height * 0.19 : Math.sin(t * 6.28 + index) * 32)
            y: t * (root.height + height) - height
            NumberAnimation on phase {
                from: 0; to: 1
                loops: Animation.Infinite
                duration: (particle.rain ? 950 : 9000) * (1 + particle.seed)
                running: root.visible
            }
        }
    }
}
