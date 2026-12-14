// Novrin app kit: the Shield's score ring. A track and an arc (blue to teal while good, amber
// while it needs attention; never red) around the score, which counts up to its value, with
// "of 100" under it; the grade word sits beside the ring (or under it, with gradeBeside false)
// in the same colour. score -1: not known yet, an empty ring and a dash. Under reduced motion the
// number and the arc jump straight to the value. Original Novrin work.
import QtQuick

Item {
    id: ring

    property Tokens tokens: Tokens {}
    property int score: -1               // 0..100, -1 while unknown
    property string grade                // the grade word: Good, Fair…
    property string caption              // a line above the grade (Check-up done); empty: none
    property string outOf: "of 100"
    property bool good: score >= 80      // teal; otherwise amber
    property bool gradeBeside: true
    property real diameter: tokens.scoreRingSize

    readonly property color tint: good ? tokens.statusOk : tokens.statusAttention
    property real shown: 0               // the counted-up score
    readonly property int target: Math.max(0, Math.min(100, score))

    implicitWidth: gradeBeside ? diameter + tokens.space5 + gradeColumn.implicitWidth : Math.max(diameter, gradeColumn.implicitWidth)
    implicitHeight: gradeBeside ? Math.max(diameter, gradeColumn.implicitHeight) : diameter + tokens.space2 + gradeColumn.implicitHeight
    Accessible.name: score < 0 ? grade : score + " " + outOf + ", " + grade

    Behavior on shown {
        enabled: !ring.tokens.reducedMotion
        NumberAnimation { duration: ring.tokens.durationRingFirst; easing.type: ring.tokens.easeDecelerate }
    }
    onTargetChanged: shown = score < 0 ? 0 : target  // target, not score: its binding has updated by then
    Component.onCompleted: shown = score < 0 ? 0 : target
    onShownChanged: canvas.requestPaint()
    onTintChanged: canvas.requestPaint()

    Item {
        id: dial
        width: ring.diameter
        height: width
        x: ring.gradeBeside ? 0 : (ring.width - width) / 2
        y: ring.gradeBeside ? (ring.height - height) / 2 : 0

        Canvas {
            id: canvas
            anchors.fill: parent
            renderTarget: Canvas.Image
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const c = width / 2, w = ring.tokens.scoreRingStroke, r = c - w / 2 - 1;
                ctx.lineWidth = w;
                ctx.strokeStyle = ring.tokens.ringTrack;
                ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                const p = ring.shown / 100;
                if (p <= 0) return;
                if (ring.good) {
                    const g = ctx.createLinearGradient(c - r, c - r, c + r, c + r);
                    g.addColorStop(0, ring.tokens.ringStart);
                    g.addColorStop(1, ring.tokens.ringEnd);
                    ctx.strokeStyle = g;
                } else {
                    ctx.strokeStyle = ring.tint;
                }
                ctx.lineCap = "round";
                ctx.beginPath(); ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * p); ctx.stroke();
            }
        }
        Column {
            anchors.centerIn: parent
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: ring.score < 0 ? "–" : Math.round(ring.shown)
                color: ring.tokens.textPrimary
                font.family: ring.tokens.fontFamily
                font.pixelSize: ring.tokens.typeScore
                font.weight: ring.tokens.weightBold
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: ring.outOf
                color: ring.tokens.textTertiary
                font.family: ring.tokens.fontFamily
                font.pixelSize: ring.tokens.typeCaption
            }
        }
    }
    Column {
        id: gradeColumn
        x: ring.gradeBeside ? dial.width + ring.tokens.space5 : (ring.width - width) / 2
        y: ring.gradeBeside ? (ring.height - height) / 2 : dial.height + ring.tokens.space2
        spacing: 0
        Text {
            text: ring.caption
            visible: text.length > 0
            color: ring.tokens.textSecondary
            font.family: ring.tokens.fontFamily
            font.pixelSize: ring.tokens.typeTileTitle
            font.weight: ring.tokens.weightSemi
        }
        Text {
            anchors.horizontalCenter: ring.gradeBeside ? undefined : parent.horizontalCenter
            text: ring.grade
            visible: text.length > 0
            color: ring.score < 0 ? ring.tokens.textPrimary : ring.tint
            font.family: ring.tokens.fontFamily
            font.pixelSize: ring.tokens.typeHeroTitle
            font.weight: ring.tokens.weightBold
            font.letterSpacing: -0.02 * font.pixelSize
        }
    }
}
