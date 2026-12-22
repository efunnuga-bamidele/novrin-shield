import AppKit
import NovrinKit
import NovrinUI
import ShieldCore
import SwiftUI

/// Starts the app: it waits in the menu bar and opens as a window. With `--scheduled-scan`, as macOS starts it every
/// Monday, it scans without either and goes again.
@MainActor public enum Host {
    private static var app: AppHost?
    public static func run() {
        let host = AppHost(), launch = host.launch!
        guard let lock = InstanceLock(launch.folder) else {
            // Another copy is running: it does the scan or shows its window, and this one goes.
            DistributedNotificationCenter.default().postNotificationName(launch.isScheduled ? Launch.scan : Launch.show, object: launch.folder.url.path, userInfo: nil, deliverImmediately: true)
            return
        }
        host.lock = lock
        app = host // NSApplication does not keep its delegate
        NSApplication.shared.delegate = host
        NSApp.setActivationPolicy(launch.isScheduled ? .prohibited : .accessory)
        NSApplication.shared.run()
    }
}

@MainActor final class AppHost: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private(set) var launch: Launch!
    fileprivate var lock: InstanceLock?
    private(set) var model: ShieldModel!, window: NSWindow?, menuBar: MenuBar?
    private var notices: Notices?, isHandingOver = false
    #if DEBUG
    private var driver: Driver?
    #endif

    override init() {
        super.init()
        launch = Launch { [weak self] message, detail, button, isDangerous in
            self?.show() // a question needs somewhere to appear
            return await Ask.confirm(message, detail, button, isDangerous, on: self?.window)
        }
        model = ShieldModel(folder: launch.folder, mac: launch.mac, version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = DistributedNotificationCenter.default()
        center.addObserver(self, selector: #selector(showAgain), name: Launch.show, object: launch.folder.url.path, suspensionBehavior: .deliverImmediately)
        center.addObserver(self, selector: #selector(scanAsked), name: Launch.scan, object: launch.folder.url.path, suspensionBehavior: .deliverImmediately)
        if !launch.isTrial { notices = Notices { [weak self] in self?.model.page = .quarantine; self?.show() } }
        #if DEBUG
        driver = Driver(self, launch.folder.url.path)
        #endif
        if launch.isScheduled {
            Task { await model.scanQuietly(updateFirst: true); await model.told(within: 60); if !isHandingOver { quit() } }
            return
        }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.eventID == kAEOpenApplication && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        NSApp.mainMenu = MainMenu.make(app: "Novrin Shield", extra: [shieldMenu()])
        let menuBar = MenuBar(model, show: { [weak self] in self?.show() }, seen: { [weak self] in self?.look() }, quit: { [weak self] in self?.quit() })
        self.menuBar = menuBar
        model.changed = { [weak menuBar] in menuBar?.update() }
        Task { await model.check(isShown: !atLogin) }
        Task { await model.startWatching(); await model.prepareNotices() }
        if launch.scansNow { model.page = .scans; Task { await model.scan(.quick) } }
        Task { while (try? await Task.sleep(for: .seconds(1800), tolerance: .seconds(120))) != nil { await model.check(isShown: false) } }
        // Opened by a person: they see the window. At login it stays in the menu bar.
        if !atLogin { show() }
    }
    func applicationDidBecomeActive(_ notification: Notification) { if menuBar != nil { Task { await model.cameBack() } } }
    @objc private func showAgain() { show() }
    @objc private func scanAsked() { if !launch.isScheduled { Task { await model.scanQuietly(updateFirst: true) } } }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return false }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// What runs is ended first, so a file on its way to quarantine gets there. An installation of ClamAV goes on without the app.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        cancelQuestion()
        guard model.isWorking else { return .terminateNow }
        model.stopEverything()
        Task {
            while model.isWorking { try? await Task.sleep(for: .milliseconds(50)) }
            await model.told(within: 2)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
    func quit() {
        // Never from inside a task: the app would wait for work that cannot run until it returns.
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }
    private func cancelQuestion() { if let window, let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .alertSecondButtonReturn) } }

    /// Someone opened the app during the weekly scan, which macOS runs at the lowest priority. A copy at full speed takes
    /// over, and does the scan.
    private func handOver() {
        guard !isHandingOver else { return }
        isHandingOver = true
        model.stopEverything()
        Task {
            while model.isWorking { try? await Task.sleep(for: .milliseconds(50)) }
            lock?.release()
            let next = NSWorkspace.OpenConfiguration()
            next.createsNewApplicationInstance = true; next.arguments = [Launch.scanNow]
            if launch.isTrial { next.environment = ProcessInfo.processInfo.environment }
            _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: next)
            quit()
        }
    }

    // MARK: The window

    func show() {
        guard !launch.isScheduled else { return handOver() }
        menuBar?.close()
        NSApp.setActivationPolicy(.regular)
        let window = window ?? makeWindow()
        self.window = window; model.hasWindow = true
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        if !launch.isTrial { NSApp.activate() }
        look()
    }
    private func makeWindow() -> NSWindow {
        let window = AppWindow.make(title: "Novrin Shield", minimum: NSSize(width: 960, height: 640), content: RootView(model: model))
        if UserDefaults.standard.string(forKey: "NSWindow Frame Novrin Shield") == nil { window.setContentSize(NSSize(width: 1080, height: 720)); window.center() }
        window.isRestorable = false; window.tabbingMode = .disallowed; window.delegate = self
        return window
    }
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil; window?.delegate = nil; window = nil; model.hasWindow = false; model.detail = nil
        NSApp.setActivationPolicy(.accessory)
        look()
    }
    func windowDidChangeOcclusionState(_ notification: Notification) { look() }
    func windowDidMiniaturize(_ notification: Notification) { look() }
    private func look() {
        let isSeen = menuBar?.isOpen == true || window.map { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } == true
        if model.isSeen != isSeen { model.isSeen = isSeen }
    }

    private func shieldMenu() -> NSMenuItem {
        let menu = NSMenu(title: "Shield")
        menu.addItem(withTitle: "Check Now", action: #selector(check), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Quick Scan", action: #selector(scan), keyEquivalent: "k").target = self
        menu.addItem(.separator())
        for (n, page) in ShieldModel.Page.allCases.enumerated() {
            let item = menu.addItem(withTitle: page.title, action: #selector(go), keyEquivalent: page == .settings ? "," : String(n + 1))
            item.target = self; item.tag = n
        }
        let holder = NSMenuItem()
        holder.submenu = menu
        return holder
    }
    @objc private func check() { show(); model.page = .home; Task { await model.check() } }
    @objc private func scan() { show(); model.page = .scans; Task { await model.scan(.quick) } }
    @objc private func go(_ item: NSMenuItem) { show(); model.detail = nil; model.page = ShieldModel.Page.allCases[item.tag] }
}
