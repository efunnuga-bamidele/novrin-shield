// Novrin app kit: the window's backdrop in the Novrin look. A navy gradient (165deg) with a blue
// glow at the top left, a teal one at the bottom right and a faint violet one at the top; with
// animated, two soft blobs drift slowly (never under reduced motion). Original Novrin work.
import QtQuick
import QtQuick.Shapes

Item {
    id: backdrop

    property Tokens tokens: Tokens {}
    property bool animated: false
    property bool live: true         // false while the window is hidden or minimised: nothing loops

    clip: true

    Fill {
        anchors.fill: parent
        angle: 165
        mid: 0.48
        colors: [backdrop.tokens.backdropTop, backdrop.tokens.backdropMid, backdrop.tokens.backdropBottom]
    }

    // An elliptical radial glow: rx by ry, centred at (cx, cy), fading out at fade of its radius.
    component Glow: Shape {
        id: glow
        property real cx
        property real cy
        property real rx
        property real ry
        property color tint
        property real fade: 0.6
        x: cx - rx
        y: cy - rx
        width: 2 * rx
        height: 2 * rx
        transform: Scale { origin.x: glow.rx; origin.y: glow.rx; yScale: glow.ry / glow.rx }
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: glow.rx; centerY: glow.rx; centerRadius: glow.rx
                focalX: glow.rx; focalY: glow.rx
                GradientStop { position: 0; color: glow.tint }
                GradientStop { position: glow.fade * 0.55; color: Qt.alpha(glow.tint, glow.tint.a * 0.45) }
                GradientStop { position: glow.fade; color: Qt.alpha(glow.tint, 0) }
            }
            startX: 0; startY: 0
            PathLine { x: glow.width; y: 0 }
            PathLine { x: glow.width; y: glow.height }
            PathLine { x: 0; y: glow.height }
            PathLine { x: 0; y: 0 }
        }
    }

    Glow {
        cx: 0; cy: -0.1 * backdrop.height
        rx: 900; ry: 640
        tint: backdrop.tokens.backdropBlue
    }
    Glow {
        cx: 1.05 * backdrop.width; cy: 1.1 * backdrop.height
        rx: 760; ry: 560
        tint: backdrop.tokens.backdropTeal
    }
    Glow {
        cx: 0.72 * backdrop.width; cy: -0.06 * backdrop.height
        rx: 520; ry: 380
        fade: 0.7
        tint: backdrop.tokens.backdropViolet
    }

    // The drifting blobs.
    Glow {
        id: blobBlue
        visible: backdrop.animated
        cx: 0.18 * backdrop.width + drift.offset; cy: 0.3 * backdrop.height - drift.offset / 2
        rx: 210; ry: 210
        fade: 1
        tint: Qt.alpha(backdrop.tokens.blobBlue, 0.45)
    }
    Glow {
        visible: backdrop.animated
        cx: 0.85 * backdrop.width - drift.offset; cy: 0.75 * backdrop.height + drift.offset / 2
        rx: 190; ry: 190
        fade: 1
        tint: Qt.alpha(backdrop.tokens.blobTeal, 0.45)
    }
    QtObject {
        id: drift
        property real offset: 0
    }
    SequentialAnimation {
        running: backdrop.live && backdrop.animated && backdrop.visible && !backdrop.tokens.reducedMotion
        loops: Animation.Infinite
        NumberAnimation {
            target: drift; property: "offset"; from: -40; to: 40
            duration: backdrop.tokens.durationDrift; easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: drift; property: "offset"; from: 40; to: -40
            duration: backdrop.tokens.durationDrift; easing.type: Easing.InOutSine
        }
    }
}
