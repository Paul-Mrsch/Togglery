import Foundation
import ToggleryCore

private enum WindowManager {
    static let domain = "com.apple.WindowManager"
    static let stageManager = SystemPreference(key: "GloballyEnabled", domain: domain)

    /// macOS keeps two versions of these settings: one for Stage Manager, one for the regular desktop.
    static func current(standard: String, stage: String) -> SystemPreference {
        SystemPreference(key: stageManager.read() ? stage : standard, domain: domain)
    }

    static func write(_ preference: SystemPreference, _ value: Bool) throws {
        guard preference.write(value) else { throw SwitchError(L("macOS refused to change this setting.")) }
    }
}

final class DesktopIconsSwitch: SwitchItem {
    let id = SwitchID("desktopIcons")
    var title: String { L("Hide Desktop Icons") }
    let symbol = "menubar.dock.rectangle"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private var preference: SystemPreference {
        WindowManager.current(standard: "StandardHideDesktopIcons", stage: "HideDesktop")
    }

    func readState() async -> SwitchState { SwitchState(isOn: preference.read()) }
    func apply(on: Bool) async throws { try WindowManager.write(preference, on) }
}

final class WidgetsSwitch: SwitchItem {
    let id = SwitchID("widgets")
    var title: String { L("Hide Widgets") }
    let symbol = "widget.small"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private var preference: SystemPreference {
        WindowManager.current(standard: "StandardHideWidgets", stage: "StageManagerHideWidgets")
    }

    func readState() async -> SwitchState { SwitchState(isOn: preference.read()) }
    func apply(on: Bool) async throws { try WindowManager.write(preference, on) }
}

final class StageManagerSwitch: SwitchItem {
    let id = SwitchID("stageManager")
    var title: String { L("Stage Manager") }
    let symbol = "squares.leading.rectangle"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    func readState() async -> SwitchState { SwitchState(isOn: WindowManager.stageManager.read()) }
    func apply(on: Bool) async throws { try WindowManager.write(WindowManager.stageManager, on) }
}
