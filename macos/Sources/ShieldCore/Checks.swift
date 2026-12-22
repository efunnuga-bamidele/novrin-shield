import Foundation

public enum Status: String, Sendable, CaseIterable { case ok, attention, unknown }

/// The security score. Each check reads a fact macOS shows without an administrator's password. A fact macOS hides is
/// "unknown" and keeps its points, as in the Android check-up. The weights add up to 100.
public struct Check: Identifiable, Sendable {
    public enum ID: String, CaseIterable, Sendable { case filevault, firewall, stealth, sip, gatekeeper, updates, dns, remote, screenlock }
    public let id: ID, weight: Int, title: String, why: String, settings: URL

    private init(_ id: ID, _ weight: Int, _ title: String, _ why: String, _ pane: String) {
        self.id = id; self.weight = weight; self.title = title; self.why = why; settings = URL(string: "x-apple.systempreferences:com.apple." + pane)!
    }
    public static let all: [Check] = [
        Check(.filevault, 20, "FileVault disk encryption", "Encrypts everything on the disk, so a lost or stolen Mac keeps your files private.", "settings.PrivacySecurity.extension?FileVault"),
        Check(.firewall, 15, "Firewall", "Blocks incoming connections to apps you have not allowed.", "Network-Settings.extension?Firewall"),
        Check(.stealth, 5, "Stealth mode", "Your Mac does not answer pings or probes from the network.", "Network-Settings.extension?Firewall"),
        Check(.sip, 15, "System Integrity Protection", "Stops anything, even with an administrator password, from changing macOS itself.", "settings.PrivacySecurity.extension"),
        Check(.gatekeeper, 10, "Gatekeeper", "Checks apps you open come from the App Store or an identified developer.", "settings.PrivacySecurity.extension"),
        Check(.updates, 10, "Automatic security updates", "Security responses and system data files install on their own, closing known holes.", "Software-Update-Settings.extension"),
        Check(.dns, 10, "Encrypted DNS", "The names of the sites you visit go to Quad9 encrypted, not in the clear.", "Profiles-Settings.extension"),
        Check(.remote, 5, "Remote Login and Screen Sharing off", "Nobody on the network can log in to or watch this Mac.", "Sharing-Settings.extension"),
        Check(.screenlock, 10, "Password after sleep", "The screen asks for your password within 5 minutes of locking or sleeping.", "Lock-Screen-Settings.extension"),
    ]
    public static func named(_ id: ID) -> Check { all.first { $0.id == id }! }
}
public typealias Findings = [Check.ID: Status]

public struct Score: Equatable, Sendable {
    public enum Band: Sendable { case good, fair, attention }
    /// Nil when nothing could be read.
    public let value: Int?, attention: Int, unknown: Int

    public init(_ findings: Findings) {
        func count(_ s: Status) -> Int { Check.all.filter { findings[$0.id, default: .unknown] == s }.count }
        attention = count(.attention); unknown = count(.unknown)
        value = unknown == Check.all.count ? nil : 100 - Check.all.filter { findings[$0.id] == .attention }.map(\.weight).reduce(0, +)
    }
    public var band: Band? { value.map(Self.band) }
    public static func band(_ value: Int) -> Band { value >= 80 ? .good : value >= 50 ? .fair : .attention }
    public var grade: String { switch band { case nil: "Not known"; case .good: "Good"; case .fair: "Fair"; case .attention: "Needs work" } }
    public var attentionLine: String { attention == 0 ? "Nothing needs attention" : "\(attention) need\(attention == 1 ? "s" : "") attention" }
}

// MARK: Reading them

