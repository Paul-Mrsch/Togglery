import AppKit
import ToggleryCore

final class HiddenFilesSwitch: SwitchItem {
    let id = SwitchID("hiddenFiles")
    var title: String { L("Show Hidden Files") }
    let symbol = "eye"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? {
        didSet {
            observer = onChange == nil ? nil : PreferenceObserver(domain: preference.domain, keys: [preference.key]) { [weak self] in
                self?.onChange?()
            }
        }
    }
    private var observer: PreferenceObserver?

    private let preference = SystemPreference(key: "AppleShowAllFiles", domain: Automation.finder)

    func readState() async -> SwitchState { SwitchState(isOn: preference.read()) }

    func apply(on: Bool) async throws {
        guard preference.write(on) else { throw SwitchError(L("macOS refused to change this setting.")) }
        try await restartFinder()
    }

    /// Finder only reads this setting at launch. A regular quit lets it refuse while it copies files.
    private func restartFinder() async throws {
        let isRunning = { !NSRunningApplication.runningApplications(withBundleIdentifier: Automation.finder).isEmpty }
        NSRunningApplication.runningApplications(withBundleIdentifier: Automation.finder).forEach { $0.terminate() }
        for _ in 0..<50 where isRunning() { try await Task.sleep(for: .milliseconds(100)) }
        guard !isRunning() else {
            throw SwitchError(L("Finder is busy. The change will show the next time it restarts."))
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Automation.finder) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
