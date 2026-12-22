import NovrinUI
import ShieldCore
import SwiftUI

extension ShieldModel {
    /// Teal once the score is good.
    var homePalette: Palette { phase == .done && score.band == .good ? .teal : .indigo }
    func palette(_ page: Page) -> Palette { switch page { case .home: homePalette; case .scans: .blue; case .quarantine: .violet; case .settings: .indigo } }
}

struct RootView: View {
    @Bindable var model: ShieldModel
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        Shell(ShieldModel.Page.allCases.map { page in
            AppSection(page.rawValue, page == .quarantine && !model.quarantined.isEmpty ? "Quarantine · \(model.quarantined.count)" : page.title, emblem: page.emblem, palette: model.palette(page), atBottom: page == .settings)
        }, current: Binding { model.page.rawValue } set: { model.page = .init(rawValue: $0) ?? .home }) { id in
            switch ShieldModel.Page(rawValue: id) ?? .home {
            case .home: HomePage()
            case .scans: ScansPage()
            case .quarantine: QuarantinePage()
            case .settings: SettingsPage()
            }
        }
        .animation(calm ? nil : Motion.hero, value: model.homePalette)
        .overlay { if let area = model.detail, model.phase == .done, model.page == .home { DetailSheet(area: area).foregroundStyle(.white).environment(\.palette, model.homePalette).transition(.opacity) } }
        .animation(Motion.sheet, value: model.detail)
        .overlay(alignment: .bottom) { NoteView().padding(.bottom, 20) }
        .environment(model).environment(\.isSeen, model.isSeen)
    }
}

/// What a click on the menu-bar shield shows.
struct PopoverView: View {
    @Bindable var model: ShieldModel
    let open: () -> Void, quit: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let score = model.score, isChecking = model.isChecking
        VStack(spacing: 12) {
            VStack(spacing: 8) {
                Halo(isWorking: isChecking, color: isChecking ? .onTheWay : score.band.color, rings: 4) { ScoreRing(score: score, isShown: !isChecking) }.padding(18)
                Text(isChecking ? "Checking your security…" : "Check-up done").font(.system(size: 12)).foregroundStyle(Tone.secondary)
                Text(isChecking ? "One moment" : score.grade).font(.system(size: 28, weight: .bold)).foregroundStyle(isChecking ? .white : score.band.color)
                if !isChecking { Text(score.attentionLine + (score.unknown > 0 ? " · \(score.unknown) couldn't be checked" : "")).font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center) }
                HStack(spacing: 8) {
                    Button(isChecking ? "Checking…" : "Check") { Task { await model.check() } }.buttonStyle(Pill()).disabled(isChecking)
                    Button("Open Novrin Shield", action: open).buttonStyle(Pill(isMain: true))
                }
                .padding(.top, 4)
            }
            .padding(14).frame(maxWidth: .infinity).background { Color.white.opacity(0.06) }.clipShape(.rect(cornerRadius: 22, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Tone.edge))
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    EmblemView(.scan).frame(width: 34)
                    Text(model.hasScanner ? "Scan files" : "The file scanner is not installed.").font(.system(size: 14, weight: .semibold))
                    Spacer(minLength: 0)
                    if model.scanning != nil { Button("Stop") { model.stopScan() }.buttonStyle(Pill()) }
                    else if model.hasScanner { Button("Quick scan") { Task { await model.scan(.quick) } }.buttonStyle(Pill()) }
                    else { Button("Set up") { model.page = .scans; open() }.buttonStyle(Pill()) }
                }
                if model.hasScanner { ScanLine().font(.system(size: 12)).foregroundStyle(Tone.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).modifier(Glass())
            NoteView()
            HStack {
                Button(model.quarantined.isEmpty ? "Nothing in quarantine" : "Quarantine · \(model.quarantined.count)") { model.page = .quarantine; open() }.buttonStyle(.plain)
                Spacer()
                Button("Quit", action: quit).buttonStyle(.plain)
            }
            .font(.system(size: 13)).foregroundStyle(Tone.secondary)
        }
        .padding(16).frame(width: 350)
        .background { Backdrop(model.homePalette).padding(-20) }
        .foregroundStyle(.white).environment(\.palette, model.homePalette).environment(\.colorScheme, .dark).environment(model).environment(\.isSeen, model.isSeen)
        .animation(calm ? nil : Motion.hero, value: model.homePalette)
    }
}

/// What the last change came to. A problem stays until it is closed.
struct NoteView: View {
    @Environment(ShieldModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        ZStack {
            if let note = model.note {
                HStack(spacing: 10) {
                    Image(systemName: note.isProblem ? "exclamationmark.triangle.fill" : "info.circle.fill").foregroundStyle(note.isProblem ? Tone.warning : Color.ok).accessibilityHidden(true)
                    Text(note.text).font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    Button { model.dismissNote() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(width: 20, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Tone.secondary).accessibilityLabel("Close")
                }
                .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 11)
                .background(Color(hex: 0x141A38).opacity(0.97), in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Tone.edge))
                .shadow(color: .black.opacity(0.45), radius: 18, y: 8).frame(maxWidth: 520).fixedSize(horizontal: false, vertical: true)
                .id(note.id).transition(calm ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .onAppear { AccessibilityNotification.Announcement(note.text).post() }
            }
        }
        .animation(.timingCurve(0.22, 0.9, 0.3, 1, duration: 0.3), value: model.note)
    }
}
