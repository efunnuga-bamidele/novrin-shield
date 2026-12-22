#if DEBUG
import AppKit
import ShieldCore

/// Lets a script drive a test copy: it reads commands from the named pipe `drive` in the support folder and writes what it sees to `state.json` there.
@MainActor final class Driver {
    private let app: AppHost, folder: String
    private let source: any DispatchSourceRead

    init?(_ app: AppHost, _ folder: String) {
        self.app = app; self.folder = folder
        let file = open(folder + "/drive", O_RDWR | O_NONBLOCK | O_CLOEXEC)
        var info = stat()
        guard file >= 0, fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFIFO else { if file >= 0 { close(file) }; return nil }
        source = DispatchSource.makeReadSource(fileDescriptor: file, queue: .main)
        source.setEventHandler { [weak self] in
            var bytes = [UInt8](repeating: 0, count: 4096)
            let count = read(file, &bytes, bytes.count)
            guard count > 0 else { return }
            let lines = String(decoding: bytes[..<count], as: UTF8.self).split(separator: "\n").map(String.init)
            MainActor.assumeIsolated { for line in lines { self?.run(line) } }
        }
        source.resume()
        write()
    }
    private func run(_ line: String) {
        let words = line.split(separator: " ", maxSplits: 1).map(String.init), rest = words.count > 1 ? words[1] : "", m = app.model!
        func later(_ work: @escaping @MainActor () async -> Void) { Task { await work(); write() } }
        switch words.first {
        case "go": m.page = .init(rawValue: rest) ?? .home
        case "check": later { await m.check() }
        case "skip": m.skip()
        case "detail": m.detail = Area.all.first { $0.id == rest }
        case "scan": later { await m.scan(rest == "full" ? .full : .quick) }
        case "stop": m.stopScan()
        case "update": later { await m.updateDefinitions() }
        case "install": later { await m.installScanner() }
        case "back": if let e = m.quarantined.first { later { await m.putBack(e) } }
        case "delete": if let e = m.quarantined.first { later { await m.delete(e) } }
        case "weekly": later { await m.setWeekly(rest == "on") }
        case "watch": later { await m.setWatching(rest == "on") }
        case "firewall": later { await m.setFirewall(.firewall, rest == "on") }
        case "dns": later { await m.installDNS() }
        case "login": m.setOpenAtLogin(rest == "on")
        case "popover": app.menuBar?.toggle()
        case "show": app.show()
        case "draw": // also while the display sleeps
            let view = rest.hasPrefix("popover") ? app.menuBar?.popoverView : app.window?.contentView
            if let view, let to = rest.split(separator: " ").last, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) { view.cacheDisplay(in: view.bounds, to: image); try? image.representation(using: .png, properties: [:])?.write(to: URL(filePath: String(to))) }
        case "close": app.window?.performClose(nil)
        case "size": let n = rest.split(separator: " ").compactMap { Double($0) }; if n.count == 2 { app.window?.setContentSize(NSSize(width: n[0], height: n[1])) }
        case "answer": app.window?.attachedSheet.map { app.window?.endSheet($0, returnCode: rest == "yes" ? .alertFirstButtonReturn : .alertSecondButtonReturn) }
        case "quit": app.quit()
        case "command-q": RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { NSApp.mainMenu?.items.first?.submenu?.items.last.map { _ = NSApp.sendAction($0.action!, to: $0.target, from: $0) } } }
        default: break
        }
        later { try? await Task.sleep(for: .milliseconds(400)) }
    }
    private func write() {
        let m = app.model!
        let state: [String: Any] = ["window": app.window?.windowNumber ?? 0, "popover": app.menuBar?.popoverWindow ?? 0, "asking": app.window?.attachedSheet != nil, "seen": m.isSeen, "page": m.page.rawValue, "phase": "\(m.phase)", "score": m.score.value ?? -1,
            "scanning": m.scanning.map { "\($0.kind)" } ?? "", "busy": "\(String(describing: m.busy))", "note": m.note?.text ?? "", "tip": app.menuBar?.tip ?? "", "last": Words.last(m.settings.lastScan), "quarantine": m.quarantined.map(\.path), "weekly": m.isWeekly, "watch": m.settings.watchDownloads,
            "login": m.opensAtLogin, "menu": app.menuBar?.menu().items.filter { !$0.isSeparatorItem }.map { "\($0.title)\($0.isEnabled ? "" : " (off)")" } ?? [], "dock": NSApp.activationPolicy() == .regular]
        try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]).write(to: URL(filePath: folder + "/state.json"), options: .atomic)
    }
}
#endif
