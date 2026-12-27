import AppKit

/// Hides Apple's clock, which macOS has no setting for.
///
/// macOS 27 lets a process ask the menu bar to show only listed items; it exists for exam mode. We list everything except
/// the clock. The interface is private, so it is looked up at run time and may stop working after a macOS update.
/// Nothing is written to disk: when Noonday quits or crashes, macOS drops the request and the clock is back.
@MainActor @Observable final class AppleClock {
    enum State: Equatable { case shown, hidden, unavailable, failed(String) }
    private(set) var state = State.shown

    @ObservationIgnored private var assertion: NSObject?
    @ObservationIgnored private var bundles: Set<String> = []
    @ObservationIgnored private var watcher: NSKeyValueObservation?
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var wanted = false
    /// Whether our own clock is on screen. Without it, hiding Apple's would leave no clock at all.
    @ObservationIgnored var hasReplacement: () -> Bool = { false }

    /// The menu bar's own numbers: battery, bluetooth, clock (2), displays, keyboard, volume, wifi, screen mirroring, Control Center.
    static let keptItems = [0, 1, 3, 4, 5, 6, 7, 8]
    private static let menuBar = "com.apple.MenuBarAgent"

    static var isSupported: Bool {
        guard #available(macOS 27.0, *) else { return false }
        _ = dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_NOW)
        guard let a = NSClassFromString("MBAssessmentModeAssertion"), let c = NSClassFromString("MBAssessmentModeConfiguration") else { return false }
        return a.instancesRespond(to: NSSelectorFromString("activateWithConfiguration:completionHandler:"))
            && a.instancesRespond(to: NSSelectorFromString("invalidate"))
            && c.instancesRespond(to: NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:"))
    }

    /// macOS also hides items of apps that run from outside Applications, ours included.
    static var isInstalled: Bool { Bundle.main.bundlePath.hasPrefix("/Applications/") }

    /// Running apps whose menu bar icon macOS hides together with the clock, because of where they are stored.
    /// Whether an app has an icon at all can't be read, so this is "may lose", not "loses".
    static func appsLosingIcons() -> [String] {
        if CommandLine.arguments.contains("--demo") { return [] }      // screenshots must not show what runs on this Mac
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited && $0 != .current }
        return Set(apps.filter { losesIcon(path: $0.bundleURL?.path ?? "") }.compactMap(\.localizedName)).sorted()
    }

    static func losesIcon(path: String) -> Bool {
        path.hasSuffix(".app") && !["/Applications/", "/System/", "/Library/"].contains { path.hasPrefix($0) }
    }

    func set(hidden: Bool) {
        wanted = hidden
        guard hidden else { release(); state = .shown; return }
        guard Self.isSupported, Self.isInstalled else { state = .unavailable; return }
        if watcher == nil {
            // Also reports menu bar apps, which the launch notification leaves out.
            watcher = NSWorkspace.shared.observe(\.runningApplications, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.appsChanged() }
            }
        }
        bundles.formUnion(running())
        apply()
    }

    private func running() -> [String] { NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier) }

    /// A newly opened app joins the list, or its icon would be missing. If the menu bar itself restarted, ask again.
    private func appsChanged() {
        guard wanted else { return }
        let now = Set(running())
        let restarted = !now.contains(Self.menuBar)
        if restarted { bundles.remove(Self.menuBar) }
        guard !now.subtracting(bundles).isEmpty else { return }
        bundles.formUnion(now)
        refresh?.cancel()
        refresh = Task {
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled, self.wanted { self.apply() }
        }
    }

    private func apply() {
        guard let configClass = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              let assertionClass = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
              let blank = configClass.perform(NSSelectorFromString("alloc"))?.takeUnretainedValue() as? NSObject,
              let config = blank.perform(NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:"),
                                         with: Self.keptItems.map { NSNumber(value: $0) }, with: Array(bundles))?.takeRetainedValue() as? NSObject
        else { state = .unavailable; return }
        let next = assertionClass.init()
        let old = assertion
        assertion = next
        // Called on the framework's own queue.
        let done: @Sendable @convention(block) (NSError?) -> Void = { [weak self] error in
            let problem = error?.localizedDescription
            Task { @MainActor in self?.finished(problem) }
        }
        _ = next.perform(NSSelectorFromString("activateWithConfiguration:completionHandler:"), with: config, with: done)
        // The new request is in place before the old one goes, so the clock doesn't flash.
        if let old {
            Task { try? await Task.sleep(for: .milliseconds(500)); _ = old.perform(NSSelectorFromString("invalidate")) }
        }
    }

    private func finished(_ problem: String?) {
        guard wanted else { return }
        if let problem { release(); state = .failed(problem); return }
        state = .hidden
        Task {
            try? await Task.sleep(for: .seconds(2))
            if self.wanted, self.assertion != nil, !self.hasReplacement() {
                self.release()
                self.state = .failed("Noonday’s own clock has no room in the menu bar")
            }
        }
    }

    private func release() {
        refresh?.cancel()
        _ = assertion?.perform(NSSelectorFromString("invalidate"))
        assertion = nil
    }
}
