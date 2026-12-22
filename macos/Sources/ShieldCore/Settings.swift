import Foundation
import NovrinKit

/// settings.json, the same file as before version 1.4. A value that makes no sense becomes its default.
public struct Settings: Equatable, Sendable, Codable {
    public var watchDownloads = false, dnsProtocol = MacOS.DNSProtocol.https, lastScan: ScanResult?
    public init() {}

    enum CodingKeys: CodingKey { case watchDownloads, dnsProtocol, lastScan }
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let v = try? c.decode(Bool.self, forKey: .watchDownloads) { watchDownloads = v }
        if let v = try? c.decode(MacOS.DNSProtocol.self, forKey: .dnsProtocol) { dnsProtocol = v }
        lastScan = try? c.decode(ScanResult.self, forKey: .lastScan)
    }
    static let file = "settings.json"
    public static func load(_ folder: AppFolder) -> Settings { (try? Data(contentsOf: folder.file(file))).flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings() }
    public func save(_ folder: AppFolder) throws { try JSONStore<Settings>(folder: folder, name: Self.file).save(self) }
}

/// What the app says about a scan.
public enum Words {
    public static func finished(_ r: ScanResult, stopped: Bool) -> String {
        guard r.unclear > 0 else { return found(r, stopped) }
        return (r.infected > 0 ? found(r, stopped) + " " : "") + "The scanner reported something harmful that could not be found again under its name. Scan again and look under Details."
    }
    private static func found(_ r: ScanResult, _ stopped: Bool) -> String {
        let n = r.moved.count, left = r.infected - n
        if n > 0 { return "Found \(r.infected) harmful file\(r.infected == 1 ? "" : "s") and moved \(left > 0 ? "\(n)" : n == 1 ? "it" : "them") to quarantine." + (left > 0 ? " \(left) could not be moved." : "") }
        if r.infected > 0, stopped { return "The scan was stopped before \(r.infected) harmful file\(r.infected == 1 ? "" : "s") could be moved. Scan again to move \(r.infected == 1 ? "it" : "them")." }
        if r.infected > 0 { return "Found \(r.infected) harmful file\(r.infected == 1 ? "" : "s") that could not be moved." }
        if stopped { return "Scan stopped." }
        switch r.result {
        case .clean: return "Scan finished. Nothing harmful found."
        case .incomplete: return "Scan finished. Some files could not be read."
        default: return "The scan could not finish."
        }
    }
    public static func last(_ r: ScanResult?) -> String {
        guard let r else { return "No scan yet." }
        let came = switch r.result {
        case .clean: "nothing harmful found"
        case .infected where r.infected == 0: "something harmful was reported, but not found again"
        case .infected: "\(r.infected) harmful file\(r.infected == 1 ? "" : "s") found"
        case .incomplete: "some files could not be read"
        case .error: "the scan could not finish"
        }
        return "Last scan \(date(r.when)): \(came)"
    }
    public static func date(_ d: Date?) -> String { d?.formatted(date: .abbreviated, time: .shortened) ?? "at an unknown time" }
    public static func elapsed(_ seconds: Int) -> String { seconds < 60 ? "\(max(0, seconds)) s" : "\(seconds / 60) min \(seconds % 60) s" }
}
