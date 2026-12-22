import CryptoKit
import Foundation
import NovrinKit

/// Dates as earlier versions wrote them: 2026-12-21T22:00:57.247Z
enum Stamp {
    private static let style = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    static func text(_ date: Date = Date()) -> String { date.formatted(style) }
    static func date(_ text: String) -> Date? { (try? style.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) }
}

/// A regular file as it was: the same again means it has not changed.
struct FileShape: Equatable {
    let inode: UInt64, size: Int64, seconds: Int, nanoseconds: Int
    init?(_ path: String) {
        guard let s = Disk.info(path), s.st_mode & S_IFMT == S_IFREG else { return nil }
        inode = UInt64(s.st_ino); size = Int64(s.st_size); seconds = s.st_mtimespec.tv_sec; nanoseconds = s.st_mtimespec.tv_nsec
    }
}

enum Disk {
    static func realPath(_ path: String) -> String? { realpath(path, nil).map { defer { free($0) }; return String(cString: $0) } }
    static func info(_ path: String) -> stat? { var s = stat(); return lstat(path, &s) == 0 ? s : nil }
    static func problem(_ code: Int32 = errno) -> Refusal { Refusal(String(cString: strerror(code)) + ".") }

    /// A rename, or a copy and a removal onto another disk. The copy keeps everything macOS stores with the file.
    static func move(_ from: String, _ to: String) throws {
        if rename(from, to) == 0 { return }
        guard errno == EXDEV else { throw problem() }
        try copy(from, to)
        guard unlink(from) == 0 else { let code = errno; unlink(to); throw problem(code) }
    }
    /// Never replaces what is already there: a link fails if it is, and so does the copy where links are not possible.
    static func moveWithoutReplacing(_ from: String, _ to: String, link: (String, String) -> Int32 = { Darwin.link($0, $1) }) throws {
        func isThere() -> Refusal { Refusal("“\(to)” already exists. Move it away first.") }
        if link(from, to) != 0 {
            if errno == EEXIST { throw isThere() }
            do { try copy(from, to) } catch { if info(to) != nil, (error as? Refusal) == problem(EEXIST) { throw isThere() }; throw error }
        }
        guard unlink(from) == 0 else { let code = errno; unlink(to); throw problem(code) }
    }
    private static func copy(_ from: String, _ to: String) throws {
        guard copyfile(from, to, nil, copyfile_flags_t(COPYFILE_ALL | COPYFILE_EXCL | COPYFILE_NOFOLLOW)) == 0 else {
            let code = errno
            if code != EEXIST { unlink(to) }
            throw problem(code)
        }
    }
    static func sha256(_ path: String) throws -> String {
        let file = try FileHandle(forReadingFrom: URL(filePath: path))
        defer { try? file.close() }
        var hash = SHA256()
        while let part = try file.read(upToCount: 1 << 20), !part.isEmpty { hash.update(data: part) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Harmful files, kept in a folder only this user can open, with no permission to read or run them. The same folder and
/// records as before version 1.4.
public struct Quarantine: Sendable {
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id, path, threat, date: String
        let mode: Int?
        public var when: Date? { Stamp.date(date) }
        public var name: String { (path as NSString).lastPathComponent }
    }
    public let folder: AppFolder
    public init(folder: AppFolder) { self.folder = folder }
    var path: String { Disk.realPath(folder.url.path) ?? folder.url.path }

    private func file(_ id: String, _ kind: String) throws -> String {
        guard id.wholeMatch(of: /[0-9]{14}-[0-9a-f]{8}/) != nil else { throw Refusal("That file is not in quarantine.") }
        return folder.file("\(id).\(kind)").path
    }

    /// Moves a regular file in; a link is refused.
    func add(_ path: String, threat: String) throws -> String {
        guard let info = Disk.info(path), info.st_mode & S_IFMT == S_IFREG else { throw Refusal("“\(path)” is not a regular file.") }
        try folder.create()
        chmod(folder.url.path, 0o700)
        let now = Stamp.text(), id = "\(now.filter(\.isNumber).prefix(14))-" + String(format: "%08x", UInt32.random(in: 0...UInt32.max))
        let kept = try file(id, "quarantined")
        // The record first, so a crash never leaves a file nobody knows about
        try folder.write(try JSONEncoder().encode(Entry(id: id, path: path, threat: threat, date: now, mode: Int(info.st_mode & 0o777))), to: "\(id).json")
        do { try Disk.move(path, kept) } catch { try? FileManager.default.removeItem(at: folder.file("\(id).json")); throw error }
        chmod(kept, 0)
        return id
    }
    /// A damaged record is left out.
    public func list() -> [Entry] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.url.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted().compactMap { name in
            guard let data = try? Data(contentsOf: folder.file(name)), let entry = try? JSONDecoder().decode(Entry.self, from: data), name == entry.id + ".json", (try? file(entry.id, "json")) != nil else { return nil }
            return entry
        }
    }
    private func entry(_ id: String) throws -> Entry {
        guard let entry = list().first(where: { $0.id == id }) else { throw Refusal("That file is not in quarantine.") }
        return entry
    }
    /// Puts it back where it was and returns that place.
    @discardableResult public func restore(_ id: String) throws -> String {
        let entry = try entry(id), kept = try file(id, "quarantined")
        guard entry.path.hasPrefix("/") else { throw Refusal("Where this file came from is not known.") }
        guard Disk.info(entry.path) == nil else { throw Refusal("“\(entry.path)” already exists. Move it away first.") }
        try FileManager.default.createDirectory(atPath: (entry.path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        guard chmod(kept, mode_t(entry.mode.flatMap { $0 & 0o777 == 0 ? nil : $0 & 0o777 } ?? 0o600)) == 0 else { throw Disk.problem() }
        do { try Disk.moveWithoutReplacing(kept, entry.path) } catch { chmod(kept, 0); throw error }
        try FileManager.default.removeItem(at: folder.file("\(id).json"))
        return entry.path
    }
    public func delete(_ id: String) throws {
        let kept = try file(try entry(id).id, "quarantined")
        guard unlink(kept) == 0 || errno == ENOENT else { throw Disk.problem() }
        try FileManager.default.removeItem(at: folder.file("\(id).json"))
    }
}

/// Files put back from quarantine: they are not reported again while neither their place nor their content changes.
public struct AllowList: Sendable {
    struct Entry: Codable { let path, sha256, date: String }
    let folder: AppFolder
    static let file = "allowlist.json"
    public init(folder: AppFolder) { self.folder = folder }

    func entries() -> [Entry] { (try? Data(contentsOf: folder.file(Self.file))).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? [] }
    public func add(_ path: String) throws {
        guard let real = Disk.realPath(path) else { throw Disk.problem() }
        let entry = Entry(path: real, sha256: try Disk.sha256(real), date: Stamp.text())
        try JSONStore<[Entry]>(folder: folder, name: Self.file).save(entries().filter { $0.path != real } + [entry])
    }
    func permits(_ path: String) -> Bool {
        guard let real = Disk.realPath(path), let entry = entries().first(where: { $0.path == real }) else { return false }
        return (try? Disk.sha256(real)) == entry.sha256
    }
}
