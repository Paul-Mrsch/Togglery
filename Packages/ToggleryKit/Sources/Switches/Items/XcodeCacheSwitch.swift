import Foundation
import ToggleryCore

final class XcodeCacheSwitch: SwitchItem {
    let id = SwitchID("xcodeCache")
    var title: String { L("Clear Xcode Cache") }
    let symbol = "hammer"
    let kind = SwitchKind.action
    var confirmation: String? { L("Delete Xcode's DerivedData? Xcode will rebuild it.") }
    var onChange: (@MainActor () -> Void)?

    private let folder: DerivedDataFolder?
    private var size: Int64?
    private var measuredAt = Date.distantPast
    private var measure: Task<Void, Never>?

    init(folder: DerivedDataFolder? = XcodeCacheSwitch.current) { self.folder = folder }

    nonisolated static var current: DerivedDataFolder? {
        let custom = CFPreferencesCopyAppValue("IDECustomDerivedDataLocation" as CFString, "com.apple.dt.Xcode" as CFString) as? String
        return DerivedDataFolder(home: FileManager.default.homeDirectoryForCurrentUser, custom: custom)
    }

    func readState() async -> SwitchState {
        guard folder != nil else {
            return SwitchState(availability: .unsupported(L("Xcode keeps this cache inside each project.")))
        }
        measureIfNeeded()
        guard let size else { return SwitchState(detail: L("Calculating…")) }
        return SwitchState(detail: size == 0 ? L("Empty") : size.formatted(.byteCount(style: .file)))
    }

    func apply(on: Bool) async throws {
        guard let folder else { return }
        let failed = await Task.detached { folder.clean() }.value
        size = nil
        measuredAt = .distantPast
        if !failed.isEmpty { throw SwitchError(L("Some items are in use. Quit Xcode and try again.")) }
    }

    /// Measuring takes seconds on a large folder: the panel opens first, the size follows.
    private func measureIfNeeded() {
        guard let folder, measure == nil, measuredAt.timeIntervalSinceNow < -60 else { return }
        measure = Task { [weak self] in
            let size = await Task.detached(priority: .utility) { folder.size() }.value
            guard let self else { return }
            self.size = size
            self.measuredAt = Date()
            self.measure = nil
            self.onChange?()
        }
    }
}
