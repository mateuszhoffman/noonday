import AppKit
import EventKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var panel: PanelController!
    private var status: StatusItemController!
    private var hotKey: HotKey!
    private let appleClock = AppleClock()
    private var settings: SettingsWindow!
    private var reload: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let demo = Demo.fromArguments()
        let prefs = Preferences(defaults: demo?.defaults ?? .standard)
        let clock: () -> Date = demo?.clock ?? { Date() }
        model = AppModel(prefs: prefs, source: demo?.source ?? EventKitSource(), clock: clock)
        panel = PanelController(model: model)
        status = StatusItemController(model: model, panel: panel, clock: clock)
        hotKey = HotKey { [weak self] in self?.status.toggle() }
        settings = SettingsWindow(model: model, appleClock: appleClock, setHotKey: { [weak self] in self?.hotKey.set($0) ?? false })
        model.dismiss = { [weak self] in self?.panel.close() }
        model.reopen = { [weak self] in self?.panel.open() }
        model.openSettings = { [weak self] in self?.panel.close(); self?.settings.show() }
        // Tests and demo runs leave the shortcut and Apple's clock alone.
        if demo == nil, NSClassFromString("XCTestCase") == nil {
            hotKey.set(prefs.hotKey)
            appleClock.hasReplacement = { [weak self] in self?.status.isOnScreen ?? false }
            followAppleClock()
            model.updater.onCheck = { [weak self] in self?.panel.close() }
            model.updater.start()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged), name: .EKEventStoreChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(localeChanged), name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        model.load()
        demo?.run(model: model, panel: panel, status: status, settings: settings)
    }

    private func followAppleClock() {
        let hidden = withObservationTracking { model.prefs.hideAppleClock } onChange: { [weak self] in
            Task { @MainActor in self?.followAppleClock() }
        }
        appleClock.set(hidden: hidden)
    }

    /// A sync can post dozens of changes. Reload once, after they settle.
    @objc nonisolated private func storeChanged() {
        Task { @MainActor in
            self.reload?.cancel()
            self.reload = Task {
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled { self.model.load() }
            }
        }
    }
    @objc nonisolated private func localeChanged() { Task { @MainActor in self.status.localeChanged() } }
}

/// Never visible, but without it ⌘C, ⌘V, ⌘X and ⌘A do nothing in text fields.
@MainActor private func editMenu() -> NSMenu {
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
    let main = NSMenu()
    main.addItem(NSMenuItem())
    let item = NSMenuItem()
    item.submenu = edit
    main.addItem(item)
    return main
}

let app = NSApplication.shared
app.mainMenu = editMenu()
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
