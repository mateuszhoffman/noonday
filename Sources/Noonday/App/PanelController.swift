import AppKit
import SwiftUI

/// Takes the keyboard without activating the app, so the window you were working in stays active.
final class CalendarPanel: NSPanel {
    var model: AppModel?
    private var scrolled = CGFloat.zero
    private var turned = false

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let model, let key = Self.key(event) {
            let typing = firstResponder is NSText
            // While text is being composed (accents, Japanese), every key belongs to the input method.
            if let text = firstResponder as? NSTextView, text.hasMarkedText() { super.sendEvent(event); return }
            let flags = event.modifierFlags
            if flags.isDisjoint(with: [.control, .option]), model.handle(key, command: flags.contains(.command), typing: typing) { return }
        }
        if event.type == .scrollWheel, let model, model.overGrid { scroll(event, model); return }
        super.sendEvent(event)
    }

    private static func key(_ e: NSEvent) -> AppModel.Key? {
        switch e.keyCode {
        case 123: .left
        case 124: .right
        case 125: .down
        case 126: .up
        case 116: .pageUp
        case 121: .pageDown
        case 36, 76: .enter
        case 48: e.modifierFlags.contains(.shift) ? .backTab : .tab
        case 53: .escape
        default: e.charactersIgnoringModifiers.map { .char($0.lowercased()) }
        }
    }

    /// One swipe over the grid turns one month, however long the swipe is.
    private func scroll(_ e: NSEvent, _ model: AppModel) {
        guard e.momentumPhase.isEmpty, !model.pickingMonth else { return }
        if !e.hasPreciseScrollingDeltas {
            if e.scrollingDeltaY != 0 { model.move(months: e.scrollingDeltaY > 0 ? -1 : 1) }
            return
        }
        if e.phase == .began { scrolled = 0; turned = false }
        scrolled += abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) ? e.scrollingDeltaX : e.scrollingDeltaY
        if !turned, abs(scrolled) > 36 {
            turned = true
            model.move(months: scrolled > 0 ? -1 : 1)
        }
    }
}

@MainActor final class PanelController: NSObject, NSWindowDelegate {
    static let width: CGFloat = 328
    let panel: CalendarPanel
    private let model: AppModel
    private var clickAway: Any?
    private var closedAt = Date.distantPast
    private var height: CGFloat = 480
    var anchor: () -> NSWindow? = { nil }
    var didClose: () -> Void = {}
    /// Demo mode keeps the panel up while other windows have focus.
    var staysOpen = false
    var onResize: ((CGFloat) -> Void)?

    var isOpen: Bool { panel.isVisible }
    var justClosed: Bool { Date().timeIntervalSince(closedAt) < 0.25 }

    init(model: AppModel) {
        self.model = model
        panel = CalendarPanel(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 480),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.model = model
        panel.delegate = self
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.setAccessibilityLabel("Noonday")

        let back = NSVisualEffectView(frame: panel.contentLayoutRect)
        back.material = .popover
        back.state = .active
        back.maskImage = Self.mask(radius: 18)
        let host = NSHostingView(rootView: PopoverView(model: model, resize: { [weak self] in self?.setHeight($0) }))
        host.sizingOptions = []
        host.frame = back.bounds
        host.autoresizingMask = [.width, .height]
        // Side by side, not nested: inside the material, black text would turn into a mid grey.
        let root = NSView(frame: back.frame)
        back.autoresizingMask = [.width, .height]
        root.addSubview(back)
        root.addSubview(host)
        panel.contentView = root
        panel.initialFirstResponder = root
        host.layoutSubtreeIfNeeded()        // built now, so the first open is as fast as the rest
    }

    private static func mask(radius r: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: r * 2 + 1, height: r * 2 + 1), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        image.resizingMode = .stretch
        return image
    }

    func open() {
        guard !panel.isVisible else { return }
        model.willOpen()
        place()
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.makeKeyAndOrderFront(nil)
        // AppKit gives focus to the first text field. The arrow keys belong to the grid until you press N.
        panel.makeFirstResponder(nil)
        clickAway = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { if self?.staysOpen == false { self?.close() } }
        }
    }

    func close() {
        guard panel.isVisible else { return }
        closedAt = Date()
        if let clickAway { NSEvent.removeMonitor(clickAway) }
        clickAway = nil
        panel.makeFirstResponder(nil)
        panel.orderOut(nil)
        model.didClose()
        didClose()
    }

    func windowDidResignKey(_ notification: Notification) { if !staysOpen { close() } }

    /// Called on every frame while the content height animates. The top edge stays put.
    private func setHeight(_ h: CGFloat) {
        let h = h.rounded(.up)
        guard h > 100, h != height else { return }
        height = h
        onResize?(h)
        var f = panel.frame
        f.origin.y = f.maxY - h
        f.size.height = h
        panel.setFrame(f, display: panel.isVisible)
    }

    private func place() {
        let window = anchor()
        // No usable item (hidden by the notch, or menu bar full): use the top right of the active screen.
        let onScreen = window?.screen.map { $0.frame.intersects(window!.frame) } ?? false
        let screen = (onScreen ? window?.screen : nil) ?? NSScreen.main ?? NSScreen.screens[0]
        let area = screen.visibleFrame
        let mid = onScreen ? window!.frame.midX : area.maxX
        let x = min(max(mid - Self.width / 2, area.minX + 8), area.maxX - Self.width - 8)
        let top = min(onScreen ? window!.frame.minY : area.maxY, area.maxY) - 5
        panel.setFrame(NSRect(x: x.rounded(), y: top - height, width: Self.width, height: height), display: false)
    }
}
