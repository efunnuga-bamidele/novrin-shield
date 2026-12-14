// Novrin app kit: a tile of the Novrin look. Glass fill (or, with accent, the palette's gradient),
// a 1px border, a title at the top left, an optional mini emblem at the top right, an optional
// value (20/700) and an optional status line (a StatusDot and text) at the bottom. A tile whose
// status needs attention gets an amber border and a warm glow at its top right. Anything declared inside it goes into its
// padded area, to anchor where it is needed. An interactive tile is a button: Tab reaches it, Enter
// or Space presses it and the focus ring shows while it has the keyboard focus. Original Novrin work.
import QtQuick

Item {
    id: tile

    property Tokens tokens: Tokens {}
    property string title
    property url emblem
    property string value
    property string status
    property string statusKind      // ok, attn, unknown, waiting, connecting, off; empty: no dot
    property bool statusLarge: false  // the status as the tile's value (20/700) instead of a caption
    property bool accent: false
    property var palette: tokens.paletteTeal
    property real radius: tokens.radiusTile
    property real padding: tokens.tilePadding
    property bool interactive: false
    property real statusRightMargin: 0  // room kept at the status line's right (a switch there)
    readonly property bool hovered: mouse.containsMouse
    default property alias content: inner.data
    signal clicked()

    implicitWidth: 320
    implicitHeight: 110
    activeFocusOnTab: tile.interactive
    Accessible.role: tile.interactive ? Accessible.Button : Accessible.Grouping
    Accessible.name: tile.title
    Accessible.description: tile.status
    Accessible.onPressAction: if (tile.interactive) tile.clicked()
    Keys.onPressed: event => {
        if (tile.interactive && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            event.accepted = true;
            tile.clicked();
        }
    }

    Fill {  // glass, 160deg
        anchors.fill: parent
        radius: tile.radius
        angle: 160
        colors: [tile.tokens.glassTop, Qt.tint(tile.tokens.glassTop, tile.tokens.glassBottom), tile.tokens.glassBottom]
        opacity: tile.accent ? 0 : 1
    }
    Fill {  // the accent state: 150deg c2 > c2/c3 > c3, with a c1 glow at 78% 58%
        anchors.fill: parent
        radius: tile.radius
        angle: 150
        mid: 0.55
        colors: [tile.palette[1], Qt.tint(tile.palette[1], Qt.alpha(tile.palette[2], 0.45)), tile.palette[2]]
        glow: Qt.alpha(tile.palette[0], 0.7)
        glowX: 0.78; glowY: 0.58; glowRadius: 0.5; glowFade: 0.62
        opacity: tile.accent ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: tile.tokens.durationFade } }
    }
    Fill {  // needs attention: a warm glow at the top right
        anchors.fill: parent
        radius: tile.radius
        glow: tile.tokens.statusAttentionTint
        glowX: 0.86; glowY: 0.12; glowRadius: 0.42; glowFade: 1
        opacity: tile.statusKind === "attn" && !tile.accent ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: tile.tokens.durationFade } }
    }
    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        color: tile.tokens.transparent
        border.width: 1
        border.color: tile.accent ? Qt.alpha(tile.palette[0], 0.55)
            : tile.statusKind === "attn" ? tile.tokens.statusAttentionBorder
            : tile.hovered ? tile.tokens.glassBorderHover : tile.tokens.glassBorder
    }
    Rectangle {  // the focus ring, 2px just outside the tile
        anchors.fill: parent
        anchors.margins: -3
        radius: tile.radius + 3
        color: tile.tokens.transparent
        border.width: 2
        border.color: tile.tokens.focusRing
        visible: tile.interactive && tile.activeFocus
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: tile.interactive
        hoverEnabled: tile.interactive
        cursorShape: tile.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: tile.clicked()
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: tile.padding

        Text {
            id: titleText
            anchors.left: parent.left
            anchors.right: emblemImage.visible ? emblemImage.left : parent.right
            anchors.rightMargin: emblemImage.visible ? tile.tokens.space2 : 0
            anchors.top: parent.top
            text: tile.title
            visible: text.length > 0
            elide: Text.ElideRight
            color: tile.accent ? tile.tokens.white : tile.tokens.textSecondary
            font.family: tile.tokens.fontFamily
            font.pixelSize: tile.tokens.typeTileTitle
            font.weight: tile.tokens.weightSemi
        }
        Image {
            id: emblemImage
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: -tile.tokens.space1
            width: tile.tokens.emblemMini
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: tile.emblem
            visible: tile.emblem.toString().length > 0
            smooth: true
        }
        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: statusRow.visible ? statusRow.top : parent.bottom
            anchors.bottomMargin: statusRow.visible ? tile.tokens.space1 : 0
            text: tile.value
            visible: text.length > 0
            elide: Text.ElideRight
            color: tile.tokens.textPrimary
            font.family: tile.tokens.fontFamily
            font.pixelSize: tile.tokens.typeTileValue
            font.weight: tile.tokens.weightBold
        }
        Row {
            id: statusRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: tile.statusRightMargin
            anchors.bottom: parent.bottom
            spacing: tile.statusLarge ? tile.tokens.space2 : 6
            visible: tile.status.length > 0
            StatusDot {
                id: statusDot
                anchors.verticalCenter: parent.verticalCenter
                tokens: tile.tokens
                status: tile.statusKind
                size: tile.statusLarge ? 12 : tile.tokens.statusDot
                pulse: tile.statusKind === "connecting"
                visible: tile.statusKind.length > 0
            }
            Text {  // up to two lines, then elided
                width: statusRow.width - (statusDot.visible ? statusDot.width + statusRow.spacing : 0)
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: tile.status
                color: tile.statusLarge ? tile.tokens.textPrimary : tile.tokens.textTertiary
                font.family: tile.tokens.fontFamily
                font.pixelSize: tile.statusLarge ? tile.tokens.typeTileValue : tile.tokens.typeCaption
                font.weight: tile.statusLarge ? tile.tokens.weightBold : Font.Medium
            }
        }
    }
}
