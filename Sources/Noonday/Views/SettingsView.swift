import ServiceManagement
import SwiftUI

@MainActor final class SettingsWindow {
    private var window: NSWindow?
    private let model: AppModel
    private let setHotKey: (HotKeyCombo?) -> Bool
    private let appleClock: AppleClock
    init(model: AppModel, appleClock: AppleClock, setHotKey: @escaping (HotKeyCombo?) -> Bool) {
        self.model = model
        self.appleClock = appleClock
        self.setHotKey = setHotKey
    }

    func show() {
        if window == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            tabs.addTabViewItem(page("Menu Bar", "menubar.rectangle", 580, MenuBarSettings(prefs: model.prefs, appleClock: appleClock)))
            tabs.addTabViewItem(page("Calendars", "calendar", 448, CalendarSettings(model: model, prefs: model.prefs)))
            tabs.addTabViewItem(page("General", "gearshape", 640, GeneralSettings(prefs: model.prefs, updater: model.updater, setHotKey: setHotKey)))
            let w = NSWindow(contentViewController: tabs)
            w.toolbarStyle = .preference
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        model.load()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func page(_ title: String, _ symbol: String, _ height: CGFloat, _ view: some View) -> NSTabViewItem {
        let host = NSHostingController(rootView: view.contentMargins(.top, 12, for: .scrollContent))
        host.sizingOptions = []
        host.preferredContentSize = NSSize(width: 460, height: height)      // the window resizes to each page
        host.title = title
        let item = NSTabViewItem(viewController: host)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    func select(tab: Int) { (window?.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex = tab }
}

private struct StyleCell: View {
    let theme: MenuBarTheme
    let prefs: Preferences

    var body: some View {
        let chosen = prefs.theme == theme
        Button { prefs.theme = theme } label: {
            VStack(spacing: 5) {
                Image(nsImage: MenuBarRenderer.image(theme, ClockFace(date: Date(), seconds: false))).foregroundStyle(.primary).scaleEffect(0.9)
                    .frame(maxWidth: .infinity).frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 8).fill(.primary.opacity(chosen ? 0.1 : 0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2))
                Text(theme.name).font(.system(size: 11, weight: chosen ? .semibold : .regular)).foregroundStyle(chosen ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.name).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

private struct MenuBarSettings: View {
    @Bindable var prefs: Preferences
    let appleClock: AppleClock

    var body: some View {
        Form {
            Section("Style") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(MenuBarTheme.allCases) { StyleCell(theme: $0, prefs: prefs) }
                }
                .padding(.vertical, 4)
            }
            Section {
                Toggle("Show seconds", isOn: $prefs.showSeconds)
                Picker("Count down to", selection: $prefs.countdown) { ForEach(Countdown.allCases) { Text($0.label).tag($0) } }
                Picker("Second time zone", selection: $prefs.menuBarCity) {
                    Text("None").tag(String?.none)
                    ForEach(prefs.cities) { Text($0.name).tag(Optional($0.id)) }
                }
                .disabled(prefs.cities.isEmpty)
            } footer: {
                Text("The countdown appears next to the clock 15 minutes before. Add cities under the globe in the popover.").font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Hide Apple’s clock", isOn: $prefs.hideAppleClock).disabled(!AppleClock.isSupported || !AppleClock.isInstalled)
            } footer: {
                Text(clockNote).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

extension MenuBarSettings {
    private var clockNote: String {
        if !AppleClock.isSupported { return "This version of macOS can’t hide it. In System Settings, Clock Options can make it a small analog clock." }
        if !AppleClock.isInstalled { return "Move Noonday to the Applications folder to use this." }
        if case .failed(let why) = appleClock.state { return "Apple’s clock is still shown: \(why)." }
        let losing = AppleClock.appsLosingIcons()
        if losing.isEmpty { return "It comes back when Noonday quits." }
        let names = losing.formatted(.list(type: .and))
        return "macOS also hides menu bar icons of apps stored outside the Applications folder. Running now: \(names). To keep an icon, move that app to Applications."
    }
}

private struct CalendarSettings: View {
    let model: AppModel
    @Bindable var prefs: Preferences

    var body: some View {
        Form {
            Section {
                Picker("Week starts on", selection: $prefs.firstWeekday) {
                    Text("System setting").tag(0)
                    Text("Monday").tag(2)
                    Text("Sunday").tag(1)
                    Text("Saturday").tag(7)
                }
                Toggle("Show week numbers", isOn: $prefs.showWeekNumbers)
            }
            if model.eventAccess != .granted { access("Calendar", model.eventAccess, reminders: false) }
            if model.reminderAccess != .granted { access("Reminders", model.reminderAccess, reminders: true) }
            let groups = Dictionary(grouping: model.calendars, by: \.account).sorted { $0.key < $1.key }
            ForEach(groups, id: \.key) { account, list in
                Section(account) {
                    ForEach(list) { c in
                        Toggle(isOn: Binding(get: { !prefs.hiddenCalendars.contains(c.id) }, set: { on in
                            if on { prefs.hiddenCalendars.remove(c.id) } else { prefs.hiddenCalendars.insert(c.id) }
                            model.load()
                        })) {
                            HStack(spacing: 8) {
                                Image(systemName: c.isReminders ? "checklist" : "circle.fill").font(.system(size: c.isReminders ? 11 : 9)).foregroundStyle(c.color.color).frame(width: 14)
                                Text(c.title)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func access(_ name: String, _ state: Access, reminders: Bool) -> some View {
        Section {
            LabeledContent(state == .denied ? "\(name) access is off" : "\(name) is not connected") {
                Button(state == .denied ? "Open System Settings" : "Connect") {
                    if state == .denied { model.openPrivacySettings(reminders: reminders) } else { model.connect(reminders: reminders) }
                }
            }
        }
    }
}

private struct GeneralSettings: View {
    @Bindable var prefs: Preferences
    let updater: Updater
    let setHotKey: (HotKeyCombo?) -> Bool
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding(get: { atLogin }, set: { on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        loginError = nil
                    } catch { loginError = error.localizedDescription }
                    atLogin = SMAppService.mainApp.status == .enabled
                }))
                if let loginError { Text(loginError).font(.footnote).foregroundStyle(.red) }
                LabeledContent("Open Noonday") { HotKeyRecorder(prefs: prefs, setHotKey: setHotKey) }
            }
            Section {
                Toggle("Check for updates daily", isOn: Binding(get: { updater.isAutomatic }, set: updater.setAutomatic))
                LabeledContent("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")") {
                    Button("Check for Updates…", action: updater.check)
                }
            }
            .onAppear(perform: updater.refresh)
            Section("Keys in the popover") {
                keys("← → ↑ ↓", "Move by day and week")
                keys("⌘← ⌘→", "Previous and next month")
                keys("T", "Today")
                keys("M", "Choose a month")
                keys("N", "New event or reminder")
                keys("J", "Join the next call")
                keys("⇥ then ↩", "Step through events, then join or open")
                keys("W", "World clocks")
                keys("Esc", "Back, then close")
            }
        }
        .formStyle(.grouped)
    }
    private func keys(_ k: String, _ what: String) -> some View {
        LabeledContent(what) { Text(k).foregroundStyle(.secondary) }
    }
}

private struct HotKeyRecorder: View {
    let prefs: Preferences
    let setHotKey: (HotKeyCombo?) -> Bool
    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        HStack(spacing: 6) {
            if let problem { Text(problem).font(.footnote).foregroundStyle(.red) }
            Button(monitor != nil ? "Press keys…" : prefs.hotKey?.label ?? "Record shortcut") { monitor == nil ? start() : stop() }
            if prefs.hotKey != nil, monitor == nil {
                Button { prefs.hotKey = nil; _ = setHotKey(nil) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.tertiary).help("Remove shortcut").accessibilityLabel("Remove shortcut")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        problem = nil
        _ = setHotKey(nil)      // so the current shortcut can be pressed again
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { stop(); return nil }
            guard let combo = HotKeyCombo(event: e) else { problem = "Add ⌘, ⌥ or ⌃"; return nil }
            if setHotKey(combo) { prefs.hotKey = combo; problem = nil } else { problem = "In use by another app" }
            stop()
            return nil
        }
    }

    private func stop() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m)
        monitor = nil
        _ = setHotKey(prefs.hotKey)
    }
}
