import Foundation
import NovrinKit
import Testing
@testable import ShieldApp
@testable import ShieldCore

/// A made-up Mac: it keeps what was asked of it.
@MainActor final class FakeMac {
    let home: URL
    private(set) var ran: [Line] = [], notices: [String] = [], opened: [URL] = [], asked: [String] = [], allowed = 0, readings = 0
    var findings: Findings = Dictionary(uniqueKeysWithValues: Check.ID.allCases.map { ($0, .ok) })
    var answers: [String: Answer] = [:], noticeTakes = 0.0, questionTakes = 0.0, slowFrom = Int.max, confirms = true, tools: Set<String> = ["clamscan", "freshclam", "brew"], step = 0.0
    /// A program in here runs until it is stopped, or taken out again
    var slow: Set<String> = []
    private(set) var most = 0, ended = 0
    private var now = 0

    init() {
        home = URL(filePath: realpath(NSTemporaryDirectory(), nil).map { String(cString: $0) }!).appending(path: "novrin-shield-app-\(UUID().uuidString)")
        for name in ["Downloads", "Library", "Support/clamav"] { try! FileManager.default.createDirectory(at: home.appending(path: name), withIntermediateDirectories: true) }
        put("Support/clamav/daily.cld")
    }
    deinit { try? FileManager.default.removeItem(at: home) }
    @discardableResult func put(_ name: String, _ text: String = "x") -> String { let u = home.appending(path: name); try! Data(text.utf8).write(to: u); return u.path }
    func has(_ name: String) -> Bool { FileManager.default.fileExists(atPath: home.appending(path: name).path) }
    func names() -> [String] { ran.map { name($0) } }
    private func name(_ line: Line) -> String { line.program == "/usr/bin/nice" ? "clamscan" : (line.program as NSString).lastPathComponent }

    func model() -> ShieldModel {
        let tools = tools
        return ShieldModel(folder: AppFolder(url: home.appending(path: "Support")), mac: MacParts(
            findings: { await self.read() }, run: { await self.run($0, $1) }, tool: { tools.contains($0) ? "/t/\($0)" : nil }, home: home.path, program: "/A/Novrin Shield",
            open: { self.opened.append($0) }, allowNotices: { if self.questionTakes > 0 { try? await Task.sleep(for: .seconds(self.questionTakes)) }; self.allowed += 1 }, notify: { if self.noticeTakes > 0 { try? await Task.sleep(for: .seconds(self.noticeTakes)) }; self.notices.append($0) }, setOpenAtLogin: { _ in }, opensAtLogin: { false },
            confirm: { m, _, _, _ in self.asked.append(m); return self.confirms }, step: { self.step }), version: "1")
    }
    private func read() async -> Findings { readings += 1; let f = findings; try? await Task.sleep(for: .milliseconds(20)); return f }
    private func run(_ line: Line, _ stopper: Stopper) async -> Answer {
        let name = name(line)
        ran.append(line); now += 1; most = max(most, now)
        defer { now -= 1; ended += 1 }
        while slow.contains(name) || ran.count >= slowFrom { if stopper.isStopped { return Answer(code: 143, out: "") }; try? await Task.sleep(for: .milliseconds(10)) }
        return answers[name] ?? Answer(code: 0, out: name == "clamscan" ? "Scanned files: 1\n" : "")
    }
}
@MainActor private func wait(_ until: () -> Bool) async { for _ in 0..<500 where !until() { try? await Task.sleep(for: .milliseconds(10)) } }

@MainActor @Suite struct ModelTests {
    @Test func checkUpShownAreaByArea() async {
        let mac = FakeMac(); mac.step = 0.03
        let m = mac.model()
        var seen: [Phase] = []
        m.changed = { if seen.last != m.phase { seen.append(m.phase) } }
        await m.check()
        #expect(seen == [.checking] + (0..<6).map(Phase.showing) + [.done] && m.score.value == 100)
        mac.step = 5
        let began = Date()
        async let slow: () = m.check()
        await wait { m.phase == .showing(0) }
        m.skip()
        await slow
        #expect(m.phase == .done && Date().timeIntervalSince(began) < 2)
    }
    @Test func quietCheckUpDoesNotMove() async {
        let mac = FakeMac(), m = mac.model()
        await m.check()
        mac.findings[.dns] = .attention
        var moved = false
        m.changed = { if m.phase != .done { moved = true } }
        await m.check(isShown: false)
        #expect(!moved && m.score.value == 90)
        // Asked for while an older reading is under way: the newer facts count
        async let first: () = m.check(isShown: false)
        await wait { mac.readings == 3 }
        mac.findings[.dns] = .ok
        await m.check(isShown: false); await first
        #expect(m.score.value == 100)
    }
    @Test func rechecksOnlyAfterSystemSettings() async {
        let mac = FakeMac(), m = mac.model()
        await m.check(); await m.cameBack()
        #expect(mac.readings == 1)
        m.openSettings(.filevault); await m.cameBack(); await m.cameBack()
        #expect(mac.readings == 2 && mac.opened.count == 1)
    }

