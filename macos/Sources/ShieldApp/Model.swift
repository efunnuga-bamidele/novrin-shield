import Foundation
import NovrinKit
import ShieldCore

/// What the app needs from the Mac. A test copy gives stand-ins for all of it.
struct MacParts: Sendable {
    var findings: @Sendable () async -> Findings = { await Facts.read() }
    /// Runs a program to its end.
    var run: @Sendable (Line, Stopper) async -> Answer = { await Command.run($0, stopper: $1) }
    /// Where a program from Homebrew is: clamscan, freshclam or brew.
    var tool: @Sendable (String) -> String? = { ClamAV.tool($0) }
    var home = NSHomeDirectory(), program = Bundle.main.executablePath ?? ""
    var open: @MainActor @Sendable (URL) -> Void
    var allowNotices: @MainActor @Sendable () async -> Void
    var notify: @MainActor @Sendable (String) async -> Void
    var setOpenAtLogin: @MainActor @Sendable (Bool) throws -> Void
    var opensAtLogin: @MainActor @Sendable () -> Bool
    /// A question with a button; true when the button was chosen.
    var confirm: @MainActor @Sendable (_ message: String, _ detail: String, _ button: String, _ isDangerous: Bool) async -> Bool
    /// How long each area is shown during a check-up; 0 when movement is unwanted.
    var step: @MainActor @Sendable () -> Double = { 0.6 }
}

struct Note: Equatable, Identifiable { let id = UUID(); let text: String, isProblem: Bool }

@MainActor @Observable final class ShieldModel {
    enum Page: String, CaseIterable { case home, scans, quarantine, settings }
    enum Busy: Equatable { case definitions, install, firewall(MacOS.FirewallSwitch) }
    struct Running: Equatable { let kind: ScanResult.Kind, since: Date }

    var page = Page.home
    /// The area whose details are open
    var detail: Area?
    private(set) var findings: Findings = [:]
    private(set) var phase = Phase.checking
    private(set) var scanning: Running?
    private(set) var busy: Busy?
    private(set) var settings: Settings
    private(set) var quarantined: [Quarantine.Entry] = []
    private(set) var log = ""
    private(set) var note: Note?
    private(set) var isWeekly = false
    private(set) var opensAtLogin = false
    private(set) var hasScanner = false
    private(set) var hasBrew = false
    private(set) var definitions: Date?
    /// Whether anyone can see a window. What moves by itself rests while nobody can.
    var isSeen = false { didSet { if isSeen, !oldValue { look() } } }
    /// Whether the main window is there to show what a scan found
    @ObservationIgnored var hasWindow = false
    let version: String

    private let folder: AppFolder, mac: MacParts, quarantine: Quarantine, allowed: AllowList, agent: URL
    private var database: AppFolder { folder.folder("clamav") }
    @ObservationIgnored private var watch: FolderWatch?
    @ObservationIgnored private var arrived: [String] = []
    @ObservationIgnored private var isEmptying = false
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var reading: Task<Findings, Never>?
    @ObservationIgnored private var isUpdating = false
    /// How the last update of the definitions ended; nil when it was stopped
    @ObservationIgnored private var updated: Bool?
    /// Whether a scan has its turn
    @ObservationIgnored private var isScanning = false
    /// What has to reach its end before the app goes: a scan is over when its files are moved and its result is kept.
    @ObservationIgnored private var jobs = 0
    @ObservationIgnored private var isLeaving = false
    @ObservationIgnored private var telling: Task<Void, Never>?
    @ObservationIgnored private var stoppers: [ObjectIdentifier: Stopper] = [:]
    @ObservationIgnored private var scanStopper: Stopper?
    @ObservationIgnored private var isSkipping = false
    @ObservationIgnored private var recheckWhenBack = false
    /// Called when what the menu bar shows may have changed
    @ObservationIgnored var changed: () -> Void = {}

    init(folder: AppFolder, mac: MacParts, version: String) {
        self.folder = folder; self.mac = mac; self.version = version
        quarantine = Quarantine(folder: folder.folder("quarantine")); allowed = AllowList(folder: folder)
        agent = URL(filePath: mac.home).appending(path: "Library/LaunchAgents/\(MacOS.agentName)")
        settings = Settings.load(folder)
        look()
    }

