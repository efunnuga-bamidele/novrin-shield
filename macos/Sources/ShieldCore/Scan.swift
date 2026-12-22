import Foundation
import NovrinKit

/// What ClamAV's `clamscan` and `freshclam` are asked, and what they answer.
public enum ClamAV {
    public static let folders = ["/opt/homebrew/bin", "/usr/local/bin"]
    public static func tool(_ name: String, in folders: [String] = folders) -> String? { folders.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) } }

    struct Output: Equatable { var threats: [ScanResult.Threat] = [], unread = 0, scanned: Int? }
    /// `PATH: THREAT FOUND` for each threat, `PATH: REASON ERROR` for what could not be read, then a summary.
    static func parse(_ text: String) -> Output {
        var output = Output()
        for line in text.split(separator: "\n") {
            if line.hasSuffix(" FOUND") {
                let said = line.dropLast(6)
                guard let colon = said.range(of: ": ", options: .backwards) else { continue }
                let threat = said[colon.upperBound...]
                if !threat.isEmpty, !threat.contains(where: \.isWhitespace) { output.threats.append(.init(path: String(said[..<colon.lowerBound]), threat: String(threat))) }
            } else if line.hasSuffix(" ERROR"), line.dropLast(6).contains(": ") { output.unread += 1 }
            else if let count = line.prefixMatch(of: /Scanned files: (\d+)/) { output.scanned = Int(count.1) }
        }
        return output
    }

    /// ClamAV reads the folders to leave out as patterns.
    private static func literal(_ path: String) -> String { path.map { #"\.[]{}()*+?^$|"#.contains($0) ? "\\\($0)" : String($0) }.joined() }
    /// At the lowest priority for the processor and the disk, with the app's own definitions.
    static func scan(_ clamscan: String, database: String, leavingOut: [String], targets: [String]) -> Line {
        Line("/usr/bin/nice", ["-n", "19", "/usr/sbin/taskpolicy", "-b", clamscan, "--recursive", "--infected", "--stdout", "--database=\(database)"]
            + leavingOut.map { "--exclude-dir=^\(literal($0))(/|$)" } + ["--"] + targets)
    }

    public static func hasDefinitions(_ database: URL) -> Bool { definitions(database).isEmpty == false }
    private static func definitions(_ database: URL) -> [Date] {
        ["main.cvd", "main.cld", "daily.cvd", "daily.cld"].compactMap { try? FileManager.default.attributesOfItem(atPath: database.appending(path: $0).path)[.modificationDate] as? Date }
    }
    public static func definitionsDate(_ database: URL) -> Date? { definitions(database).max() }

    static func config(_ database: String) -> String { "# Written by Novrin Shield for Mac\nDatabaseDirectory \(database)\nDatabaseMirror database.clamav.net\nNotifyClamd no\n" }
    /// Writes freshclam's own small configuration first. Homebrew's files are never changed.
    public static func update(_ freshclam: String, database: AppFolder) throws -> Line {
        try database.write(Data(config(database.url.path).utf8), to: "freshclam.conf")
        return Line(freshclam, ["--config-file=\(database.file("freshclam.conf").path)", "--datadir=\(database.url.path)", "--stdout"])
    }
    /// Its words go through a file, so quitting the app does not break off an installation.
    public static func install(_ brew: String, log: URL) -> Line {
        Line("/bin/sh", ["-c", #""$1" install clamav > "$2" 2>&1; code=$?; cat "$2"; exit $code"#, "sh", brew, log.path])
    }
}

public struct ScanResult: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case quick, full, watch }
    public enum Outcome: String, Codable, Sendable { case clean, infected, incomplete, error }
    public struct Threat: Codable, Equatable, Hashable, Sendable {
        public let path, threat: String
        /// Its number in quarantine, once it is there.
        public var id: String?
        public init(path: String, threat: String, id: String? = nil) { self.path = path; self.threat = threat; self.id = id }
    }
    public var time: String, kind: Kind, result: Outcome, scanned: Int?
    public var infected = 0, moved: [Threat] = [], notMoved: [Threat] = [], allowed: [Threat] = [], errors = 0
    /// Reported, but not found again under the name the scanner gave: that name may be another file's.
    public var unclear = 0
    public var when: Date? { Stamp.date(time) }

    /// Version 1.3 left some of these out when a scan had failed.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = try c.decode(String.self, forKey: .time); kind = try c.decode(Kind.self, forKey: .kind); result = try c.decode(Outcome.self, forKey: .result)
        scanned = try? c.decode(Int.self, forKey: .scanned)
        unclear = (try? c.decode(Int.self, forKey: .unclear)) ?? 0; infected = (try? c.decode(Int.self, forKey: .infected)) ?? 0; errors = (try? c.decode(Int.self, forKey: .errors)) ?? 0
        moved = (try? c.decode([Threat].self, forKey: .moved)) ?? []; notMoved = (try? c.decode([Threat].self, forKey: .notMoved)) ?? []; allowed = (try? c.decode([Threat].self, forKey: .allowed)) ?? []
    }

    public init(kind: Kind, result: Outcome, scanned: Int? = nil) { time = Stamp.text(); self.kind = kind; self.result = result; self.scanned = scanned }
}