public enum Facts {
    static let firewall = "/usr/libexec/ApplicationFirewall/socketfilterfw"
    static func source(_ id: Check.ID) -> Line? {
        switch id {
        case .filevault: Line("/usr/bin/fdesetup", ["status"])
        case .firewall: Line(firewall, ["--getglobalstate"])
        case .stealth: Line(firewall, ["--getstealthmode"])
        case .sip: Line("/usr/bin/csrutil", ["status"])
        case .gatekeeper: Line("/usr/sbin/spctl", ["--status"])
        case .updates: Line("/usr/bin/defaults", ["read", "/Library/Preferences/com.apple.SoftwareUpdate"])
        case .dns: Line("/usr/sbin/system_profiler", ["SPConfigurationProfileDataType"])
        case .screenlock: Line("/usr/sbin/sysadminctl", ["-screenLock", "status"])
        case .remote: nil
        }
    }

    /// One command's answer. Anything unexpected is unknown.
    static func parse(_ id: Check.ID, _ text: String) -> Status {
        func pick(on: [String], off: [String]) -> Status { on.contains(where: text.contains) ? .ok : off.contains(where: text.contains) ? .attention : .unknown }
        switch id {
        case .filevault: return pick(on: ["FileVault is On"], off: ["FileVault is Off"])
        case .firewall: return pick(on: ["(State = 1)", "(State = 2)", "Firewall is enabled"], off: ["(State = 0)", "Firewall is disabled"])
        case .stealth:
            let text = text.lowercased()
            return text.contains("stealth mode is on") ? .ok : text.contains("stealth mode is off") ? .attention : .unknown
        case .sip: return pick(on: ["status: enabled."], off: ["status: disabled.", "Custom Configuration"])
        case .gatekeeper: return pick(on: ["assessments enabled"], off: ["assessments disabled"])
        case .updates:
            // Security responses and system data files. A missing key is macOS's default, which is on.
            guard text.contains(where: { $0 == "{" || $0 == "=" }) else { return .unknown }
            func isOn(_ key: String) -> Bool { text.firstMatch(of: try! Regex("\\b\(key) = (\\d);", as: (Substring, Substring).self)).map { $0.1 == "1" } ?? true }
            return isOn("CriticalUpdateInstall") && isOn("ConfigDataInstall") ? .ok : .attention
        case .dns:
            // Any profile with a DNS part. An empty answer after a clean exit means there are no profiles.
            guard text.contains("Profiles") || text.split(separator: "\n", omittingEmptySubsequences: false).contains(where: { $0.allSatisfy(\.isWhitespace) }) else { return .unknown }
            return text.contains("com.apple.dnsSettings.managed") ? .ok : .attention
        case .screenlock:
            if text.contains("screenLock is off") { return .attention }
            if text.contains("screenLock delay is immediate") { return .ok }
            guard let m = text.firstMatch(of: /screenLock delay is (\d+) seconds/), let seconds = Int(m.1) else { return .unknown }
            return seconds <= 300 ? .ok : .attention
        case .remote: return .unknown
        }
    }
    /// Remote Login (22) and Screen Sharing (5900): attention when either answers.
    static func remote(_ ssh: Bool?, _ screen: Bool?) -> Status { ssh == true || screen == true ? .attention : ssh == false && screen == false ? .ok : .unknown }

