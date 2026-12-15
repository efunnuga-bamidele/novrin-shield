// Novrin app kit: a small status dot with a soft glow of its colour. status: ok, attn, unknown,
// waiting, connecting or off (a hollow ring); pulse blinks it once a second (connecting), never
// under reduced motion. Original Novrin work.
import QtQuick
import QtQuick.Shapes

Item {
    id: dot

    property Tokens tokens: Tokens {}
    property string status: "ok"
    property int size: tokens.statusDot
    property bool pulse: false
    property bool live: true         // false while the window is hidden or minimised: nothing loops

    readonly property color tint: status === "ok" ? tokens.statusOk
        : status === "attn" ? tokens.statusAttention
        : status === "connecting" ? tokens.statusConnecting
        : status === "unknown" ? tokens.statusUnknown
        : tokens.textTertiary
    readonly property color glowTint: status === "ok" ? tokens.statusOkGlow
        : status === "attn" ? tokens.statusAttentionGlow
        : status === "connecting" ? tokens.statusConnectingGlow
        : tokens.transparent

    implicitWidth: size
    implicitHeight: size

    Shape {  // the glow, 0 0 10 in the status colour
        anchors.centerIn: parent
        width: dot.size + 20
        height: width
        visible: dot.glowTint.a > 0
        opacity: core.opacity
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: (dot.size + 20) / 2; centerY: centerX; centerRadius: centerX
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: dot.glowTint }
                GradientStop { position: dot.size / (dot.size + 20); color: Qt.alpha(dot.glowTint, dot.glowTint.a * 0.5) }
                GradientStop { position: 1; color: Qt.alpha(dot.glowTint, 0) }
            }
            startX: 0; startY: 0
            PathLine { x: dot.size + 20; y: 0 }
            PathLine { x: dot.size + 20; y: dot.size + 20 }
            PathLine { x: 0; y: dot.size + 20 }
            PathLine { x: 0; y: 0 }
        }
    }
    Rectangle {
        id: core
        anchors.fill: parent
        radius: width / 2
        color: dot.status === "off" ? dot.tokens.transparent : dot.tint
        border.width: dot.status === "off" ? 1.5 : 0
        border.color: dot.tint
        opacity: dot.status === "waiting" ? dot.tokens.waitingOpacity : 1
    }
    SequentialAnimation {
        running: dot.live && dot.pulse && dot.visible && !dot.tokens.reducedMotion
        loops: Animation.Infinite
        onRunningChanged: if (!running) core.opacity = Qt.binding(() => dot.status === "waiting" ? dot.tokens.waitingOpacity : 1)
        NumberAnimation { target: core; property: "opacity"; from: 1; to: 0.35; duration: 500; easing.type: Easing.InOutSine }
        NumberAnimation { target: core; property: "opacity"; from: 0.35; to: 1; duration: 500; easing.type: Easing.InOutSine }
    }
}
