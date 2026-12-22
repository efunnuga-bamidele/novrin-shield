import NovrinUI
import ShieldCore
import SwiftUI

/// The check-up: six tiles, of which the active one grows and moves on; then the score, and the tiles in two rows.
struct HomePage: View {
    @Environment(ShieldModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let phase = model.phase
        GeometryReader { space in
            ZStack(alignment: .topLeading) {
                if phase == .done {
                    Summary().frame(width: max(0, space.size.width - 2 * TileLayout.gutter), height: TileLayout.summary).offset(x: TileLayout.gutter, y: TileLayout.gutter)
                        .transition(calm ? .opacity : .opacity.combined(with: .offset(y: -18)))
                }
                ForEach(Array(Area.all.enumerated()), id: \.element.id) { n, area in
                    let place = TileLayout.tile(n, phase, in: space.size)
                    AreaTile(n: n, area: area).frame(width: max(0, place.width), height: max(0, place.height)).offset(x: place.minX, y: place.minY).zIndex(phase.active == n ? 1 : 0)
                }
                RoundAction(phase: phase) { if model.isChecking { model.skip() } else { Task { await model.check() } } }
                    .frame(width: space.size.width, height: TileLayout.bar).offset(y: space.size.height - TileLayout.bar)
            }
            .animation(calm ? nil : Motion.tiles, value: phase)
        }
    }
}

private struct Summary: View {
    @Environment(ShieldModel.self) private var model
    var body: some View {
        let score = model.score
        HStack(spacing: 22) {
            ScoreRing(score: score, isShown: true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Check-up done").font(.system(size: 12)).foregroundStyle(Tone.secondary)
                Text(score.grade).font(.system(size: 34, weight: .bold)).foregroundStyle(score.band.color).accessibilityAddTraits(.isHeader)
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) { DotView(status: score.attention > 0 ? .attention : .ok); Text(score.attentionLine).font(.system(size: 14, weight: .semibold)) }
                if score.unknown > 0 { HStack(spacing: 8) { DotView(status: .unknown); Text("\(score.unknown) couldn't be checked").font(.system(size: 14, weight: .semibold)) } }
                Text("Click a tile for the details.").font(.system(size: 12)).foregroundStyle(Tone.secondary)
            }
            .padding(.leading, 18)
            Spacer(minLength: 0)
            Halo(isWorking: false, color: score.band.color) { EmblemView(.shield).frame(width: 96) }.padding(.trailing, 24)
        }
        .padding(.horizontal, 22).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: score.band == .good ? [Color(hex: 0x0F9488, opacity: 0.75), Color(hex: 0x0B3045, opacity: 0.7)] : [Color(hex: 0x3554D1, opacity: 0.45), Color(hex: 0x10163A, opacity: 0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(.rect(cornerRadius: 24, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Tone.edge))
    }
}

private struct AreaTile: View {
    let n: Int, area: Area
    @Environment(ShieldModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var isOver = false

    var body: some View {
        let phase = model.phase, isActive = phase.active == n, isWaiting = phase.active.map { n > $0 } ?? false
        let result = area.result(model.findings), line = isActive ? "Checking" : isWaiting ? "Waiting" : result.line
        Button { model.detail = area } label: {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(hex: 0x3554D1), Color(hex: 0x226FAC), Color(hex: 0x0F8A86)], startPoint: .topLeading, endPoint: .bottomTrailing).opacity(isActive ? 1 : 0)
                if isActive { active(phase).transition(.opacity) } else { small(line, isWaiting ? nil : result.status).transition(.opacity) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(Glass(isOver: isOver && phase == .done))
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .overlay { if !isActive, !isWaiting, result.status == .attention { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tone.warning.opacity(0.45)) } }
            .shadow(color: Tone.warning.opacity(!isActive && !isWaiting && result.status == .attention ? 0.22 : 0), radius: 10)
            .opacity(isWaiting ? 0.55 : 1)
            .animation(calm ? nil : Motion.accent, value: isActive)
        }
        .buttonStyle(Press(scale: 0.98)).allowsHitTesting(phase == .done)
        .onHover { isOver = $0 }.animation(Motion.hover, value: isOver)
        .accessibilityLabel(area.name).accessibilityValue(line)
    }

    private func small(_ line: String, _ status: Status?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(area.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                Spacer(minLength: 4)
                EmblemView(area.emblem).frame(width: 46)
            }
            Spacer(minLength: 0)
            Text(line).font(.system(size: status == .ok || status == .attention ? 19 : 14, weight: .bold)).foregroundStyle(status == .ok || status == .attention ? status!.color : .white.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(16)
    }
    private func active(_ phase: Phase) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("CHECK \(n + 1) OF \(Area.all.count)").font(.system(size: 11, weight: .bold)).kerning(1).foregroundStyle(.white.opacity(0.85))
                Text("Checking \(area.name)…").font(.system(size: 28, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7).padding(.bottom, 8)
                ForEach(area.checks, id: \.self) { id in
                    HStack(spacing: 10) {
                        DotView(status: phase == .checking ? nil : model.status(id))
                        Text(Check.named(id).title).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 12).frame(maxWidth: 270, minHeight: 32, alignment: .leading)
                    .background(.white.opacity(0.12), in: .rect(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.18)))
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            Halo(isWorking: true, color: .ok, rings: 3) { EmblemView(area.emblem).frame(minWidth: 70, maxWidth: 150) }.padding(.trailing, 14)
        }
        .padding(22)
    }
}

/// Over the whole window, so what is behind it rests.
struct DetailSheet: View {
    let area: Area
    @Environment(ShieldModel.self) private var model
    var body: some View {
        let result = area.result(model.findings)
        ZStack {
            Color(hex: 0x040716, opacity: 0.62).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { model.detail = nil }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    EmblemView(area.emblem).frame(width: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(area.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Tone.secondary)
                        Text(result.line).font(.system(size: 24, weight: .bold)).foregroundStyle(result.status == .unknown ? .white.opacity(0.7) : result.status.color)
                    }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                }
                VStack(spacing: 0) {
                    ForEach(area.checks, id: \.self) { id in
                        let check = Check.named(id), status = model.status(id)
                        if id != area.checks.first { Divider().overlay(Tone.edge) }
                        HStack(spacing: 14) {
                            DotView(status: status)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(check.title).font(.system(size: 14, weight: .semibold))
                                Text((status == .unknown ? "Couldn't be checked. " : "") + check.why).font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine).accessibilityValue(status == .ok ? "Good" : status == .attention ? "Needs attention" : "")
                            Spacer(minLength: 8)
                            Button("Open Settings") { model.openSettings(id) }.buttonStyle(Pill()).accessibilityLabel("Open Settings for \(check.title)")
                        }
                        .padding(.vertical, 12)
                    }
                }
                .padding(.horizontal, 16).modifier(Glass())
                HStack { Spacer(); Button("Close") { model.detail = nil }.buttonStyle(Pill(isMain: true)).keyboardShortcut(.cancelAction) }
            }
            .padding(24).frame(maxWidth: 600)
            .background(LinearGradient(colors: [Color(hex: 0x202960), Color(hex: 0x0E1330)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Tone.edge)).shadow(color: .black.opacity(0.5), radius: 30, y: 12).padding(24)
            .accessibilityAddTraits(.isModal)
        }
    }
}
