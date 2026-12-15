// Novrin app kit: a rounded rectangle (or, with radius at half the size, a disc) filled with a
// three-stop linear gradient at a CSS angle (0 = up, clockwise) and, on top, an optional radial
// glow clipped to the same shape. Drawn with QtQuick.Shapes, so it needs no shader and renders in
// software too. Used by the kit's other components. Original Novrin work.
import QtQuick
import QtQuick.Shapes

Shape {
    id: fill

    property real radius: 0
    property real angle: 180
    property var colors: ["transparent", "transparent", "transparent"]
    property real mid: 0.5
    // Radial glow: centre as fractions of the size, radius as a fraction of the width.
    property color glow: "transparent"
    property real glowX: 0.5
    property real glowY: 0.5
    property real glowRadius: 0.5
    property real glowFade: 1

    readonly property real r: Math.min(radius, width / 2, height / 2)
    // The CSS gradient line: through the centre, at the angle, long enough to reach the corners.
    readonly property real dx: Math.sin(angle * Math.PI / 180)
    readonly property real dy: -Math.cos(angle * Math.PI / 180)
    readonly property real half: (Math.abs(width * dx) + Math.abs(height * dy)) / 2

    preferredRendererType: Shape.CurveRenderer

    component Outline: ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        startX: fill.r; startY: 0
        PathLine { x: fill.width - fill.r; y: 0 }
        PathArc { x: fill.width; y: fill.r; radiusX: fill.r; radiusY: fill.r }
        PathLine { x: fill.width; y: fill.height - fill.r }
        PathArc { x: fill.width - fill.r; y: fill.height; radiusX: fill.r; radiusY: fill.r }
        PathLine { x: fill.r; y: fill.height }
        PathArc { x: 0; y: fill.height - fill.r; radiusX: fill.r; radiusY: fill.r }
        PathLine { x: 0; y: fill.r }
        PathArc { x: fill.r; y: 0; radiusX: fill.r; radiusY: fill.r }
    }

    Outline {
        fillGradient: LinearGradient {
            x1: fill.width / 2 - fill.dx * fill.half; y1: fill.height / 2 - fill.dy * fill.half
            x2: fill.width / 2 + fill.dx * fill.half; y2: fill.height / 2 + fill.dy * fill.half
            GradientStop { position: 0; color: fill.colors[0] }
            GradientStop { position: fill.mid; color: fill.colors[1] }
            GradientStop { position: 1; color: fill.colors[2] }
        }
    }
    Outline {
        fillGradient: RadialGradient {
            centerX: fill.width * fill.glowX; centerY: fill.height * fill.glowY
            focalX: centerX; focalY: centerY
            centerRadius: Math.max(1, fill.width * fill.glowRadius)
            GradientStop { position: 0; color: fill.glow }
            GradientStop { position: fill.glowFade; color: Qt.alpha(fill.glow, 0) }
        }
    }
}
