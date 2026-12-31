// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   A N T I G R A V I T Y   M A R K                                        │
// │   antigravity stylized arch mark                                         │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Shapes

import "../theme"

// Monochrome Antigravity "A" arch mark in normalized 0..1 coordinates so it
// can be tinted to any theme indicator color at any size, matching CodexMark.
Item {
    id: root

    property color color: Theme.indicator

    implicitWidth: 16
    implicitHeight: 16

    readonly property real side: Math.min(root.width, root.height)

    Shape {
        x: (root.width - root.side) / 2
        y: (root.height - root.side) / 2
        width: root.side
        height: root.side
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            scale: Qt.size(root.side, root.side)

            // Smooth rising arch inspired by the Antigravity A-wave logo.
            PathSvg {
                path: "M0.500 0.060 C0.565 0.060 0.618 0.115 0.665 0.235 "
                    + "L0.915 0.840 C0.942 0.905 0.905 0.955 0.842 0.945 "
                    + "C0.790 0.937 0.742 0.880 0.692 0.790 "
                    + "C0.625 0.672 0.562 0.615 0.500 0.615 "
                    + "C0.438 0.615 0.375 0.672 0.308 0.790 "
                    + "C0.258 0.880 0.210 0.937 0.158 0.945 "
                    + "C0.095 0.955 0.058 0.905 0.085 0.840 "
                    + "L0.335 0.235 C0.382 0.115 0.435 0.060 0.500 0.060 Z "
                    + "M0.500 0.275 L0.385 0.545 "
                    + "C0.422 0.515 0.460 0.498 0.500 0.498 "
                    + "C0.540 0.498 0.578 0.515 0.615 0.545 Z"
            }
        }
    }
}
