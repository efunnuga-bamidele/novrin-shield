// The Novrin Shield design kit (contents/ui/kit) on one sheet, to compare with the approved mockups:
// the check-up done summary (ScoreRing), the running layout (a 2x2 active check hero beside the
// tiles), the tiles in each status, the round action, the score ring, switches and dots, the
// emblems and the idle hero. Dev only: rendered by tools/render/render-shield.sh OUTDIR PREFIX kit;
// not packaged.
import QtQuick
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import "../../linux/plasmoid/org.novrin.shield/contents/ui/kit" as Kit

// A PlasmoidItem only because the grabber shows a fullRepresentation.
PlasmoidItem {
    fullRepresentation: sheetComponent

    Component {
        id: sheetComponent
        Item {
            id: sheet
            width: 1056
            height: 1520

            readonly property Kit.Tokens tokens: Kit.Tokens {}
            readonly property real cell: (width - 2 * tokens.gutter - 2 * tokens.tileGap) / 3
            readonly property int tileHeight: 164
            function img(name) { return Qt.resolvedUrl("../../linux/plasmoid/org.novrin.shield/contents/images/emblem-" + name + ".svg"); }

            component Label: Text {
                color: sheet.tokens.textTertiary
                font.family: sheet.tokens.fontFamily
                font.pixelSize: sheet.tokens.typeCaption
            }
            component Tile: Kit.GlassTile {
                width: sheet.cell
                height: sheet.tileHeight
                tokens: sheet.tokens
            }
            // A check's item line on the hero: a turning arc (still under reduced motion) and its text.
            component ItemLine: Rectangle {
                id: line
                property string text
                width: 260; height: 32
                radius: sheet.tokens.radiusRow
                color: sheet.tokens.heroStepFill
                Shape {
                    id: spinner
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: sheet.tokens.textPrimary
                        strokeWidth: 2
                        capStyle: ShapePath.RoundCap
                        PathAngleArc { centerX: 8; centerY: 8; radiusX: 7; radiusY: 7; startAngle: 0; sweepAngle: 270 }
                    }
                    RotationAnimation on rotation {
                        running: !sheet.tokens.reducedMotion
                        from: 0; to: 360; duration: 1000; loops: Animation.Infinite
                    }
                }
                Text {
                    x: 40; anchors.verticalCenter: parent.verticalCenter
                    text: line.text
                    color: sheet.tokens.textPrimary
                    font.family: sheet.tokens.fontFamily
                    font.pixelSize: sheet.tokens.typeBodySmall
                }
            }

            Kit.NovrinBackdrop { anchors.fill: parent; tokens: sheet.tokens }

            Column {
                x: sheet.tokens.gutter
                y: sheet.tokens.gutter
                width: sheet.width - 2 * sheet.tokens.gutter
                spacing: sheet.tokens.tileGap

                // Check-up done: the score ring and the counts.
                Kit.GlassTile {
                    width: parent.width
                    height: 136
                    tokens: sheet.tokens
                    radius: sheet.tokens.radiusCard
                    Kit.ScoreRing {
                        id: doneRing
                        anchors.verticalCenter: parent.verticalCenter
                        x: sheet.tokens.space2
                        tokens: sheet.tokens
                        score: 60
                        grade: "Fair"
                        caption: "Check-up done"
                    }
                    Row {
                        x: doneRing.x + sheet.tokens.scoreRingSize + sheet.tokens.space5
                        y: doneRing.y + doneRing.height - 22
                        spacing: sheet.tokens.space4
                        Repeater {
                            model: [["attn", "3 need attention"], ["unknown", "1 couldn’t be checked"], ["ok", "2 OK"]]
                            delegate: Row {
                                required property var modelData
                                spacing: 6
                                Kit.StatusDot { anchors.verticalCenter: parent.verticalCenter; tokens: sheet.tokens; status: parent.modelData[0] }
                                Text {
                                    text: parent.modelData[1]
                                    color: sheet.tokens.textSecondary
                                    font.family: sheet.tokens.fontFamily
                                    font.pixelSize: sheet.tokens.typeRow
                                }
                            }
                        }
                    }
                    Column {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: sheet.tokens.space2
                        Label { anchors.right: parent.right; text: "Checked just now"; font.pixelSize: sheet.tokens.typeTileTitle }
                        Label { anchors.right: parent.right; text: "Select a tile for details"; font.pixelSize: sheet.tokens.typeTileTitle }
                    }
                }

                // A check-up running: the active check as a 2x2 hero beside the tiles.
                Item {
                    width: parent.width
                    height: 3 * sheet.tileHeight + 2 * sheet.tokens.tileGap
                    Kit.HeroCard {
                        width: 2 * sheet.cell + sheet.tokens.tileGap
                        height: 2 * sheet.tileHeight + sheet.tokens.tileGap
                        tokens: sheet.tokens
                        mode: "connected"
                        chipStatus: "connecting"
                        overline: "Check 2 of 6"
                        headline: "Checking updates…"
                        emblem: sheet.img("updates")
                        emblemSize: 168
                        ItemLine { text: "Software sources" }
                        ItemLine { text: "Waiting updates" }
                    }
                    Tile {
                        x: 2 * (sheet.cell + sheet.tokens.tileGap)
                        title: "Firewall"; emblem: sheet.img("firewall")
                        status: "On · OK"; statusKind: "ok"
                    }
                    Tile {
                        x: 2 * (sheet.cell + sheet.tokens.tileGap); y: sheet.tileHeight + sheet.tokens.tileGap
                        title: "Disk encryption"; emblem: sheet.img("disk-encryption")
                        status: "Not encrypted"; statusKind: "attn"
                    }
                    Tile {
                        y: 2 * (sheet.tileHeight + sheet.tokens.tileGap)
                        title: "USB devices"; emblem: sheet.img("usb")
                        status: "No new devices"; statusKind: "ok"
                    }
                    Tile {
                        x: sheet.cell + sheet.tokens.tileGap; y: 2 * (sheet.tileHeight + sheet.tokens.tileGap)
                        title: "DNS"; emblem: sheet.img("dns")
                        status: "Checking…"; statusKind: "connecting"
                    }
                    Tile {
                        x: 2 * (sheet.cell + sheet.tokens.tileGap); y: 2 * (sheet.tileHeight + sheet.tokens.tileGap)
                        title: "Open ports"; emblem: sheet.img("ports")
                        status: "Waiting"; statusKind: "off"
                        opacity: 0.7
                    }
                }

                // The tiles done: ok, attention, unknown; waiting and checking.
                Grid {
                    columns: 3
                    spacing: sheet.tokens.tileGap
                    Tile { height: 120; title: "Firewall"; emblem: sheet.img("firewall"); value: "On"; status: "OK"; statusKind: "ok" }
                    Tile { height: 120; title: "Updates"; emblem: sheet.img("updates"); value: "5 waiting"; status: "Needs attention ›"; statusKind: "attn" }
                    Tile { height: 120; title: "Secure Boot"; emblem: sheet.img("boot"); value: "No answer"; status: "Couldn’t be checked"; statusKind: "unknown" }
                    Tile { height: 120; title: "Hardening"; emblem: sheet.img("hardening"); status: "Waiting"; statusKind: "waiting" }
                    Tile { height: 120; title: "App confinement"; emblem: sheet.img("confinement"); status: "Checking…"; statusKind: "connecting" }
                    Tile { height: 120; title: "File scan"; emblem: sheet.img("scan"); accent: true; palette: sheet.tokens.paletteSky; value: "No finds"; status: "Last scan today"; statusKind: "ok" }
                }

                // The round action, the score ring, switches, dots.
                Row {
                    spacing: 20
                    Repeater {
                        model: [["idle", "Check", 0], ["connecting", "Stop", 0.4], ["idle", "Check again", 0]]
                        delegate: Column {
                            required property var modelData
                            spacing: 4
                            Kit.RoundAction { tokens: sheet.tokens; mode: parent.modelData[0]; text: parent.modelData[1]; progress: parent.modelData[2] }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "RoundAction " + parent.modelData[1] }
                        }
                    }
                    Kit.ScoreRing { tokens: sheet.tokens; score: 60; grade: "Fair"; gradeBeside: false }
                    Kit.ScoreRing { tokens: sheet.tokens; score: 92; grade: "Good"; gradeBeside: false }
                    Column {
                        spacing: 14
                        anchors.verticalCenter: parent.verticalCenter
                        Kit.ScoreRing { tokens: sheet.tokens; score: -1; diameter: 64 }
                        Row {
                            spacing: 14
                            Kit.NovrinSwitch { tokens: sheet.tokens; checked: false }
                            Kit.NovrinSwitch { tokens: sheet.tokens; checked: true }
                            Repeater {
                                model: ["ok", "attn", "unknown", "waiting", "connecting", "off"]
                                delegate: Kit.StatusDot { required property string modelData; anchors.verticalCenter: parent.verticalCenter; tokens: sheet.tokens; status: modelData }
                            }
                        }
                    }
                }

                // The emblems.
                Row {
                    spacing: 10
                    Repeater {
                        model: ["firewall", "updates", "disk-encryption", "usb", "dns", "ports", "hardening", "confinement", "boot", "scan", "shield"]
                        delegate: Column {
                            required property string modelData
                            spacing: 2
                            Image { anchors.horizontalCenter: parent.horizontalCenter; width: 56; height: 56; sourceSize: Qt.size(112, 112); source: sheet.img(parent.modelData) }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData; font.pixelSize: 10 }
                        }
                    }
                }

                // The idle hero: never checked.
                Kit.HeroCard {
                    width: parent.width
                    height: 236
                    tokens: sheet.tokens
                    mode: "off"
                    overline: "Not checked yet"
                    headline: "Check this computer"
                    subline: "Six checks, about a minute"
                    emblemSize: 180
                }
            }
        }
    }
}
