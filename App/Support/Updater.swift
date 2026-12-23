import AppKit
import Observation
import Sparkle

/// Looks for new versions, whose signature Sparkle checks before installing them.
@MainActor
@Observable
final class Updater: NSObject {
    /// A version found in the background. Shown in the panel: a window would interrupt the user.
    private(set) var newVersion: String?
    var checksAutomatically: Bool {
        didSet { controller?.updater.automaticallyChecksForUpdates = checksAutomatically }
    }
    @ObservationIgnored private var controller: SPUStandardUpdaterController?

    /// Builds made without the project's key cannot update themselves.
    var isAvailable: Bool { controller != nil }

    override init() {
        checksAutomatically = false
        super.init()
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String, !key.isEmpty else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
        checksAutomatically = controller.updater.automaticallyChecksForUpdates
        self.controller = controller
    }

    func start() { controller?.startUpdater() }

    func check() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }
}

extension Updater: @MainActor SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { newVersion = update.displayVersionString }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { newVersion = nil }
    func standardUserDriverWillFinishUpdateSession() { newVersion = nil }
}
