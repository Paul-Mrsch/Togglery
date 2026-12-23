import AppKit
import ToggleryCore

/// Hides every app, then brings back only the ones it hid.
final class HideWindowsSwitch: SwitchItem {
    let id = SwitchID("hideWindows")
    var title: String { L("Hide Windows") }
    let symbol = "macwindow.on.rectangle"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private var hidden: [NSRunningApplication] = []

    func readState() async -> SwitchState {
        SwitchState(isOn: hidden.contains { $0.isHidden && !$0.isTerminated })
    }

    func apply(on: Bool) async throws {
        if on {
            hidden = NSWorkspace.shared.runningApplications.filter {
                $0.activationPolicy == .regular && !$0.isHidden && $0 != .current
            }
            hidden.forEach { $0.hide() }
        } else {
            hidden.filter { !$0.isTerminated }.forEach { $0.unhide() }
        }
        for _ in 0..<20 where hidden.contains(where: { !$0.isTerminated && $0.isHidden != on }) {
            try await Task.sleep(for: .milliseconds(50))
        }
        if !on { hidden = [] }
    }
}
