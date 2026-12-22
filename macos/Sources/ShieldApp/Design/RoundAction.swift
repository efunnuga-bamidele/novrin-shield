import NovrinUI
import SwiftUI
import ShieldCore

/// The round button: Stop while checking, with a ring that fills as the check-up goes on, and Check again after.
struct RoundAction: View {
    let phase: Phase
    let act: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.isSeen) private var isSeen
    @State private var isOver = false

    private var isDone: Bool { phase == .done }
    private var words: String { isDone ? "Check again" : "Stop" }

    var body: some View {
        Button(action: act) {
            ZStack {
                face([Color(hex: 0x26306A), Color(hex: 0x1E2658), Color(hex: 0x151B45)], !isDone)
                face([Color(hex: 0x4FE3CF), Color(hex: 0x14B8A6), Color(hex: 0x0B6F78)], isDone)
                PoppingLabel(text: words).id(words)
            }
            .frame(width: 104, height: 104)
        }
        .buttonStyle(Press(scale: 0.95))
        .scaleEffect(isOver ? 1.04 : 1).animation(calm ? nil : Motion.press, value: isOver)
        .overlay {
            Circle().stroke(.white.opacity(0.14), lineWidth: 4).padding(-9).allowsHitTesting(false)
            Circle().trim(from: 0, to: phase.progress).stroke(LinearGradient(colors: [palette.bright, .ok], startPoint: .topLeading, endPoint: .bottomTrailing), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(-9).shadow(color: isDone ? .ok : palette.bright.opacity(0.6), radius: isDone ? 7 : 3)
                .animation(calm ? nil : Motion.ring, value: phase.progress).allowsHitTesting(false)
        }
        .background { halo }
        .onHover { isOver = $0 }
        .frame(width: 132, height: 132)
        .animation(calm ? nil : Motion.face, value: isDone)
    }

    private func face(_ colors: [Color], _ isOn: Bool) -> some View {
        Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .clear], startPoint: .top, endPoint: .center))).opacity(isOn ? 1 : 0)
    }
    private var halo: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: isDone || calm || !isSeen)) { frame in
            let breath = !isDone && !calm ? Motion.swing(frame.date.timeIntervalSinceReferenceDate, seconds: 3.6) : 0
            Circle().fill(RadialGradient(colors: [(isDone ? Color.ok : palette.bright).opacity(0.5), .clear], center: .center, startRadius: 20, endRadius: 92))
                .frame(width: 184, height: 184).scaleEffect(1 + 0.06 * breath).opacity(0.85 + 0.15 * breath)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Springs in when the words change.
private struct PoppingLabel: View {
    let text: String
    @State private var isIn = false
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        Text(text).font(.system(size: text.count > 10 ? 13 : 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1).shadow(color: .black.opacity(0.35), radius: 1, y: 1)
            .scaleEffect(isIn || calm ? 1 : 0.7).opacity(isIn || calm ? 1 : 0)
            .onAppear { withAnimation(Motion.label) { isIn = true } }
    }
}
