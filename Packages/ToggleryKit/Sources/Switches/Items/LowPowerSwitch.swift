import Foundation
import ToggleryCore

final class LowPowerSwitch: SwitchItem {
    let id = SwitchID("lowPower")
    var title: String { L("Low Power Mode") }
    let symbol = "battery.50percent"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private var observation: Task<Void, Never>?

    init() {
        observation = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange).map({ _ in }) {
                self?.onChange?()
            }
        }
    }

    deinit { observation?.cancel() }

    func readState() async -> SwitchState { SwitchState(isOn: ProcessInfo.processInfo.isLowPowerModeEnabled) }

    func apply(on: Bool) async throws {
        try await HelperClient.setLowPowerMode(on)
        for _ in 0..<20 where ProcessInfo.processInfo.isLowPowerModeEnabled != on { try await Task.sleep(for: .milliseconds(50)) }
    }
}