    var score: Score { Score(findings) }
    var isChecking: Bool { phase != .done }
    func status(_ id: Check.ID) -> Status { findings[id, default: .unknown] }

    /// Reads again what can change outside the app.
    func look() {
        quarantined = quarantine.list()
        hasScanner = mac.tool("clamscan") != nil; hasBrew = mac.tool("brew") != nil
        definitions = ClamAV.definitionsDate(database.url)
        isWeekly = FileManager.default.fileExists(atPath: agent.path); opensAtLogin = mac.opensAtLogin()
        changed()
    }

    // MARK: Notes

    func say(_ text: String, isProblem: Bool = false) {
        fading?.cancel()
        note = Note(text: text, isProblem: isProblem)
        guard !isProblem else { return }
        fading = Task { [weak self] in if (try? await Task.sleep(for: .seconds(8))) != nil { self?.note = nil } }
    }
    func dismissNote() { fading?.cancel(); note = nil }
    private func say(_ error: any Error) { say(error.localizedDescription, isProblem: true) }

    // MARK: The check-up

    /// Shown area by area when a person asked for it.
    func check(isShown: Bool = true) async {
        guard isShown else {
            // What is being read now may be older than the change that asked for this.
            if let reading { _ = await reading.value }
            findings = await read()
            if !isShowing { phase = .done }
            return changed()
        }
        guard !isShowing else { return }
        isShowing = true; isSkipping = false; detail = nil; phase = .checking
        changed()
        findings = await read()
        while phase != .done {
            let step = mac.step()
            phase = isSkipping || step <= 0 ? .done : phase.next
            changed()
            if phase != .done { await pause(step) }
        }
        isShowing = false
    }
    private(set) var isShowing = false
    private func read() async -> Findings {
        if let reading { return await reading.value }
        // Over before anyone who waited for it goes on, so they never get these facts for newer ones.
        let task = Task { let found = await mac.findings(); reading = nil; return found }
        reading = task
        return await task.value
    }
    private func pause(_ seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while !isSkipping, Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
    }
    /// Shows the results at once.
    func skip() { isSkipping = true }

    func openSettings(_ id: Check.ID) { recheckWhenBack = true; mac.open(Check.named(id).settings) }
    /// Someone who comes back from System Settings expects to see what they changed.
    func cameBack() async { look(); if recheckWhenBack { recheckWhenBack = false; await check(isShown: false) } }

    // MARK: Scans

    private func run(_ line: Line, _ stopper: Stopper = Stopper()) async -> Answer {
        guard !isLeaving else { return Answer(code: 143, out: "") }
        stoppers[ObjectIdentifier(stopper)] = stopper
        defer { stoppers[ObjectIdentifier(stopper)] = nil }
        return await mac.run(line, stopper)
    }

    func scan(_ kind: ScanResult.Kind) async {
        guard scanning == nil else { return }
        let stopper = Stopper()
        scanStopper = stopper; scanning = Running(kind: kind, since: Date()); dismissNote(); changed()
        let problem = await scan(kind, kind == .full ? [mac.home] : Scan.quickTargets(mac.home), stopper)
        scanStopper = nil; scanning = nil
        look()
        if let problem { say(problem, isProblem: true) }
    }
    func stopScan() { scanStopper?.stop() }

    /// The weekly scan, or one while nobody waits for it: it speaks up only when it finds something.
    func scanQuietly(updateFirst: Bool = false) async {
        if updateFirst { _ = await update(isQuiet: true) }
        _ = await scan(.quick, Scan.quickTargets(mac.home), Stopper(), isQuiet: true)
        look()
    }

