import NovrinUI
import ShieldCore
import SwiftUI

extension ShieldModel.Page {
    var title: String { switch self { case .home: "Home"; case .scans: "File scans"; case .quarantine: "Quarantine"; case .settings: "Settings" } }
    var emblem: Emblem { switch self { case .home: .shield; case .scans: .scan; case .quarantine: .box; case .settings: .settings } }
}
extension Area {
    var emblem: Emblem {
        switch id { case "firewall": .firewall; case "disk": .disk; case "dns": .dns; case "updates": .updates; case "hardening": .hardening; default: .ports }
    }
}

/// The emblems of Novrin Shield on Linux, in this window's glass.
extension Emblem {
    static let shieldBody = "M120 26C148 42 176 48 202 48V110C202 164 168 196 120 216C72 196 38 164 38 110V48C64 48 92 42 120 26Z"
    static let shield = Emblem(light: 0xA8DCFF, middle: 0x3554D1, dark: 0x0F6A78, body: shieldBody, marks: [Mark("M92 120L112 140L150 100", stroke: 16)])
    static let scan = Emblem(light: 0xA5E4FF, middle: 0x0EA5E9, dark: 0x0A3D6B, body: square, marks: [
        Mark("M130 130L154 154", stroke: 14), Mark("M88 112a24 24 0 1 0 48 0a24 24 0 1 0 -48 0", stroke: 12),
    ])
    static let box = Emblem(light: 0xC4B5FD, middle: 0x6D5BD6, dark: 0x271D6E, body: circle, marks: [Mark("M120 80L156 100V140L120 160L84 140V100Z M84 100L120 120L156 100 M120 120V160", stroke: 9)])
    static let firewall = Emblem(light: 0xA5BDFF, middle: 0x3554D1, dark: 0x16206B, body: square, marks: [
        Mark("M82 92H158V148H82Z M82 110.6H158 M82 129.4H158 M108 92V110.6 M134 92V110.6 M121 110.6V129.4 M96 129.4V148 M144 129.4V148", stroke: 8.4),
    ])
    static let disk = Emblem(light: 0xC4B5FD, middle: 0x6D5BD6, dark: 0x271D6E, body: circle, marks: [
        Mark("M88 96A32 12 0 0 1 152 96V146A32 12 0 0 1 88 146Z M120 120A9 9 0 0 1 124.4 136.8V146H115.6V136.8A9 9 0 0 1 120 120Z"),
    ])
    static let dns = Emblem(light: 0xA5F3FC, middle: 0x0891B2, dark: 0x0B3A52, body: square, marks: [
        Mark("M120 94L92 142H148Z", stroke: 10), Mark("M106 94a14 14 0 1 0 28 0a14 14 0 1 0 -28 0Z"), Mark("M78 142a14 14 0 1 0 28 0a14 14 0 1 0 -28 0Z"), Mark("M134 142a14 14 0 1 0 28 0a14 14 0 1 0 -28 0Z"),
    ])
    static let updates = Emblem(light: 0x99F6E4, middle: 0x14B8A6, dark: 0x0B4F57, body: circle, marks: [
        Mark("M154 112A34 34 0 1 0 144 144", stroke: 12), Mark("M138 86L168 98L146 122Z"), Mark("M120 106V130 M110 120L120 130L130 120", stroke: 9),
    ])
    static let hardening = Emblem(light: 0xA8DCFF, middle: 0x3554D1, dark: 0x0F6A78, body: square, marks: [
        Mark("M120 82L160 102L120 122L80 102Z"), Mark("M80 122L120 142L160 122 M80 140L120 160L160 140", stroke: 9),
    ])
    static let ports = Emblem(light: 0xB8C4FF, middle: 0x4F5FE0, dark: 0x1C1F6B, body: circle, marks: [
        Mark("M92 100H148A16 16 0 0 1 164 116V124A16 16 0 0 1 148 140H92A16 16 0 0 1 76 124V116A16 16 0 0 1 92 100Z", stroke: 10),
        Mark("M98 120a6 6 0 1 0 12 0a6 6 0 1 0 -12 0Z"), Mark("M114 120a6 6 0 1 0 12 0a6 6 0 1 0 -12 0Z"), Mark("M130 120a6 6 0 1 0 12 0a6 6 0 1 0 -12 0Z"),
    ])
}

/// The motion of Novrin Shield on every system: the same durations and curves as the Linux app's kit.
enum Motion {
    /// Qt's OutBack; 1.7 is its usual overshoot.
    struct OutBack: CustomAnimation {
        let seconds: Double, overshoot: Double
        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            guard time < seconds else { return nil }
            let u = time / seconds - 1
            return value.scaled(by: u * u * ((overshoot + 1) * u + overshoot) + 1)
        }
    }
    static let press = Animation(OutBack(seconds: 0.25, overshoot: 1.70158))
    static let tiles = Animation(OutBack(seconds: 0.75, overshoot: 1.70158))
    static let label = Animation(OutBack(seconds: 0.45, overshoot: 1.2))
    static let ring = Animation.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.45), score = Animation.timingCurve(0.215, 0.61, 0.355, 1, duration: 1.3), sheet = Animation.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.3)
    static let face = Animation.linear(duration: 0.5), hero = Animation.linear(duration: 0.9), accent = Animation.linear(duration: 0.3), hover = Animation.linear(duration: 0.2)

    /// Back and forth between 0 and 1, resting at both ends
    static func swing(_ time: Double, seconds: Double) -> Double { 0.5 - 0.5 * cos(time * 2 * .pi / seconds) }
    /// A ripple: 2.1 s growing and fading, then a pause; three of them 0.7 s apart. Nil while it waits.
    static func ripple(_ time: Double, _ n: Int) -> (scale: Double, opacity: Double)? {
        let t = (time - Double(n) * 0.7).truncatingRemainder(dividingBy: 3.5) / 2.1
        guard t >= 0, t < 1 else { return nil }
        let u = t - 1
        return (0.95 + 0.95 * (u * u * u + 1), 0.9 * (1 - t))
    }
}

