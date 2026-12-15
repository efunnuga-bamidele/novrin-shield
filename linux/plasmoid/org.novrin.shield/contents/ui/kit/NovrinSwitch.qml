// Novrin app kit: an on/off switch in the Novrin look, 48x28: a glass track that fills with the
// blue-to-teal gradient when on, and a white knob that springs across; the focus ring around it
// while it has the keyboard's focus. Original Novrin work.
import QtQuick
import QtQuick.Templates as T

T.Switch {
    id: control

    property Tokens tokens: Tokens {}

    implicitWidth: tokens.switchWidth
    implicitHeight: tokens.switchHeight
    hoverEnabled: true
    Accessible.name: text

    indicator: Item {
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent
            radius: control.tokens.radiusSwitch
            color: control.tokens.switchOffTrack
            border.width: 1
            border.color: control.tokens.glassBorder
        }
        Fill {
            anchors.fill: parent
            radius: control.tokens.radiusSwitch
            angle: 135
            colors: control.tokens.switchOnGradient
            opacity: control.checked ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: control.tokens.durationHover } }
        }
        Rectangle {  // the focus ring, 2px just outside the track
            anchors.fill: parent
            anchors.margins: -3
            radius: control.tokens.radiusSwitch + 3
            color: control.tokens.transparent
            border.width: 2
            border.color: control.tokens.focusRing
            visible: control.visualFocus
        }
        Rectangle {  // the knob's shadow, 0 2 6
            x: knob.x
            y: knob.y + 2
            width: knob.width
            height: width
            radius: width / 2
            color: control.tokens.switchKnobShadow
            scale: 1.12
        }
        Rectangle {
            id: knob
            readonly property real inset: (control.height - control.tokens.switchKnobSize) / 2
            x: control.checked ? control.width - width - inset : inset
            y: inset
            width: control.tokens.switchKnobSize
            height: width
            radius: width / 2
            color: control.tokens.switchKnob
            Behavior on x {
                NumberAnimation {
                    duration: control.tokens.durationPress
                    easing.type: control.tokens.easeSpring
                    easing.overshoot: control.tokens.springOvershoot
                }
            }
        }
    }
    contentItem: Item {}
}
