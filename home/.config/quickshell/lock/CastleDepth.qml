import QtQuick
import QtQuick.Effects

// Foreground of the packaged moonlit castle only. Never sample a desktop capture.
Item {
    id: root
    required property url wallpaper
    Image {
        id: castle
        anchors.fill: parent
        source: root.wallpaper
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(width, height)
        asynchronous: true
        visible: false
    }
    Canvas {
        id: silhouette
        anchors.fill: parent
        visible: false
        layer.enabled: true
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            const scale = Math.max(width / 420, height / 234)
            c.translate((width - 420 * scale) / 2, (height - 234 * scale) / 2)
            c.scale(scale, scale)
            const ridge = [[172,168],[195,154],[205,132],[206,111],[197,103],[216,96],
                [230,84],[235,74],[236,80],[257,69],[267,82],[280,92],[296,94],
                [292,103],[284,110],[284,126],[322,152],[313,158],[315,169],[333,175],
                [319,181],[319,203],[309,207],[309,234],[192,234],[192,171]]
            c.beginPath()
            for (const [x,y] of ridge)
                c.lineTo(x,y)
            c.closePath()
            c.fillStyle = "white"
            c.fill()
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: castle
        maskEnabled: true
        maskSource: silhouette
        visible: castle.status === Image.Ready
    }
}
