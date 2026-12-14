// Novrin app kit: the round action button of the Novrin look (104 px). A breathing halo, a ring
// track with the progress arc (blue to teal, from 12 o'clock clockwise) and a glossy face whose
// gradient cross-fades per mode: idle (blue-teal), connecting (dark) or connected (teal). The label
// fits the 72 px rule: one long word gets smaller, more words wrap to two lines, never elided.
// Original Novrin work.
import QtQuick
import QtQuick.Shapes
import QtQuick.Templates as T

T.AbstractButton {
    id: control

    property Tokens tokens: Tokens {}
    property string mode: "idle"     // idle, connecting, connected
    property bool live: true         // false while the window is hidden or minimised: nothing loops
    property real progress: 0        // 0..1, the ring
    property int progressDuration: tokens.durationRingStep
    property real diameter: tokens.roundDiameter
    readonly property real face: diameter - 2 * tokens.roundFaceInset
    readonly property bool longWord: text.indexOf(" ") < 0 && text.length >= 9

    implicitWidth: diameter + 36
    implicitHeight: implicitWidth
    hoverEnabled: true
    Accessible.name: text

    property real shownProgress: progress
    Behavior on shownProgress {
        NumberAnimation { duration: control.progressDuration; easing.type: control.tokens.easeDecelerate }
    }
    onShownProgressChanged: ring.requestPaint()

    // A disc of radial glow: tint at the centre, faded out at its edge.
    component GlowDisc: Shape {
        id: disc
        property color inner
        property color middle: Qt.alpha(inner, 0)
        property real fade: 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: disc.width / 2; centerY: disc.height / 2; centerRadius: disc.width / 2
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: disc.inner }
                GradientStop { position: disc.fade * 0.5 / 0.7; color: disc.middle }
                GradientStop { position: disc.fade; color: Qt.alpha(disc.middle, 0) }
            }
            startX: 0; startY: 0
            PathLine { x: disc.width; y: 0 }
            PathLine { x: disc.width; y: disc.height }
            PathLine { x: 0; y: disc.height }
            PathLine { x: 0; y: 0 }
        }
    }

    background: Item {
        GlowDisc {  // the halo: inset -18, breathing
            id: halo
            anchors.centerIn: parent
            width: control.diameter + 36
            height: width
            inner: control.mode === "connected" ? control.tokens.haloConnected : control.tokens.haloInner
            middle: control.mode === "connected" ? Qt.alpha(control.tokens.haloConnected, 0.25) : control.tokens.haloOuter
            fade: 1
            opacity: (control.mode === "connecting" ? 0.55 : 1) * breath.opacity
            scale: breath.scale
        }
        GlowDisc {  // the face's drop glow, 0 12 30
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 12
            width: control.face + 60
            height: width
            inner: control.mode === "connected" ? control.tokens.faceConnectedGlow
                : control.mode === "connecting" ? control.tokens.faceRunningGlow : control.tokens.faceIdleGlow
            middle: Qt.alpha(inner, inner.a * 0.4)
        }
        Canvas {  // track and progress
            id: ring
            anchors.centerIn: parent
            width: control.diameter + 12
            height: width
            renderTarget: Canvas.Image
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const c = width / 2, r = control.diameter * 47 / 104;
                ctx.lineWidth = control.tokens.ringStroke;
                ctx.strokeStyle = control.tokens.ringTrack;
                ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                const p = Math.max(0, Math.min(1, control.shownProgress));
                if (p <= 0) return;
                const g = ctx.createLinearGradient(c - r, c - r, c + r, c + r);
                g.addColorStop(0, control.tokens.ringStart);
                g.addColorStop(1, control.tokens.ringEnd);
                ctx.strokeStyle = g;
                ctx.lineCap = "round";
                ctx.shadowColor = control.tokens.ringGlow;
                ctx.shadowBlur = 5;
                ctx.beginPath(); ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * p); ctx.stroke();
            }
        }
        Item {  // the face
            anchors.centerIn: parent
            width: control.face
            height: width
            scale: control.pressed ? 0.95 : control.hovered && control.enabled ? 1.04 : 1
            Behavior on scale {
                NumberAnimation { duration: control.tokens.durationPress; easing.type: control.tokens.easeSpring }
            }
            component Face: Fill {
                property string forMode
                property color shine: control.tokens.highlight
                anchors.fill: parent
                radius: width / 2
                angle: 150
                mid: 0.45
                glow: shine
                glowX: 0.34; glowY: 0.24; glowRadius: 0.42; glowFade: 1
                opacity: control.mode === forMode ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: control.tokens.durationFace } }
            }
            Face { forMode: "idle"; colors: control.tokens.faceIdle }
            Face { forMode: "connecting"; colors: control.tokens.faceRunning; shine: control.tokens.highlightRunning; mid: 0.5 }
            Face { forMode: "connected"; colors: control.tokens.faceConnected }
            Shape {  // inset top highlight, 0 1 0
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: control.mode === "connecting" ? control.tokens.insetTopRunning : control.tokens.insetTop
                    strokeWidth: 1
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: control.face / 2; centerY: control.face / 2
                        radiusX: control.face / 2 - 1; radiusY: radiusX
                        startAngle: 215; sweepAngle: 110
                    }
                }
            }
        }
    }

    contentItem: Item {
        Item {
            id: label
            anchors.centerIn: parent
            width: control.tokens.roundLabelWidth
            height: labelText.height
            component LabelText: Text {
                width: parent.width
                text: control.text
                horizontalAlignment: Text.AlignHCenter
                wrapMode: control.longWord ? Text.NoWrap : Text.WordWrap
                maximumLineCount: 2
                font.family: control.tokens.fontFamily
                font.pixelSize: control.longWord ? control.tokens.typeRoundLabelLong : control.tokens.typeRoundLabel
                font.letterSpacing: control.longWord ? -0.01 * font.pixelSize : 0
                font.weight: control.tokens.weightBold
                lineHeight: 17
                lineHeightMode: Text.FixedHeight
            }
            LabelText { y: 1; color: control.tokens.textShadow }  // the label's shadow, 0 1 6
            LabelText { id: labelText; color: control.tokens.white }
        }
    }
    onTextChanged: if (!tokens.reducedMotion) pop.restart()
    ParallelAnimation {
        id: pop
        NumberAnimation { target: label; property: "opacity"; from: 0; to: 1; duration: control.tokens.durationLabelPop }
        NumberAnimation {
            target: label; property: "scale"; from: 0.7; to: 1; duration: control.tokens.durationLabelPop
            easing.type: control.tokens.easeSpring; easing.overshoot: control.tokens.springOvershoot
        }
    }

    // The halo breathes: scale 1 > 1.06, opacity .85 > 1, 3.6 s; still under reduced motion.
    QtObject {
        id: breath
        property real scale: 1
        property real opacity: 1
    }
    SequentialAnimation {
        running: control.live && control.visible && !control.tokens.reducedMotion
        loops: Animation.Infinite
        ParallelAnimation {
            NumberAnimation { target: breath; property: "scale"; from: 1; to: 1.06; duration: control.tokens.durationBreathe / 2; easing.type: Easing.InOutSine }
            NumberAnimation { target: breath; property: "opacity"; from: 0.85; to: 1; duration: control.tokens.durationBreathe / 2; easing.type: Easing.InOutSine }
        }
        ParallelAnimation {
            NumberAnimation { target: breath; property: "scale"; from: 1.06; to: 1; duration: control.tokens.durationBreathe / 2; easing.type: Easing.InOutSine }
            NumberAnimation { target: breath; property: "opacity"; from: 1; to: 0.85; duration: control.tokens.durationBreathe / 2; easing.type: Easing.InOutSine }
        }
    }
}