/// Scans the targets, and moves what is harmful in them to quarantine.
public struct Scan: Sendable {
    let kind: ScanResult.Kind, targets: [String], clamscan: String, database: URL, quarantine: Quarantine, allowed: AllowList
    public init(kind: ScanResult.Kind, targets: [String], clamscan: String, database: URL, quarantine: Quarantine, allowed: AllowList) {
        self.kind = kind; self.targets = targets; self.clamscan = clamscan; self.database = database; self.quarantine = quarantine; self.allowed = allowed
    }
    public static func quickTargets(_ home: String) -> [String] {
        ["Downloads", "Desktop", "Documents", "Library/LaunchAgents"].map { "\(home)/\($0)" }.filter { FileManager.default.fileExists(atPath: $0) }
    }
    static func isInside(_ file: String, _ targets: [String]) -> Bool { targets.contains { file == $0 || file.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") } }

    public func run(_ run: (Line) async -> Answer) async -> (result: ScanResult, log: String) {
        let real = targets.compactMap(Disk.realPath)
        // Nothing is there any more
        if real.isEmpty { return (ScanResult(kind: kind, result: .clean, scanned: 0), "") }
        let database = Disk.realPath(database.path) ?? database.path
        let answer = await run(ClamAV.scan(clamscan, database: database, leavingOut: [quarantine.path, database], targets: real)), output = ClamAV.parse(answer.out)
        let permitted = output.threats.filter { allowed.permits($0.path) }, threats = output.threats.filter { !permitted.contains($0) }
        // 0: clean. 1: something found. Anything else: some files, or all of them, could not be read.
        let isClean = answer.code == 0 || answer.code == 1 && !permitted.isEmpty
        var result = ScanResult(kind: kind, result: !threats.isEmpty ? .infected : isClean ? .clean : output.scanned ?? 0 > 0 ? .incomplete : .error, scanned: output.scanned)
        result.allowed = permitted; result.errors = output.unread
        let (confirmed, unchecked) = await confirm(threats, real, database, run)
        for var threat in threats {
            guard confirmed[threat.path] != nil || unchecked.contains(threat.path) else { result.unclear += 1; continue }
            result.infected += 1
            if let shape = confirmed[threat.path], FileShape(threat.path) == shape, let id = try? quarantine.add(threat.path, threat: threat.threat) {
                threat.id = id; result.moved.append(threat)
            } else { result.notMoved.append(threat) }
        }
        return (result, answer.out)
    }

    /// The files that may be moved. A name with a line break in it can make the scanner's words point at another file, and
    /// a file can change during a long scan, so each is scanned again under its own name first. Only regular files that
    /// really are inside the targets. `unchecked`: the second look did not reach its end.
    private func confirm(_ threats: [ScanResult.Threat], _ real: [String], _ database: String, _ run: (Line) async -> Answer) async -> (confirmed: [String: FileShape], unchecked: Set<String>) {
        var shapes: [String: FileShape] = [:], confirmed: [String: FileShape] = [:], unchecked: Set<String> = []
        for path in threats.map(\.path) where Disk.realPath(path) == path && Self.isInside(path, real) { shapes[path] = FileShape(path) }
        let paths = shapes.keys.sorted()
        for start in stride(from: 0, to: paths.count, by: 200) {
            let some = Array(paths[start..<min(start + 200, paths.count)]), answer = await run(ClamAV.scan(clamscan, database: database, leavingOut: [], targets: some))
            if answer.code != 0, answer.code != 1 { unchecked.formUnion(some) }
            for threat in ClamAV.parse(answer.out).threats { if let shape = shapes[threat.path] { confirmed[threat.path] = shape } }
        }
        return (confirmed, unchecked)
    }
}
