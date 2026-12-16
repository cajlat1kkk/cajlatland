import QtQuick
import "../theme"

Rectangle {
    id: root
    required property real outputX
    required property real outputY
    property rect start
    property point end
    property real fraction: 1

    function begin(client, targetX, targetY, icon) {
        const rect = Qt.rect(client.at[0] - outputX, client.at[1] - outputY, client.size[0], client.size[1])
        if (rect.x >= parent.width || rect.y >= parent.height || rect.x + rect.width <= 0 || rect.y + rect.height <= 0)
            return
        start = rect
        end = Qt.point(targetX, targetY)
        mark.source = icon ? Theme.appIcon(icon) : ""
        shrink.restart()
    }

    visible: shrink.running
    opacity: 1 - fraction * fraction
    width: start.width * (1 - fraction) + Theme.dockIcon * fraction
    height: start.height * (1 - fraction) + Theme.dockIcon * fraction
    x: start.x * (1 - fraction) + (end.x - Theme.dockIcon / 2) * fraction
    y: start.y * (1 - fraction) + (end.y - Theme.dockIcon / 2) * fraction - Math.sin(Math.PI * fraction) * 32
    radius: Theme.desktopRadius
    color: Qt.alpha(Theme.accent, 0.13)
    border.color: Qt.alpha(Theme.accent, 0.7)
    Image {
        id: mark
        anchors.centerIn: parent
        width: Math.min(64, parent.width, parent.height)
        height: width
        fillMode: Image.PreserveAspectFit
    }
    NumberAnimation {
        id: shrink
        target: root
        property: "fraction"
        from: 0
        to: 1
        duration: Theme.durationMorph
        easing.type: Easing.InOutCubic
    }
}
