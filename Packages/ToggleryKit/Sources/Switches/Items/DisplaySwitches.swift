import AppKit
import ToggleryCore

final class ScreenSaverSwitch: SwitchItem {
    let id = SwitchID("screenSaver")
    var title: String { L("Screen Saver") }
    let symbol = "sparkles.tv"
    let kind = SwitchKind.action
    var onChange: (@MainActor () -> Void)?

    func readState() async -> SwitchState { SwitchState() }

    func apply(on: Bool) async throws {
        let engine = URL(filePath: "/System/Library/CoreServices/ScreenSaverEngine.app")
        _ = try await NSWorkspace.shared.openApplication(at: engine, configuration: .init())
    }
}

final class DisplaySleepSwitch: SwitchItem {
    let id = SwitchID("displaySleep")
    var title: String { L("Turn Off Display") }
    let symbol = "display"
    let kind = SwitchKind.action
    var onChange: (@MainActor () -> Void)?

    func readState() async -> SwitchState { SwitchState() }
    func apply(on: Bool) async throws { try await Shell.run("/usr/bin/pmset", ["displaysleepnow"]) }
}
