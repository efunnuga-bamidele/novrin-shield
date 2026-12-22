import NovrinKit
import NovrinUI
import ShieldCore
import SwiftUI

/// Moves for as long as something is going on; how long that takes is not known.
struct SlidingBar: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.isSeen) private var isSeen
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calm || !isSeen)) { frame in
            GeometryReader { space in
                let t = frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6, eased = 0.5 - 0.5 * cos(.pi * t)
                Capsule().fill(LinearGradient(colors: [Color(hex: 0x7AA2FF), .ok], startPoint: .leading, endPoint: .trailing))
                    .frame(width: space.size.width * (calm ? 1 : 0.35)).offset(x: calm ? 0 : space.size.width * (-0.35 + 1.35 * eased))
            }
            .background(.white.opacity(0.14)).clipShape(.capsule)
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

/// What the scanner is doing, or did last.
struct ScanLine: View {
    @Environment(ShieldModel.self) private var model
    var body: some View {
        if let running = model.scanning {
            VStack(alignment: .leading, spacing: 8) {
                SlidingBar()
                TimelineView(.periodic(from: running.since, by: 1)) { Text("\(model.busy == .definitions ? "Getting the scan definitions" : "Scanning")… you can keep working. \(Words.elapsed(Int($0.date.timeIntervalSince(running.since))))").monospacedDigit() }
            }
        } else { Text(Words.last(model.settings.lastScan)) }
    }
}

struct ScansPage: View {
    @Environment(ShieldModel.self) private var model
    @State private var showsLog = false

    var body: some View {
        if !model.hasScanner { missing } else {
            ScrollView {
                VStack(spacing: 18) {
                    hero
                    if let last = model.settings.lastScan, !(last.moved + last.notMoved).isEmpty { found(last) }
                    if !model.log.isEmpty { log }
                }
                .padding(EdgeInsets(top: 0, leading: 30, bottom: 80, trailing: 30))
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var missing: some View {
        IntroPage(.scan, title: "File scans", tagline: "Novrin Shield scans with ClamAV, which comes from Homebrew.", features: ["Finds harmful files and moves them to quarantine", "Runs at the lowest priority, so you can keep working", "Can check each download as it arrives"]) {
            if model.hasBrew {
                Button(model.busy == .install ? "Installing ClamAV…" : "Install ClamAV") { Task { await model.installScanner() } }.buttonStyle(Pill(isMain: true, isLarge: true)).disabled(model.busy != nil)
                if model.busy == .install { SlidingBar().padding(.top, 14) }
            } else {
                Text("Install Homebrew first, then come back here.").foregroundStyle(Tone.secondary).padding(.bottom, 8)
                Button("Open brew.sh") { model.openHomebrew() }.buttonStyle(Pill(isMain: true, isLarge: true))
            }
        }
    }

    private var hero: some View {
        HStack(spacing: 60) {
            Halo(isWorking: model.scanning != nil, color: model.scanning != nil ? .onTheWay : Color(hex: 0x0EA5E9)) { EmblemView(.scan).frame(width: 210) }
            VStack(alignment: .leading, spacing: 10) {
                Text(model.scanning == nil ? "Scan files" : model.scanning?.kind == .full ? "Full scan" : "Quick scan").font(.system(size: 36, weight: .light)).accessibilityAddTraits(.isHeader)
                ScanLine().font(.system(size: 14)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    if model.scanning != nil { Button("Stop") { model.stopScan() }.buttonStyle(Pill(isMain: true, isLarge: true)) } else {
                        Button("Quick scan") { Task { await model.scan(.quick) } }.buttonStyle(Pill(isMain: true, isLarge: true)).help("Downloads, Desktop, Documents and what starts at login")
                        Button("Full scan") { Task { await model.scan(.full) } }.buttonStyle(Pill(isLarge: true)).help("Your whole home folder")
                    }
                }
                .padding(.vertical, 8)
                Text(model.definitions.map { "Scan definitions from \(Words.date($0))" } ?? "Scan definitions have not been downloaded yet.").font(.system(size: 12)).foregroundStyle(Tone.secondary)
                Button(model.busy == .definitions ? "Updating…" : "Update definitions") { Task { await model.updateDefinitions() } }.buttonStyle(Pill()).disabled(model.busy != nil || model.scanning != nil)
            }
            .frame(width: 330, alignment: .leading)
        }
        .frame(maxWidth: .infinity, minHeight: 420)
    }
    private func found(_ last: ScanResult) -> some View {
        Card("Last scan found") {
            ForEach(Array((last.moved + last.notMoved).enumerated()), id: \.offset) { _, threat in
                HStack(spacing: 12) {
                    DotView(status: .attention)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(threat.threat).font(.system(size: 14, weight: .semibold))
                        Text(threat.path + (threat.id == nil ? " · not moved" : " · moved to quarantine")).font(.system(size: 12)).foregroundStyle(Tone.secondary).textSelection(.enabled)
                    }
                }
            }
        }
        .frame(maxWidth: 700).fixedSize(horizontal: false, vertical: true)
    }
    private var log: some View {
        Card {
            Button { withAnimation(.novrinSlide) { showsLog.toggle() } } label: {
                HStack { Text("Details").font(.system(size: 13, weight: .semibold)); Spacer(); Image(systemName: "chevron.right").rotationEffect(.degrees(showsLog ? 90 : 0)).font(.system(size: 11, weight: .bold)) }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(showsLog ? "Shown" : "Hidden")
            if showsLog { ScrollView { Text(model.log.suffix(4000)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Tone.secondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 170) }
        }
        .frame(maxWidth: 700).fixedSize(horizontal: false, vertical: true)
    }
}

struct QuarantinePage: View {
    @Environment(ShieldModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        if model.quarantined.isEmpty {
            IntroPage(.box, title: "Nothing in quarantine", tagline: "Files a scan finds harmful are moved here, where they cannot run.", features: ["Put a file back if you know it is safe", "Or delete it for good"])
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    PageHead("Quarantine", note: "Harmful files are kept here, where they cannot run.").padding(.bottom, 8)
                    ForEach(model.quarantined) { entry in
                        HStack(spacing: 14) {
                            EmblemView(.box).frame(width: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                                Text("\(entry.threat) · \(Words.date(entry.when))").font(.system(size: 12)).foregroundStyle(Tone.warning)
                                Text(entry.path).font(.system(size: 12)).foregroundStyle(Tone.secondary).lineLimit(1).truncationMode(.middle).help(entry.path)
                            }
                            Spacer(minLength: 8)
                            Button("Put back…") { Task { await model.putBack(entry) } }.buttonStyle(Pill()).accessibilityLabel("Put back \(entry.name)")
                            Button("Delete…") { Task { await model.delete(entry) } }.buttonStyle(Pill()).accessibilityLabel("Delete \(entry.name)")
                        }
                        .padding(14).modifier(Glass()).transition(calm ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: 720).padding(30).padding(.bottom, 50).frame(maxWidth: .infinity)
                .animation(calm ? nil : .novrinSlide, value: model.quarantined)
            }
        }
    }
}

struct SettingsPage: View {
    @Environment(ShieldModel.self) private var model
    @State private var needsApproval = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PageHead("Settings").padding(.bottom, 10)
                card("File scans") {
                    SettingRow("Weekly scan", note: "A quick scan every Monday at noon, even when this app is closed.") { toggle("Weekly scan", model.isWeekly, !model.hasScanner && !model.isWeekly) { on in Task { await model.setWeekly(on) } } }
                    SettingRow("Check new downloads", note: "Each file is checked as it arrives in Downloads.") { toggle("Check new downloads", model.settings.watchDownloads, !model.hasScanner && !model.settings.watchDownloads) { on in Task { await model.setWatching(on) } } }
                }
                card("Firewall") {
                    SettingRow("Firewall", note: "Blocks incoming connections to apps you have not allowed. macOS asks for an administrator password.") { firewall(.firewall, .firewall, "Firewall") }
                    SettingRow("Stealth mode", note: "Your Mac does not answer pings or probes from the network.") { firewall(.stealth, .stealth, "Stealth mode") }
                }
                card("Encrypted DNS") {
                    SettingRow(model.status(.dns) == .ok ? "Encrypted DNS is on" : "Encrypted DNS", note: "Keeps the websites you look up private from the network you are on. Uses Quad9; macOS installs it as a profile you approve in System Settings.") {
                        HStack(spacing: 10) {
                            Picker("DNS protocol", selection: Binding { model.settings.dnsProtocol } set: { model.setDNSProtocol($0) }) { ForEach(MacOS.DNSProtocol.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.labelsHidden().fixedSize()
                            Button("Install profile") { Task { await model.installDNS() } }.buttonStyle(Pill())
                        }
                    }
                    SettingRow("Remove or check the profile", note: "To turn encrypted DNS off, remove “Novrin Shield: encrypted DNS” in System Settings.") { Button("Open Settings") { model.openSettings(.dns) }.buttonStyle(Pill()) }
                }
                card("This app") {
                    SettingRow("Open at login", note: "Novrin Shield starts in the menu bar when you log in.") { toggle("Open at login", model.opensAtLogin, false) { model.setOpenAtLogin($0); look() } }
                    if needsApproval { SettingRow("macOS has this switched off", note: "Allow Novrin Shield in System Settings › General › Login Items.") { Button("Open Login Items") { LoginItem.openSettings() }.buttonStyle(Pill()) } }
                }
                Text("Novrin Shield \(model.version)").font(.system(size: 12)).foregroundStyle(Tone.tertiary)
            }
            .frame(maxWidth: 660).padding(30).padding(.bottom, 40).frame(maxWidth: .infinity)
        }
        .onAppear(perform: look)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in look() }
    }
    private func look() { needsApproval = LoginItem.needsApproval }
    private func card(_ title: String, @ViewBuilder _ content: () -> some View) -> some View { Card(title, content: content).fixedSize(horizontal: false, vertical: true) }
    private func toggle(_ name: String, _ isOn: Bool, _ isOff: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(name, isOn: Binding { isOn } set: { set($0) }).toggleStyle(.switch).labelsHidden().disabled(isOff)
    }
    /// Shows what macOS says, not what was asked for.
    private func firewall(_ part: MacOS.FirewallSwitch, _ id: Check.ID, _ name: String) -> some View {
        HStack(spacing: 10) {
            if model.busy == .firewall(part) { ProgressView().controlSize(.small) }
            toggle(name, model.status(id) == .ok, model.busy != nil) { on in Task { await model.setFirewall(part, on) } }
        }
    }
}
