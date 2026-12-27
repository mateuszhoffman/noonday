import Foundation
import Observation
import Sparkle

/// Updates from GitHub releases, through Sparkle. It asks before the first automatic check, and a found update
/// waits quietly in the popover: no window comes up by itself while you work.
@MainActor @Observable final class Updater: NSObject, @MainActor SPUStandardUserDriverDelegate {
    /// The version waiting to be installed.
    var available: String?
    private(set) var isAutomatic = false
    @ObservationIgnored var onCheck: () -> Void = {}
    @ObservationIgnored private var controller: SPUStandardUpdaterController?

    func start() {
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        refresh()
    }

    /// Sparkle's own first question can change this too.
    func refresh() { isAutomatic = controller?.updater.automaticallyChecksForUpdates ?? false }

    func setAutomatic(_ on: Bool) {
        controller?.updater.automaticallyChecksForUpdates = on
        refresh()
    }

    /// Also brings an update that is already waiting to the front.
    func check() {
        onCheck()
        controller?.checkForUpdates(nil)
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { available = update.displayVersionString }
    }

    func standardUserDriverWillFinishUpdateSession() { available = nil }
}
