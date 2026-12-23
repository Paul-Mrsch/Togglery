import Foundation
import SystemBridge
import ToggleryCore

final class LockScreenSwitch: SwitchItem {
    let id = SwitchID("lockScreen")
    var title: String { L("Lock Screen") }
    let symbol = "lock"
    let kind = SwitchKind.action
    var onChange: (@MainActor () -> Void)?

    func readState() async -> SwitchState {
        TGLockScreenSupported() ? SwitchState()
            : SwitchState(availability: .unsupported(L("This version of macOS does not allow it.")))
    }

    func apply(on: Bool) async throws {
        guard TGLockScreen() else { throw SwitchError(L("The screen could not be locked.")) }
    }
}