    /// Whether something accepts connections on this Mac's port; nil when that cannot be told.
    public static func isListening(_ port: UInt16) -> Bool? {
        let s = socket(AF_INET, SOCK_STREAM, 0)
        guard s >= 0 else { return nil }
        defer { close(s) }
        _ = fcntl(s, F_SETFL, O_NONBLOCK)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); address.sin_family = sa_family_t(AF_INET); address.sin_port = port.bigEndian
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        let began = withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        if began == 0 { return true }
        guard errno == EINPROGRESS else { return errno == ECONNREFUSED ? false : nil }
        var wait = pollfd(fd: s, events: Int16(POLLOUT), revents: 0)
        guard poll(&wait, 1, 1500) == 1 else { return nil }
        var problem: Int32 = 0, size = socklen_t(MemoryLayout<Int32>.size)
        guard getsockopt(s, SOL_SOCKET, SO_ERROR, &problem, &size) == 0 else { return nil }
        return problem == 0 ? true : problem == ECONNREFUSED ? false : nil
    }

    /// All nine, at the same time.
    public static func read(run: @escaping @Sendable (Line) async -> Answer = { await Command.run($0, seconds: 10) },
                            port: @escaping @Sendable (UInt16) -> Bool? = isListening) async -> Findings {
        await withTaskGroup(of: (Check.ID, Status).self) { group in
            for id in Check.ID.allCases {
                group.addTask {
                    guard let line = source(id) else { return (id, remote(port(22), port(5900))) }
                    let answer = await run(line)
                    return (id, answer.code == 0 ? parse(id, answer.out) : .unknown)
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
    }
}

// MARK: The six areas on the first page

public struct Area: Identifiable, Sendable, Equatable {
    public let id: String, name: String, checks: [Check.ID]
    public static let all = [
        Area(id: "firewall", name: "Firewall", checks: [.firewall, .stealth]), Area(id: "disk", name: "Disk encryption", checks: [.filevault]),
        Area(id: "dns", name: "DNS", checks: [.dns]), Area(id: "updates", name: "Updates", checks: [.updates]),
        Area(id: "hardening", name: "Hardening", checks: [.sip, .gatekeeper]), Area(id: "sharing", name: "Sharing and lock", checks: [.remote, .screenlock]),
    ]
    /// Attention comes first, then what could not be checked.
    public func result(_ findings: Findings) -> (status: Status, line: String) {
        let all = checks.map { findings[$0, default: .unknown] }, bad = all.filter { $0 == .attention }.count
        if bad > 0 { return (.attention, bad == 1 ? "1 needs attention" : "\(bad) need attention") }
        if all.contains(.unknown) { return (.unknown, "Couldn't be checked") }
        return (.ok, all.count == 1 ? "On" : "All on")
    }
}

/// Where the check-up is. The results are shown area by area, so they can be followed.
public enum Phase: Equatable, Sendable {
    case checking, showing(Int), done
    public var active: Int? { switch self { case .checking: 0; case .showing(let n): n; case .done: nil } }
    public var progress: Double { active.map { (Double($0) + 0.5) / Double(Area.all.count) } ?? 1 }
    public var next: Phase { switch self { case .checking: .showing(0); case .showing(let n): n + 1 < Area.all.count ? .showing(n + 1) : .done; case .done: .done } }
}

/// Where the six tiles are, as on Linux: while checking, a 3 × 3 grid in which the active tile takes 2 × 2 and moves
/// clockwise; afterwards two rows of three under the summary.
public enum TileLayout {
    public static let gutter = 24.0, gap = 16.0, summary = 136.0, bar = 150.0
    static func cells(active: Int) -> [(row: Int, column: Int, span: Int)] {
        let corners = [(0, 0), (1, 0), (1, 1), (0, 1), (0, 0), (1, 0)], (c0, r0) = corners[active]
        var free = (0..<9).map { ($0 / 3, $0 % 3) }.filter { !(r0...r0 + 1).contains($0.0) || !(c0...c0 + 1).contains($0.1) }
        return (0..<6).map { i in if i == active { return (r0, c0, 2) }; let f = free.removeFirst(); return (f.0, f.1, 1) }
    }
    public static func tile(_ i: Int, _ phase: Phase, in size: CGSize) -> CGRect {
        let across = size.width - 2 * gutter, down = size.height - bar - gutter, wide = (across - 2 * gap) / 3
        if let active = phase.active {
            let cell = cells(active: active)[i], high = (down - 2 * gap) / 3, span = Double(cell.span)
            return CGRect(x: gutter + Double(cell.column) * (wide + gap), y: gutter + Double(cell.row) * (high + gap), width: span * wide + (span - 1) * gap, height: span * high + (span - 1) * gap)
        }
        let top = gutter + summary + gap, high = (down - (top - gutter) - gap) / 2
        return CGRect(x: gutter + Double(i % 3) * (wide + gap), y: top + Double(i / 3) * (high + gap), width: wide, height: high)
    }
}
