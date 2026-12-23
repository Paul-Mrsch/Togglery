import Foundation
import ToggleryCore

final class HideDockSwitch: SwitchItem {
    let id = SwitchID("hideDock")
    var title: String { L("Hide Dock") }
    let symbol = "dock.arrow.down.rectangle"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? {
        didSet {
            observer = onChange == nil ? nil : PreferenceObserver(domain: preference.domain, keys: [preference.key]) { [weak self] in
                self?.onChange?()
            }
        }
    }
    private var observer: PreferenceObserver?

    private let preference = SystemPreference(key: "autohide", domain: "com.apple.dock")

    func readState() async -> SwitchState { SwitchState(isOn: preference.read()) }

    func apply(on: Bool) async throws {
        try await Automation.run(
            "tell application id \"\(Automation.systemEvents)\" to set autohide of dock preferences to \(on)",
            appName: "System Events"
        )
        // The Dock saves the setting shortly after applying it.
        for _ in 0..<20 where preference.read() != on { try await Task.sleep(for: .milliseconds(50)) }
    }
}