    @Test func scanFindsMovesAndTells() async {
        let mac = FakeMac(), bad = mac.put("Downloads/bad.bin"), m = mac.model()
        mac.answers["clamscan"] = Answer(code: 1, out: "\(bad): Evil FOUND\nScanned files: 1\n")
        await m.scan(.quick); await m.told(within: 5)
        #expect(!mac.has("Downloads/bad.bin") && m.quarantined.map(\.path) == [bad] && m.note?.isProblem == true && mac.notices.count == 1 && m.scanning == nil)
        #expect(ShieldCore.Settings.load(AppFolder(url: mac.home.appending(path: "Support"))).lastScan?.infected == 1)
        m.hasWindow = true; mac.put("Downloads/bad.bin")
        await m.scan(.quick); await m.told(within: 5)
        #expect(mac.notices.count == 1, "the window shows it")
        // Putting one back needs a yes, and the next scan leaves it alone
        await m.delete(m.quarantined[0])
        mac.confirms = false; await m.putBack(m.quarantined[0]); await m.delete(m.quarantined[0])
        #expect(m.quarantined.count == 1 && mac.asked.count == 3)
        mac.confirms = true; await m.putBack(m.quarantined[0])
        #expect(m.quarantined.isEmpty && mac.has("Downloads/bad.bin"))
        await m.scan(.quick)
        #expect(m.quarantined.isEmpty && m.settings.lastScan?.result == .clean && mac.has("Downloads/bad.bin"))
    }
    @Test func scansOneAtATimeAndStops() async {
        let mac = FakeMac(), m = mac.model()
        mac.slow = ["clamscan"]
        async let quiet: () = m.scanQuietly()
        await wait { mac.ran.count == 1 }
        async let asked: () = m.scan(.full)
        await wait { m.scanning != nil }
        #expect(m.scanning?.kind == .full && mac.ran.count == 1, "it waits, and shows that at once")
        await m.scan(.quick) // one is asked for already
        m.stopScan()
        await asked
        #expect(m.scanning == nil && mac.ran.count == 1, "it stops while the other still runs")
        mac.slow = []
        await quiet
        #expect(mac.ran.count == 1 && m.note?.text == "Scan stopped." && mac.most == 1 && m.settings.lastScan?.kind == .quick)
        mac.slow = ["clamscan"]
        async let again: () = m.scan(.full)
        await wait { mac.ran.count == 2 }
        #expect(m.isWorking)
        m.stopScan(); await again
        #expect(m.note?.text == "Scan stopped." && !m.isWorking && m.settings.lastScan?.kind == .quick, "the last whole scan stays")
    }
    @Test func leavingStartsNothingNew() async {
        let mac = FakeMac(), m = mac.model()
        mac.slow = ["clamscan"]
        async let one: () = m.scan(.full)
        await wait { mac.ran.count == 1 }
        async let two: () = m.scanQuietly()
        try? await Task.sleep(for: .milliseconds(100))
        m.stopEverything()
        await one; await two
        #expect(mac.ran.count == 1 && !m.isWorking)
    }
    @Test func leavingDuringTheUpdateDoesNotScan() async {
        let mac = FakeMac(), m = mac.model()
        mac.slow = ["freshclam"]
        async let weekly: () = m.scanQuietly(updateFirst: true)
        await wait { mac.ran.count == 1 }
        m.stopEverything(); await weekly
        #expect(mac.names() == ["freshclam"] && !m.isWorking)
    }
    @Test func aScanIsWorkUntilItsResultIsKept() async {
        let mac = FakeMac(), bad = mac.put("Downloads/bad.bin"), m = mac.model()
        mac.answers["clamscan"] = Answer(code: 1, out: "\(bad): Evil FOUND\nScanned files: 1\n")
        mac.noticeTakes = 0.3
        async let scan: () = m.scan(.quick)
        var early = false
        await wait { if !mac.ran.isEmpty, m.settings.lastScan == nil, !m.isWorking { early = true }; return m.settings.lastScan != nil }
        await scan
        #expect(!early && !m.isWorking && m.scanning == nil && mac.notices.isEmpty, "a question about notifications holds nothing up")
        await m.told(within: 5)
        #expect(mac.notices.count == 1)
        mac.noticeTakes = 30; mac.put("Downloads/bad.bin"); await m.scan(.quick)
        let began = Date(); await m.told(within: 0.2)
        #expect(Date().timeIntervalSince(began) < 3)
    }
    /// The scanner is done, and a large file that was put back is being compared: the moment to quit in.
    @Test func leavingBeforeTheFilesAreMoved() async throws {
        let mac = FakeMac(), big = mac.put("Downloads/big.bin"), bad = mac.put("Downloads/bad.bin")
        let file = try FileHandle(forWritingTo: URL(filePath: big)); try file.truncate(atOffset: 1 << 30); try file.close()
        try AllowList(folder: AppFolder(url: mac.home.appending(path: "Support"))).add(big)
        let m = mac.model()
        mac.answers["clamscan"] = Answer(code: 1, out: "\(big): Evil FOUND\n\(bad): Evil FOUND\nScanned files: 2\n")
        async let scan: () = m.scan(.quick)
        await wait { mac.ended == 1 }
        try await Task.sleep(for: .milliseconds(30))
        #expect(m.settings.lastScan == nil && m.isWorking, "the app waits for the result")
        m.stopEverything(); await scan
        #expect(mac.ran.count == 1 && mac.has("Downloads/bad.bin") && m.settings.lastScan?.notMoved.map(\.path) == [bad] && !m.isWorking)
        #expect(m.note?.text.hasPrefix("The scan was stopped before 1 harmful file could be moved.") == true)
    }
    @Test func aDownloadFoundWhileLeavingIsKeptOnRecord() async throws {
        let mac = FakeMac(), m = mac.model()
        await m.setWatching(true)
        try await Task.sleep(for: .milliseconds(700))
        let bad = mac.put("Downloads/new.bin")
        mac.answers["clamscan"] = Answer(code: 1, out: "\(bad): Evil FOUND\nScanned files: 1\n")
        mac.slowFrom = 2 // the second look
        await wait { mac.ran.count == 2 }; await wait { mac.ran.count == 2 }
        m.stopEverything()
        await wait { !m.isWorking }; await m.told(within: 5)
        #expect(mac.has("Downloads/new.bin") && m.settings.lastScan?.notMoved.map(\.path) == [bad] && mac.notices.count == 1)
    }
    @Test func quittingDoesNotWaitForTheNoticeQuestion() async {
        let mac = FakeMac(), m = mac.model()
        mac.questionTakes = 3
        async let weekly: () = m.setWeekly(true)
        await wait { m.isWeekly && mac.ended == 2 }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!m.isWorking && mac.allowed == 0)
        await weekly
        #expect(mac.allowed == 1)
    }
    @Test func anUpdateSomeoneStoppedIsBegunAgain() async throws {
        let mac = FakeMac(), m = mac.model()
        try FileManager.default.removeItem(at: mac.home.appending(path: "Support/clamav/daily.cld"))
        mac.slow = ["freshclam"]
        async let asked: () = m.scan(.quick)
        await wait { mac.ran.count == 1 }
        async let quiet: () = m.scanQuietly()
        try? await Task.sleep(for: .milliseconds(100))
        m.stopScan(); await asked
        await wait { mac.ran.count == 2 }
        mac.slow = []; await quiet
        #expect(mac.names() == ["freshclam", "freshclam", "clamscan"])
    }
    @Test func definitionsComeFirst() async throws {
        let mac = FakeMac(), m = mac.model()
        try FileManager.default.removeItem(at: mac.home.appending(path: "Support/clamav/daily.cld"))
        mac.answers["freshclam"] = Answer(code: 1, out: "no network")
        await m.scan(.quick)
        #expect(mac.names() == ["freshclam"] && m.note?.isProblem == true && m.settings.lastScan == nil && m.busy == nil)
        mac.answers = [:]; mac.slow = ["freshclam"]
        async let one: () = m.updateDefinitions()
        await wait { mac.ran.count == 2 }
        async let two: () = m.scan(.quick)
        await wait { m.scanning != nil }
        mac.slow = []
        await one; await two
        #expect(mac.names() == ["freshclam", "freshclam", "clamscan"] && m.settings.lastScan?.result == .clean)
    }
    @Test func newDownloads() async {
        let mac = FakeMac(), m = mac.model()
        await m.setWatching(true)
        #expect(mac.allowed == 1 && m.settings.watchDownloads)
        try? await Task.sleep(for: .milliseconds(700))
        let bad = mac.put("Downloads/new.bin")
        mac.answers["clamscan"] = Answer(code: 1, out: "\(bad): Evil FOUND\nScanned files: 1\n")
        await wait { !mac.notices.isEmpty }
        for _ in 0..<500 where mac.notices.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(mac.notices.count == 1 && m.quarantined.count == 1 && m.settings.lastScan == nil && mac.ran.last?.args.last == bad)
        await m.setWatching(false)
        #expect(!m.settings.watchDownloads)
    }
    @Test func weeklyScan() async throws {
        let mac = FakeMac(), m = mac.model(), file = "Library/LaunchAgents/\(MacOS.agentName)"
        await m.setWeekly(true)
        #expect(m.isWeekly && mac.names() == ["launchctl", "launchctl"] && mac.allowed == 1)
        #expect(try String(contentsOf: mac.home.appending(path: file), encoding: .utf8).contains("<string>/A/Novrin Shield</string>"))
        await m.setWeekly(false)
        #expect(!m.isWeekly && !mac.has(file))
        mac.answers["launchctl"] = Answer(code: 5, out: "Bootstrap failed: 5")
        await m.setWeekly(true)
        #expect(!m.isWeekly && !mac.has(file) && m.note?.isProblem == true)
    }
    @Test func firewallAndDNS() async {
        let mac = FakeMac(), m = mac.model()
        mac.findings[.firewall] = .attention
        await m.setFirewall(.firewall, true)
        #expect(mac.names() == ["osascript"] && m.status(.firewall) == .attention && m.busy == nil, "what macOS says counts")
        mac.answers["osascript"] = Answer(code: 1, out: "User canceled. (-128)")
        await m.setFirewall(.stealth, false)
        #expect(m.note?.text.contains("permission was not given") == true && m.note?.isProblem == false)
        m.setDNSProtocol(.tls); await m.installDNS()
        #expect(mac.names().last == "open" && mac.has("Support/\(MacOS.profileName)"))
    }
    @Test func installing() async {
        let mac = FakeMac(); mac.tools = ["brew"]
        let m = mac.model()
        #expect(!m.hasScanner && m.hasBrew)
        await m.scan(.quick)
        #expect(mac.ran.isEmpty && m.note?.isProblem == true)
        mac.slow = ["sh"]
        async let install: () = m.installScanner()
        await wait { mac.ran.count == 1 }
        #expect(m.busy == .install && !m.isWorking, "quitting does not wait for it")
        mac.slow = []; await install
        #expect(m.busy == nil && m.note?.text == "ClamAV is installed.")
    }
    @Test func theInstallCommand() async {
        let mac = FakeMac(), log = mac.home.appending(path: "a b.log")
        #expect(await Command.run(ClamAV.install("/bin/echo", log: log)) == Answer(code: 0, out: "install clamav\n"))
        #expect(await Command.run(ClamAV.install("/usr/bin/false", log: log)).code == 1)
    }
}

@MainActor @Suite struct LookTests {
    @Test func motion() {
        #expect(Motion.swing(0, seconds: 2) == 0 && abs(Motion.swing(1, seconds: 2) - 1) < 1e-9)
        #expect(Motion.ripple(0, 0)!.scale == 0.95 && Motion.ripple(0, 1) == nil && Motion.ripple(3, 0) == nil)
    }
    @Test func menuBarIcon() {
        #expect(MenuBar.icon(nil).isTemplate && !MenuBar.icon(.good).isTemplate && !MenuBar.icon(.attention).isTemplate)
        #expect(Set([nil, .good, .fair, .attention].map { MenuBar.icon($0).tiffRepresentation }).count == 4)
    }
    @Test func oneCopy() {
        let mac = FakeMac(), folder = AppFolder(url: mac.home.appending(path: "Support")), first = InstanceLock(folder)
        #expect(first != nil && InstanceLock(folder) == nil)
        first?.release()
        #expect(InstanceLock(folder) != nil)
    }
}