    /// One at a time: each loads all the definitions. Returns what stood in the way.
    private func scan(_ kind: ScanResult.Kind, _ targets: [String], _ stopper: Stopper, isQuiet: Bool = false) async -> String? {
        guard !isLeaving else { return nil }
        guard let clamscan = mac.tool("clamscan") else { return "The file scanner is not installed." }
        if !ClamAV.hasDefinitions(database.url) {
            let updated = await update(isQuiet: isQuiet, stopper)
            if stopper.isStopped || isLeaving { if !isQuiet { say("Scan stopped.") }; return nil }
            guard updated else { return "Scan definitions have not been downloaded yet." }
        }
        while isScanning, !stopper.isStopped, !isLeaving { try? await Task.sleep(for: .milliseconds(50)) }
        guard !stopper.isStopped, !isLeaving else { if !isQuiet { say("Scan stopped.") }; return nil }
        isScanning = true; jobs += 1
        defer { isScanning = false; jobs -= 1 }
        let scan = Scan(kind: kind, targets: targets, clamscan: clamscan, database: database.url, quarantine: quarantine, allowed: allowed)
        let (result, log) = await Task.detached { [self] in await scan.run { await self.run($0, stopper) } }.value
        let isStopped = stopper.isStopped || isLeaving, words = Words.finished(result, stopped: isStopped)
        // One that was stopped says nothing new, unless it had found something that is still there.
        let isFound = result.result == .infected
        if isStopped ? isFound : kind != .watch { settings.lastScan = result; save() }
        quarantined = quarantine.list()
        if !isQuiet { self.log = log; say(words, isProblem: isFound) }
        else if isFound { self.log = log; say(words, isProblem: true) }
        if isFound, isQuiet || !hasWindow {
            // Not waited for: macOS may first ask a person whether it may show it.
            telling = Task { [mac] in await mac.notify(words) }
        }
        return nil
    }
    /// Until the last notification is out, or so many seconds.
    func told(within seconds: Double) async {
        guard let telling else { return }
        let end = Date().addingTimeInterval(seconds)
        var isOut = false
        Task { await telling.value; isOut = true }
        while !isOut, Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
    }

    func updateDefinitions() async {
        guard busy == nil else { return }
        dismissNote()
        let done = await update(isQuiet: false)
        say(done ? "Scan definitions are up to date." : "Scan definitions could not be updated.", isProblem: !done)
    }
    private func update(isQuiet: Bool, _ stopper: Stopper = Stopper()) async -> Bool {
        while isUpdating {
            if stopper.isStopped || isLeaving { return false }
            try? await Task.sleep(for: .milliseconds(50))
            // One that someone else stopped is begun again.
            if !isUpdating, let updated { return updated }
        }
        guard let freshclam = mac.tool("freshclam"), let line = try? ClamAV.update(freshclam, database: database) else { return false }
        let isMine = !isQuiet && busy == nil
        if isMine { busy = .definitions }
        isUpdating = true
        let answer = await run(line, stopper), done = answer.code == 0
        if !isQuiet { log = answer.out }
        isUpdating = false; updated = stopper.isStopped ? nil : done
        if isMine { busy = nil }
        look()
        return done
    }

    func installScanner() async {
        guard busy == nil else { return }
        guard let brew = mac.tool("brew") else { return say("Install Homebrew from brew.sh first, then come back and install ClamAV.") }
        busy = .install; dismissNote()
        try? folder.create()
        // Not among what is stopped at quitting: half an installation would be worse than one that goes on.
        let answer = await mac.run(ClamAV.install(brew, log: folder.file("install.log")), Stopper())
        busy = nil; log = answer.out
        look()
        say(answer.code == 0 ? "ClamAV is installed." : "ClamAV could not be installed.", isProblem: answer.code != 0)
    }
    func openHomebrew() { mac.open(URL(string: "https://brew.sh")!) }

    /// Whether something runs that has to be ended before the app goes.
    var isWorking: Bool { jobs > 0 || !stoppers.isEmpty }
    /// For good: nothing begins after this.
    func stopEverything() { isLeaving = true; arrived = []; watch?.stop(); watch = nil; stoppers.values.forEach { $0.stop() } }

    // MARK: Downloads

