import AppKit

/// Fires on exact minute boundaries, or second boundaries when seconds are shown. One timer, re-armed each time.
/// It uses wall time, so it is right after sleep, and it stops while the displays are off.
@MainActor final class Ticker {
    var everySecond = false { didSet { if oldValue != everySecond { fire() } } }
    private var timer: DispatchSourceTimer?
    private var paused = false
    private let onTick: (Date) -> Void

    init(onTick: @escaping (Date) -> Void) {
        self.onTick = onTick
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(self, selector: #selector(refresh), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(pause), name: NSWorkspace.screensDidSleepNotification, object: nil)
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged, NSLocale.currentLocaleDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(refreshFromAnyThread), name: name, object: nil)
        }
    }

    static func nextBoundary(after t: TimeInterval, unit: TimeInterval) -> TimeInterval { ((t / unit).rounded(.down) + 1) * unit }

    func fire() {
        onTick(Date())
        arm()
    }

    private func arm() {
        timer?.cancel()
        if paused { return }      // midnight passes while the displays are off, too
        let now = Date().timeIntervalSince1970
        let wait = Self.nextBoundary(after: now, unit: everySecond ? 1 : 60) - now
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(wallDeadline: .now() + wait + 0.002, leeway: .milliseconds(15))
        t.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.fire() } }
        t.activate()
        timer = t
    }

    @objc private func refresh() { paused = false; fire() }
    @objc private func pause() { paused = true; timer?.cancel(); timer = nil }
    @objc nonisolated private func refreshFromAnyThread() { Task { @MainActor in NSTimeZone.resetSystemTimeZone(); self.fire() } }
}
