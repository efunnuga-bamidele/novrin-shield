import AppKit
import ShieldCore
import SwiftUI

/// The shield in the menu bar: teal with a check mark for a good score, amber below, plain while it is not known. A click
/// opens the popover, a right click the menu.
@MainActor final class MenuBar: NSObject, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover(), model: ShieldModel
    private let show: () -> Void, seen: () -> Void, quit: () -> Void
    private var band: Score.Band??

    init(_ model: ShieldModel, show: @escaping () -> Void, seen: @escaping () -> Void, quit: @escaping () -> Void) {
        self.model = model; self.show = show; self.seen = seen; self.quit = quit
        super.init()
        popover.behavior = .transient; popover.delegate = self; popover.appearance = NSAppearance(named: .darkAqua)
        item.button?.target = self; item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.setAccessibilityLabel("Novrin Shield")
        update()
    }
    var tip: String { model.scanning != nil ? "Scanning files…" : model.findings.isEmpty ? "Checking your security…" : model.score.value.map { "Security score: \($0) of 100" } ?? "Security score: not known" }
    func update() {
        if item.button?.toolTip != tip { item.button?.toolTip = tip; item.button?.setAccessibilityValue(tip) }
        let now = model.score.band
        if band != .some(now) { band = .some(now); item.button?.image = Self.icon(now) }
    }

    var isOpen: Bool { popover.isShown }
    var popoverWindow: Int { popover.contentViewController?.view.window?.windowNumber ?? 0 }

    var popoverView: NSView? { popover.contentViewController?.view }

    @objc private func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp, let button = item.button else { return toggle() }
        menu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 6), in: button)
    }
    func menu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ action: Selector, _ isEnabled: Bool = true) { let i = menu.addItem(withTitle: title, action: action, keyEquivalent: ""); i.target = self; i.isEnabled = isEnabled }
        add("Open Novrin Shield", #selector(open))
        if model.scanning != nil { add("Stop the scan", #selector(stop)) } else { add("Quick scan", #selector(scan), model.hasScanner) }
        add("Check now", #selector(check), !model.isChecking)
        menu.addItem(.separator())
        add("Quit Novrin Shield", #selector(leave))
        return menu
    }
    @objc private func open() { show() }
    @objc private func leave() { quit() }
    @objc private func scan() { Task { await model.scan(.quick) } }
    @objc private func stop() { model.stopScan() }
    @objc private func check() { Task { await model.check() } }

    func close() { popover.performClose(nil) }
    func toggle() {
        if popover.isShown { return popover.performClose(nil) }
        guard let button = item.button else { return }
        let host = NSHostingController(rootView: PopoverView(model: model, open: { [weak self] in self?.close(); self?.show() }, quit: quit))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        seen()
    }
    func popoverDidClose(_ notification: Notification) { popover.contentViewController = nil; seen() }

    /// The shield of the app's icon.
    static func icon(_ band: Score.Band?) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let scale = 18 / (344 * 1.14), body = NSBezierPath(), mark = NSBezierPath()
            func p(_ x: Double, _ y: Double) -> NSPoint { NSPoint(x: 9 + (x - 256) * scale, y: 9 + (y - 260) * scale) }
            body.move(to: p(256, 88))
            body.curve(to: p(400, 126), controlPoint1: p(300, 112), controlPoint2: p(348, 124))
            body.line(to: p(400, 240))
            body.curve(to: p(256, 432), controlPoint1: p(400, 340), controlPoint2: p(340, 404))
            body.curve(to: p(112, 240), controlPoint1: p(172, 404), controlPoint2: p(112, 340))
            body.line(to: p(112, 126))
            body.curve(to: p(256, 88), controlPoint1: p(164, 124), controlPoint2: p(212, 112))
            (band == nil ? NSColor.black : band == .good ? NSColor(srgbRed: 45 / 255, green: 212 / 255, blue: 191 / 255, alpha: 1) : NSColor(srgbRed: 251 / 255, green: 191 / 255, blue: 36 / 255, alpha: 1)).set()
            body.fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            mark.lineWidth = 48 * scale; mark.lineCapStyle = .round; mark.lineJoinStyle = .round
            switch band {
            case .good: mark.move(to: p(184, 262)); mark.line(to: p(236, 312)); mark.line(to: p(332, 206))
            case .attention: mark.move(to: p(256, 170)); mark.line(to: p(256, 280)); mark.move(to: p(256, 345)); mark.line(to: p(256, 345.5))
            default: break
            }
            mark.stroke()
            return true
        }
        image.isTemplate = band == nil
        return image
    }
}
