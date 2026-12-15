// Novrin app kit: the design tokens of the approved Novrin look (design-tokens.md, 2026-12-14):
// colours, radii, spacing, type sizes and motion. The one file of the kit that holds colour
// literals; every other kit file reads them from here. One instance per view is enough: the kit's
// components make their own when none is passed in. Original Novrin work.
import QtQuick
import org.kde.kirigami as Kirigami

QtObject {
    id: tokens

    function rgba(r, g, b, a) { return Qt.rgba(r / 255, g / 255, b / 255, a); }

    // --- Colour: backdrop (window) -----------------------------------------------------------
    readonly property color backdropTop: "#131b4a"
    readonly property color backdropMid: "#0e1330"
    readonly property color backdropBottom: "#0a0e25"
    readonly property color backdropBlue: rgba(53, 84, 209, 0.50)
    readonly property color backdropTeal: rgba(20, 184, 166, 0.24)
    readonly property color backdropViolet: rgba(109, 91, 214, 0.20)
    readonly property color blobBlue: "#2741b8"
    readonly property color blobTeal: "#0f8f88"

    // --- Colour: glass -----------------------------------------------------------------------
    readonly property color glassTop: rgba(255, 255, 255, 0.085)
    readonly property color glassBottom: rgba(255, 255, 255, 0.035)
    readonly property color glassBorder: rgba(255, 255, 255, 0.10)
    readonly property color glassBorderHover: rgba(255, 255, 255, 0.18)
    readonly property color chipFill: rgba(255, 255, 255, 0.10)
    readonly property color chipBorder: rgba(255, 255, 255, 0.16)

    // --- Colour: text ------------------------------------------------------------------------
    readonly property color textPrimary: "#eef2ff"
    readonly property color textSecondary: rgba(226, 232, 255, 0.76)
    readonly property color textTertiary: rgba(226, 232, 255, 0.60)
    readonly property color hairline: rgba(255, 255, 255, 0.10)
    readonly property color overline: "#93b4ff"
    readonly property color focusRing: "#7dd3fc"
    readonly property color white: "#ffffff"
    readonly property color textShadow: rgba(0, 0, 0, 0.30)

    // --- Colour: accent ----------------------------------------------------------------------
    readonly property color brandBlue: "#3554d1"
    readonly property color brandTeal: "#2dd4bf"
    readonly property var accentGradient: ["#4a6cf0", "#3554d1", "#14a89a"]       // 135deg, mid .5
    readonly property var switchOnGradient: ["#3554d1", "#3554d1", "#14b8a6"]     // 135deg
    readonly property color switchOffTrack: rgba(255, 255, 255, 0.16)
    readonly property color switchKnob: "#ffffff"
    readonly property color switchKnobShadow: rgba(0, 0, 0, 0.30)
    readonly property color ringStart: "#7aa2ff"
    readonly property color ringEnd: "#2dd4bf"
    readonly property color ringTrack: rgba(255, 255, 255, 0.14)
    readonly property color ringGlow: rgba(45, 212, 191, 0.80)

    // --- Colour: category palettes [c1 highlight, c2 body, c3 shadow] ------------------------
    readonly property var paletteBrand: ["#a8dcff", "#3554d1", "#0f8a86"]
    readonly property var paletteTeal: ["#99f6e4", "#14b8a6", "#0b4f57"]
    readonly property var paletteBlue: ["#a5bdff", "#3554d1", "#16206b"]
    readonly property var paletteViolet: ["#c4b5fd", "#6d5bd6", "#271d6e"]
    readonly property var paletteSky: ["#a5e4ff", "#0ea5e9", "#0a3d6b"]
    readonly property var paletteAqua: ["#a5f3fc", "#0891b2", "#0b3a52"]
    readonly property var paletteIndigo: ["#b8c4ff", "#4f5fe0", "#1c1f6b"]

    // --- Colour: hero, per state: radial glow, then the linear 150deg stops ------------------
    readonly property color heroOffGlow: rgba(53, 84, 209, 0.30)
    readonly property var heroOff: ["#1b2358", "#161d49", "#10163a"]
    readonly property color heroConnectingGlow: rgba(125, 211, 252, 0.42)
    readonly property var heroConnecting: ["#3554d1", "#1b2a7a", "#141c55"]          // mid .7
    readonly property color heroConnectedGlow: rgba(94, 234, 212, 0.48)
    readonly property var heroConnected: ["#0f9488", "#0b5563", "#0b3045"]           // mid .55
    readonly property color heroShadow: rgba(0, 0, 0, 0.60)
    readonly property color heroConnectingShadow: rgba(53, 84, 209, 0.60)
    readonly property color heroConnectedShadow: rgba(20, 184, 166, 0.55)
    readonly property color heroRing: rgba(255, 255, 255, 0.07)
    readonly property color heroStepFill: rgba(255, 255, 255, 0.12)
    readonly property color scrim: rgba(4, 7, 22, 0.62)                            // under a sheet

    // --- Colour: status ----------------------------------------------------------------------
    readonly property color statusOk: "#2dd4bf"
    readonly property color statusOkGlow: rgba(45, 212, 191, 0.70)
    readonly property color statusAttention: "#fbbf24"
    readonly property color statusAttentionGlow: rgba(251, 191, 36, 0.60)
    readonly property color statusAttentionBorder: rgba(251, 191, 36, 0.38)
    readonly property color statusAttentionTint: rgba(245, 158, 11, 0.30)
    readonly property color statusUnknown: "#94a3b8"
    readonly property color statusUnknownTint: rgba(148, 163, 184, 0.18)
    readonly property color statusConnecting: "#7dd3fc"
    readonly property color statusConnectingGlow: rgba(125, 211, 252, 0.60)
    readonly property real waitingOpacity: 0.55

    // --- Colour: round action button ---------------------------------------------------------
    readonly property var faceIdle: ["#5a7cff", "#3554d1", "#11a394"]               // mid .45
    readonly property var faceRunning: ["#26306a", "#1e2658", "#151b45"]
    readonly property var faceConnected: ["#4fe3cf", "#14b8a6", "#0b6f78"]          // mid .45
    readonly property color faceIdleGlow: rgba(53, 84, 209, 0.55)
    readonly property color faceRunningGlow: rgba(0, 0, 0, 0.35)
    readonly property color faceConnectedGlow: rgba(20, 184, 166, 0.50)
    readonly property color haloInner: rgba(53, 84, 209, 0.75)
    readonly property color haloOuter: rgba(20, 184, 166, 0.25)
    readonly property color haloConnected: rgba(45, 212, 191, 0.70)
    readonly property color highlight: rgba(255, 255, 255, 0.50)
    readonly property color highlightRunning: rgba(255, 255, 255, 0.20)
    readonly property color insetTop: rgba(255, 255, 255, 0.40)
    readonly property color insetTopRunning: rgba(255, 255, 255, 0.20)
    readonly property color transparent: "transparent"

    // --- Radii -------------------------------------------------------------------------------
    readonly property int radiusWindow: 14
    readonly property int radiusSheet: 24
    readonly property int radiusCard: 24
    readonly property int radiusTile: 20
    readonly property int radiusHero: 28
    readonly property int radiusList: 16
    readonly property int radiusButton: 12
    readonly property int radiusRow: 10
    readonly property int radiusSwitch: 14

    // --- Spacing -----------------------------------------------------------------------------
    readonly property int space1: 4
    readonly property int space2: 8
    readonly property int space3: 12
    readonly property int space4: 16
    readonly property int space5: 24
    readonly property int space6: 32
    readonly property int space7: 48
    readonly property int space8: 56
    readonly property int tileGap: 16
    readonly property int gutter: 24
    readonly property int tilePadding: 16
    readonly property int tapTarget: 40

    // --- Type (px) ---------------------------------------------------------------------------
    readonly property string fontFamily: Kirigami.Theme.defaultFont.family
    readonly property int typeHero: 48
    readonly property int typeHeroTitle: 34
    readonly property int typeHeadline: 22
    readonly property int typeTileTitle: 13
    readonly property int typeTileValue: 20
    readonly property int typeBody: 16
    readonly property int typeBodySmall: 15
    readonly property int typeRow: 14
    readonly property int typeCaption: 12
    readonly property int typeOverline: 12
    readonly property real overlineSpacing: 0.08 * typeOverline
    readonly property int typeButton: 14
    readonly property int typeRoundLabel: 15
    readonly property real typeRoundLabelLong: 12.5
    readonly property int roundLabelWidth: 72
    readonly property int weightBold: 700
    readonly property int weightHeavy: 750
    readonly property int weightSemi: 600

    // --- Sizes -------------------------------------------------------------------------------
    readonly property int roundDiameter: 104
    readonly property int roundFaceInset: 8
    readonly property real ringStroke: 3.5
    readonly property int switchWidth: 48
    readonly property int switchHeight: 28
    readonly property int switchKnobSize: 22
    readonly property int statusDot: 8
    readonly property int emblemMini: 40
    readonly property int emblemTile: 44
    readonly property int emblemHero: 200
    readonly property int scoreRingSize: 100
    readonly property real scoreRingStroke: 6
    readonly property int typeScore: 30
    readonly property int heroHeight: 268

    // --- Motion (ms) -------------------------------------------------------------------------
    // Reduced motion (Plasma's animation speed at instant): every duration is 1 ms, nothing loops.
    readonly property bool reducedMotion: Kirigami.Units.longDuration === 0
    function ms(duration) { return reducedMotion ? 1 : duration; }
    readonly property int durationHover: ms(200)
    readonly property int durationPress: ms(250)
    readonly property int durationFade: ms(300)
    readonly property int durationRingStep: ms(450)
    readonly property int durationLabelPop: ms(450)
    readonly property int durationFace: ms(500)
    readonly property int durationSheet: ms(500)
    readonly property int durationLayout: ms(750)
    readonly property int durationHero: ms(900)
    readonly property int durationRingFirst: ms(1300)
    readonly property int durationRingSecond: ms(1200)
    readonly property int durationRipple: 2100
    readonly property int rippleStagger: 700
    readonly property int durationBreathe: 3600
    readonly property int durationFloat: 6000
    readonly property int durationDrift: 24000
    readonly property real springOvershoot: 1.2
    readonly property int easeDecelerate: Easing.OutCubic   // ease = cubic-bezier(.2,.8,.2,1)
    readonly property int easeSpring: Easing.OutBack        // spring = cubic-bezier(.32,1.22,.48,1)
}
