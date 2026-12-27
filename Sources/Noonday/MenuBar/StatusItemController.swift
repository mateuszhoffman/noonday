import AppKit

@MainActor final class StatusItemController: NSObject {
    private let item: NSStatusItem
    private let model: AppModel
    private let panel: PanelController
    private let clock: () -> Date
    private var ticker: Ticker!
    private var drawn: (MenuBarTheme, ClockFace)?

    init(model: AppModel, panel: PanelController, clock: @escaping () -> Date) {
        self.model = model
        self.panel = panel
        self.clock = clock
        Self.askForTheRightEnd(model.prefs.store)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        item.autosaveName = Self.name
        item.button?.imagePosition = .imageOnly
        panel.anchor = { [weak self] in self?.item.button?.window }
        // Opens on mouse-down, like a system menu. The macOS 27 "expanded interface" delegate is not used: it only
        // starts from hardware clicks, so nothing could test it.
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        panel.didClose = { [weak self] in self?.item.button?.highlight(false) }
        ticker = Ticker { [weak self] date in
            self?.redraw()
            self?.model.tick(date)
        }
        model.menuBarChanged = { [weak self] in self?.redraw() }
        applyPreferences()
    }

    /// macOS remembers a place per name. Demo runs have their own, so they can't move the real clock.
    private static let name = CommandLine.arguments.contains("--demo") ? "Demo" : "Clock"

    /// New items start at the left end of the icons. On the very first start, ask for the right end, where Apple's clock
    /// was. Never set again, so it can't undo a place chosen with ⌘-drag.
    /// The number is a distance from the right end; macOS 27 ignores 0.
    static func askForTheRightEnd(_ defaults: UserDefaults) {
        let key = "NSStatusItem Preferred Position \(name)"
        if defaults.object(forKey: key) == nil { defaults.set(1, forKey: key) }
    }

    /// Runs now and again whenever a menu bar preference changes.
    private func applyPreferences() {
        withObservationTracking {
            _ = (model.prefs.theme, model.prefs.countdown, model.prefs.menuBarCity, model.prefs.cities)
            ticker.everySecond = model.prefs.showSeconds
        } onChange: { [weak self] in
            Task { @MainActor in self?.applyPreferences() }
        }
        ticker.fire()
    }

    var isOnScreen: Bool {
        guard let w = item.button?.window, let screen = w.screen else { return false }
        return w.occlusionState.contains(.visible) && screen.frame.intersects(w.frame)
    }

    func localeChanged() { ClockFace.resetFormatters(); redraw() }

    func redraw() {
        let date = clock()
        let face = ClockFace(date: date, seconds: model.prefs.showSeconds, next: model.countdownText(at: date),
                             elsewhere: model.prefs.cities.first { $0.id == model.prefs.menuBarCity })
        let theme = model.prefs.theme
        if let drawn, drawn == (theme, face) { return }
        drawn = (theme, face)
        item.button?.image = MenuBarRenderer.image(theme, face)
        item.button?.setAccessibilityLabel([date.formatted(date: .complete, time: .shortened), face.next, face.elsewhere].compactMap { $0 }.joined(separator: ", "))
    }

    /// The hotkey. It goes straight to the panel, so it also works while the item is hidden by the notch.
    func toggle() { panel.isOpen ? panel.close() : panel.open() }

    /// For demo runs: the same path as a mouse click on the item.
    func clickItem() { item.button?.performClick(nil) }

    @objc private func clicked() {
        if let e = NSApp.currentEvent, e.type == .rightMouseDown || (e.type == .leftMouseDown && e.modifierFlags.contains(.control)) {
            panel.close()
            if let button = item.button { menu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 6), in: button) }
            return
        }
        // A click on the item first takes focus from the open panel, which closes it. Don't open it again.
        if panel.justClosed { return }
        toggle()
        // The button clears its own highlight when tracking ends, so set it after that.
        DispatchQueue.main.async { [weak self] in self?.item.button?.highlight(self?.panel.isOpen ?? false) }
    }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        for theme in MenuBarTheme.allCases {
            let m = NSMenuItem(title: theme.name, action: #selector(chooseTheme), keyEquivalent: "")
            m.target = self
            m.representedObject = theme.rawValue
            m.state = theme == model.prefs.theme ? .on : .off
            menu.addItem(m)
        }
        menu.addItem(.separator())
        if AppleClock.isSupported, AppleClock.isInstalled {
            let hide = NSMenuItem(title: "Hide Apple’s Clock", action: #selector(toggleAppleClock), keyEquivalent: "")
            hide.target = self
            hide.state = model.prefs.hideAppleClock ? .on : .off
            menu.addItem(hide)
        }
        let settings = NSMenuItem(title: "Settings…", action: #selector(settings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let update = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        update.target = self
        menu.addItem(update)
        menu.addItem(NSMenuItem(title: "Quit Noonday", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        return menu
    }
    @objc private func chooseTheme(_ m: NSMenuItem) {
        if let raw = m.representedObject as? String, let t = MenuBarTheme(rawValue: raw) { model.prefs.theme = t }
    }
    @objc private func toggleAppleClock() {
        model.prefs.hideAppleClock.toggle()
        // Settings names the apps that lose their icon.
        if model.prefs.hideAppleClock, !AppleClock.appsLosingIcons().isEmpty { settings() }
    }
    @objc private func checkForUpdates() { model.updater.check() }
    @objc private func settings() { model.openSettings() }
}
