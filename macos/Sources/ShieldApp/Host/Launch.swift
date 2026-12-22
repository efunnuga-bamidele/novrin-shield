import AppKit
import NovrinKit
import ShieldCore
import UserNotifications

/// Where the app keeps its files, and what it changes the Mac with.
@MainActor struct Launch {
    static let show = Notification.Name("org.novrin.shield.show"), scan = Notification.Name("org.novrin.shield.scan")
    static let scanNow = "--quick-scan"
    let folder: AppFolder, mac: MacParts
    /// A test copy on a made-up home: it changes nothing on this Mac. Debug builds only.
    let isTrial: Bool
    let isScheduled = CommandLine.arguments.contains(MacOS.scheduled), scansNow = CommandLine.arguments.contains(scanNow)

    init(confirm: @escaping @MainActor @Sendable (String, String, String, Bool) async -> Bool) {
        let calm: @MainActor @Sendable () -> Double = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.6 }
        #if DEBUG
        // `build-app.sh` looks for this name: a release build has none of it. A debug build without it does not start.
        let home = ProcessInfo.processInfo.environment["NOVRIN_SHIELD_TRIAL_HOME"] ?? ""
        precondition(!home.isEmpty, "A debug build works only on a made-up home: set NOVRIN_SHIELD_TRIAL_HOME.")
        let stubs = home + "/stubs/", login = home + "/opens-at-login"
        folder = AppFolder(url: URL(filePath: home).appending(path: "Support")); isTrial = true
        @Sendable func write(_ line: String) {
            guard let log = FileHandle(forWritingAtPath: home + "/calls.log") else { return }
            _ = try? log.seekToEnd(); try? log.write(contentsOf: Data((line + "\n").utf8)); try? log.close()
        }
        // The facts are this Mac's own unless `facts/<id>` says otherwise. What changes something goes to a stand-in in `stubs`.
        let run: @Sendable (Line, Stopper) async -> Answer = { line, stopper in
            let name = (line.program as NSString).lastPathComponent
            guard !["nice", "sh"].contains(name), !line.program.hasPrefix(stubs) else { return await Command.run(line, stopper: stopper) }
            return await Command.run(Line(stubs + name, line.args), stopper: stopper)
        }
        mac = MacParts(findings: {
            var found = FileManager.default.fileExists(atPath: home + "/facts/only") ? [:] : await Facts.read()
            for id in Check.ID.allCases { if let said = try? String(contentsOfFile: "\(home)/facts/\(id.rawValue)", encoding: .utf8) { found[id] = Status(rawValue: said.trimmingCharacters(in: .whitespacesAndNewlines)) } }
            return found
        }, run: run, tool: { ClamAV.tool($0, in: [home + "/stubs"]) }, home: home, open: { write("open \($0)") }, allowNotices: { write("allow notices") }, notify: { write("notify \($0)") },
            setOpenAtLogin: { if $0 { FileManager.default.createFile(atPath: login, contents: nil) } else { try FileManager.default.removeItem(atPath: login) } },
            opensAtLogin: { FileManager.default.fileExists(atPath: login) }, confirm: confirm, step: calm)
        #else
        folder = AppFolder(app: "Novrin Shield"); isTrial = false
        mac = MacParts(open: { NSWorkspace.shared.open($0) }, allowNotices: { await Notices.allow() }, notify: { await Notices.show($0) },
                       setOpenAtLogin: { try LoginItem.set($0) }, opensAtLogin: { LoginItem.isOn }, confirm: confirm, step: calm)
        #endif
    }
}

/// What a scan found, as a notification. Clicking one opens the quarantine.
@MainActor final class Notices: NSObject, UNUserNotificationCenterDelegate {
    private let open: () -> Void
    init(open: @escaping () -> Void) { self.open = open; super.init(); UNUserNotificationCenter.current().delegate = self }
    @discardableResult static func allow() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true }
    static func show(_ text: String) async {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status != .denied else { return }
        let content = UNMutableNotificationContent()
        content.title = "Novrin Shield"; content.body = text; content.sound = .default
        if status == .notDetermined { guard await allow() else { return } }
        try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        Task { @MainActor in open() }
        done()
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([.banner, .list, .sound]) }
}

/// One copy of the app per folder. The lock goes when the process does, however it ends.
final class InstanceLock {
    private var file: Int32 = -1
    /// Nil when another copy has it.
    init?(_ folder: AppFolder) {
        try? folder.create()
        file = open(folder.file("instance.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        // A folder that cannot be written must not keep the app from opening.
        if file >= 0, flock(file, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK { close(file); return nil }
    }
    /// Lets the next copy in before this one is gone.
    func release() { if file >= 0 { close(file); file = -1 } }
}

/// Questions where Return and Escape are safe: with a dangerous button, both mean Cancel.
@MainActor enum Ask {
    static func confirm(_ message: String, _ detail: String, _ button: String, _ isDangerous: Bool, on window: NSWindow?) async -> Bool {
        guard let window else { return false }
        let (alert, no) = alert(message, detail, button, isDangerous)
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53, event.window === alert.window else { return event }
            no.performClick(nil)
            return nil
        }
        defer { if let escape { NSEvent.removeMonitor(escape) } }
        window.deminiaturize(nil)
        return await alert.beginSheetModal(for: window) == .alertFirstButtonReturn
    }
    static func alert(_ message: String, _ detail: String, _ button: String, _ isDangerous: Bool) -> (NSAlert, cancel: NSButton) {
        let alert = NSAlert()
        alert.messageText = message; alert.informativeText = detail
        let yes = alert.addButton(withTitle: button), no = alert.addButton(withTitle: "Cancel")
        if isDangerous { alert.alertStyle = .warning; yes.hasDestructiveAction = true; yes.keyEquivalent = ""; no.keyEquivalent = "\r" }
        // Otherwise ⌘Q, the Dock's Quit and logging out do nothing while the question is open.
        alert.window.preventsApplicationTerminationWhenModal = false
        return (alert, no)
    }
}