    func startWatching() async {
        watch?.stop(); watch = nil
        guard settings.watchDownloads else { return }
        watch = FolderWatch(mac.home + "/Downloads") { [weak self] file in self?.arrived.append(file); Task { await self?.scanArrived() } }
    }
    /// Files that arrive during a scan are scanned together in the next.
    private func scanArrived() async {
        guard !isEmptying else { return }
        isEmptying = true
        while !arrived.isEmpty {
            let files = arrived
            arrived = []
            _ = await scan(.watch, files, Stopper(), isQuiet: true)
        }
        isEmptying = false
    }
    /// The first notification needs a person's permission, so it is asked for before anything is found.
    func prepareNotices() async { if settings.watchDownloads || isWeekly { await mac.allowNotices() } }

    func setWatching(_ on: Bool) async {
        settings.watchDownloads = on; save()
        await startWatching()
        if on, watch == nil { settings.watchDownloads = false; save(); return say("Your Downloads folder could not be opened.", isProblem: true) }
        say(on ? "New downloads are now checked as they arrive." : "New downloads are no longer checked as they arrive.")
        await prepareNotices()
    }

    // MARK: Quarantine

    func putBack(_ entry: Quarantine.Entry) async {
        guard await mac.confirm("Put “\(entry.name)” back?", "The scanner found \(entry.threat) in it. Put it back only if you are sure it is safe. It will not be reported again unless it changes.", "Put Back", true) else { return }
        do {
            let place = try quarantine.restore(entry.id)
            watch?.know(place)
            say("The file was put back where it was.")
            try allowed.add(place)
        } catch { say(error) }
        look()
    }
    func delete(_ entry: Quarantine.Entry) async {
        guard await mac.confirm("Delete “\(entry.name)” for good?", "It does not go to the Trash and cannot be brought back.", "Delete", true) else { return }
        do { try quarantine.delete(entry.id); say("The file was deleted for good.") } catch { say(error) }
        look()
    }

    // MARK: Settings

    private func save() { do { try settings.save(folder) } catch { say(error) } }

    func setWeekly(_ on: Bool) async {
        let uid = getuid()
        jobs += 1 // never left half done
        _ = await mac.run(MacOS.unload(uid: uid), Stopper())
        if on {
            do {
                try FileManager.default.createDirectory(at: agent.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(MacOS.weeklyScan(program: mac.program).utf8).write(to: agent, options: .atomic)
            } catch { jobs -= 1; look(); return say(error) }
            let answer = await mac.run(MacOS.load(agent, uid: uid), Stopper())
            if answer.code == 0 { say("A quick scan will run every Monday at noon.") }
            else {
                try? FileManager.default.removeItem(at: agent)
                say("The weekly scan could not be set up. \(answer.out.trimmingCharacters(in: .whitespacesAndNewlines))", isProblem: true)
            }
        } else {
            do { try FileManager.default.removeItem(at: agent); say("The weekly scan is off.") } catch CocoaError.fileNoSuchFile {} catch { say(error) }
        }
        jobs -= 1
        look()
        await prepareNotices() // a question that may stay open: quitting does not wait for it
    }
    func setFirewall(_ part: MacOS.FirewallSwitch, _ on: Bool) async {
        guard busy == nil else { return }
        busy = .firewall(part); dismissNote()
        let answer = await run(MacOS.set(part, on))
        await check(isShown: false)
        busy = nil
        if answer.code == 0 { say("\(part.name) is \(on ? "on" : "off").") }
        else if MacOS.wasCancelled(answer) { say("\(part.name) was not changed: permission was not given.") }
        else { say("\(part.name) could not be changed.", isProblem: true) }
    }
    func setDNSProtocol(_ kind: MacOS.DNSProtocol) { settings.dnsProtocol = kind; save() }
    func installDNS() async {
        do {
            try folder.write(Data(MacOS.dnsProfile(settings.dnsProtocol).utf8), to: MacOS.profileName)
            recheckWhenBack = true
            let answer = await run(Line("/usr/bin/open", [folder.file(MacOS.profileName).path]))
            if answer.code == 0 { say("Now approve it in System Settings: General › Device Management, then Install.") } else { say("The profile could not be opened.", isProblem: true) }
        } catch { say(error) }
    }
    func setOpenAtLogin(_ on: Bool) {
        do { try mac.setOpenAtLogin(on) } catch { say(error) }
        look()
    }
}