private struct SeenKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// False while nobody can see the window; everything that moves by itself then stops.
    var isSeen: Bool { get { self[SeenKey.self] } set { self[SeenKey.self] = newValue } }
}

extension Color {
    static let ok = Color(hex: 0x2DD4BF), onTheWay = Color(hex: 0x7DD3FC), unknown = Color(hex: 0x94A3B8)
}
extension Status { var color: Color { switch self { case .ok: .ok; case .attention: Tone.warning; case .unknown: .unknown } } }
extension Score.Band? { var color: Color { switch self { case nil: .white; case .good: .ok; default: Tone.warning } } }

/// A small light: steady, or blinking (nil) while the answer is on its way.
struct DotView: View {
    let status: Status?
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.isSeen) private var isSeen
    var body: some View {
        let color = status?.color ?? .onTheWay
        TimelineView(.animation(minimumInterval: 1 / 20, paused: status != nil || calm || !isSeen)) { frame in
            Circle().fill(color).shadow(color: color.opacity(status == .unknown ? 0 : 0.8), radius: 4)
                .opacity(status == nil && !calm ? 1 - 0.65 * Motion.swing(frame.date.timeIntervalSinceReferenceDate, seconds: 1) : 1)
        }
        .frame(width: 8, height: 8).accessibilityHidden(true)
    }
}

/// Something with light around it: a glow that breathes, still rings, and ripples running out while something is going on.
struct Halo<Content: View>: View {
    let isWorking: Bool, color: Color
    var rings = 5
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.isSeen) private var isSeen
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calm || !isSeen)) { frame in
            let t = calm ? 0 : frame.date.timeIntervalSinceReferenceDate, breath = Motion.swing(t, seconds: 3.6)
            content.offset(y: calm ? 0 : -4 + 8 * Motion.swing(t, seconds: 6))
                .background {
                    Circle().fill(EllipticalGradient(colors: [color.opacity(0.42), color.opacity(0)])).padding(-26).scaleEffect(1 + 0.06 * breath).opacity(0.85 + 0.15 * breath)
                    Canvas { context, size in
                        func ring(_ scale: Double, _ opacity: Double, _ width: Double) {
                            let side = size.width / 3 * scale
                            context.stroke(Path(ellipseIn: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)), with: .color(.white.opacity(opacity)), lineWidth: width)
                        }
                        for k in 0..<rings { ring(1 + 0.28 * Double(k), 0.09 - 0.014 * Double(k), 1) }
                        if isWorking, !calm { for n in 0..<3 { if let r = Motion.ripple(t, n) { ring(r.scale, 0.5 * r.opacity, 1.5) } } }
                    }
                    .scaleEffect(3)
                }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The score, counting up as the ring closes. Teal from 80 and amber below, never red.
struct ScoreRing: View {
    let score: Score, isShown: Bool
    @State private var shown = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm
    private var target: Double { isShown ? Double(score.value ?? 0) : 0 }
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: 6)
            Circle().trim(from: 0, to: shown / 100).stroke(score.band == .good ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x7AA2FF), .ok], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Tone.warning), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90)).opacity(shown > 0 ? 1 : 0)
            VStack(spacing: -2) {
                if score.value == nil || !isShown { Text("–").font(.system(size: 30, weight: .bold)) } else { Counting(value: shown).font(.system(size: 30, weight: .bold).monospacedDigit()) }
                Text("of 100").font(.system(size: 12)).foregroundStyle(Tone.tertiary)
            }
        }
        .padding(3).frame(width: 100, height: 100)
        .onAppear { move() }.onChange(of: target) { move() }
        .accessibilityElement(children: .ignore).accessibilityLabel("Security score").accessibilityValue(score.value.map { "\($0) of 100" } ?? "Not known")
    }
    private func move() { withAnimation(calm ? nil : Motion.score) { shown = target } }

    private struct Counting: View, @preconcurrency Animatable {
        var value: Double
        var animatableData: Double { get { value } set { value = newValue } }
        var body: some View { Text(String(Int(value.rounded()))) }
    }
}

struct Glass: ViewModifier {
    var isOver = false, radius = 18.0
    func body(content: Content) -> some View {
        content.background(LinearGradient(colors: [.white.opacity(isOver ? 0.17 : 0.13), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(isOver ? 0.28 : 0.14)))
    }
}

struct Press: ButtonStyle {
    var scale = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).scaleEffect(configuration.isPressed ? scale : 1).animation(Motion.press, value: configuration.isPressed)
    }
}

struct Pill: ButtonStyle {
    var isMain = false, isLarge = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: isLarge ? 15 : 13, weight: .semibold)).lineLimit(1).foregroundStyle(.white)
            .padding(.horizontal, isLarge ? 22 : 15).frame(minHeight: isLarge ? 40 : 30)
            .background { if isMain { Capsule().fill(LinearGradient(colors: [palette.main, palette.main.opacity(0.7)], startPoint: .top, endPoint: .bottom)) } else { Capsule().fill(.white.opacity(isOver && isEnabled ? 0.26 : 0.15)) } }
            .overlay(Capsule().strokeBorder(isMain ? palette.bright.opacity(0.6) : .white.opacity(0.16)))
            .brightness(isMain && isOver && isEnabled ? 0.08 : 0).opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.95 : 1).animation(Motion.press, value: configuration.isPressed).animation(Motion.hover, value: isOver)
            .contentShape(Capsule()).onHover { isOver = $0 }
    }
}
