import CoreServices
import Foundation

/// Watches a folder and hands over each new or changed file once it has been left alone for a while.
@MainActor public final class FolderWatch {
    /// A file as it was: the same again means nothing new to scan.
    struct Shape: Equatable { let inode: UInt64, size: Int64, seconds: Int, nanoseconds: Int }
    private let folder: String, settle: Duration, found: (String) -> Void
    private var stream: FSEventStreamRef?, waiting: [String: Task<Void, Never>] = [:], known: [String: Shape] = [:]

    /// Downloads still under way (Chrome, Safari, Firefox) and hidden files are left alone.
    public nonisolated static func isIgnored(_ name: String) -> Bool { name.isEmpty || name.hasPrefix(".") || ["crdownload", "download", "part", "partial", "tmp"].contains((name as NSString).pathExtension.lowercased()) }

    /// Nil when the folder cannot be watched.
    public init?(_ folder: String, settle: Duration = .seconds(2), found: @escaping (String) -> Void) {
        guard let real = Disk.realPath(folder) else { return nil }
        self.folder = real; self.settle = settle; self.found = found
        final class Weak { weak var it: FolderWatch? }
        let me = Weak()
        me.it = self
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(me).toOpaque(), retain: { UnsafeRawPointer(Unmanaged<AnyObject>.fromOpaque($0!).retain().toOpaque()) }, release: { Unmanaged<AnyObject>.fromOpaque($0!).release() }, copyDescription: nil)
        let heard: FSEventStreamCallback = { _, info, _, paths, _, _ in
            guard let info, let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] else { return }
            let me = Unmanaged<Weak>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { for path in paths { me.it?.saw(path) } }
        }
        stream = FSEventStreamCreate(nil, heard, &context, [real] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer))
        guard let stream else { return nil }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else { stop(); return nil }
    }
    public func stop() {
        if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream) }
        stream = nil
        waiting.values.forEach { $0.cancel() }; waiting = [:]
    }
    /// This file, as it is now, was dealt with: put back from quarantine, for one.
    public func know(_ path: String) { if let real = Disk.realPath(path) { known[real] = Self.shape(real) } }

    private static func shape(_ path: String) -> Shape? {
        Disk.info(path).flatMap { $0.st_mode & S_IFMT == S_IFREG ? Shape(inode: UInt64($0.st_ino), size: Int64($0.st_size), seconds: $0.st_mtimespec.tv_sec, nanoseconds: $0.st_mtimespec.tv_nsec) : nil }
    }
    private func saw(_ path: String) {
        let place = path as NSString
        guard stream != nil, place.deletingLastPathComponent == folder, !Self.isIgnored(place.lastPathComponent), waiting[path] == nil else { return }
        waiting[path] = Task { [weak self, settle] in
            var last: Shape?
            while (try? await Task.sleep(for: settle)) != nil {
                guard let now = Self.shape(path) else { break }
                if now == last { self?.settled(path, now); break }
                last = now
            }
            if !Task.isCancelled { self?.waiting[path] = nil }
        }
    }
    private func settled(_ path: String, _ now: Shape) {
        guard stream != nil, known[path] != now else { return }
        known[path] = now
        found(path)
    }
}
