import Foundation
import ToggleryCore

/// Calls back when Low Power Mode changes, whoever changed it.
private func observePowerState(_ handler: @escaping @MainActor () -> Void) -> Task<Void, Never> {
    Task { @MainActor in
        for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange).map({ _ in }) {
            handler()
        }
    }
}

final class LowPowerSwitch: SwitchItem {
    let id = SwitchID("lowPower")
    var title: String { L("Low Power Mode") }
    let symbol = "battery.50percent"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private var observation: Task<Void, Never>?

    init() { observation = observePowerState { [weak self] in self?.onChange?() } }
    deinit { observation?.cancel() }

    func readState() async -> SwitchState { SwitchState(isOn: ProcessInfo.processInfo.isLowPowerModeEnabled) }

    /// Only changes the power source in use: someone may want Low Power Mode on battery only.
    func apply(on: Bool) async throws {
        try await HelperClient.setPowerMode(on ? .low : .automatic, on: Power.currentSource)
        for _ in 0..<20 where ProcessInfo.processInfo.isLowPowerModeEnabled != on { try await Task.sleep(for: .milliseconds(50)) }
    }
}

final class EnergyModeSwitch: SwitchItem {
    let id = SwitchID("energyMode")
    var title: String { L("Energy Mode") }
    let symbol = "bolt"
    let kind = SwitchKind.picker
    var onChange: (@MainActor () -> Void)?

    private var observation: Task<Void, Never>?

    init() { observation = observePowerState { [weak self] in self?.onChange?() } }
    deinit { observation?.cancel() }

    func readState() async -> SwitchState {
        guard let settings = await Power.settings(), !settings.modes.isEmpty else {
            return SwitchState(availability: .unsupported(L("Not supported on this Mac.")))
        }
        return SwitchState(
            detail: settings.modes[Power.currentSource].map(Self.title), options: Self.options(settings)
        )
    }

    func apply(on: Bool) async throws {}

    func select(option: String) async throws {
        let parts = option.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, let source = PowerSource(rawValue: parts[0]), let mode = PowerMode(rawValue: parts[1]) else { return }
        try await HelperClient.setPowerMode(mode, on: source)
    }

    static func options(_ settings: PowerSettings) -> [SwitchOption] {
        PowerSource.allCases.flatMap { source -> [SwitchOption] in
            guard let current = settings.modes[source] else { return [] }
            return PowerMode.allCases.filter { $0 != .high || settings.supportsHigh }.map { mode in
                SwitchOption(
                    id: "\(source.rawValue):\(mode.rawValue)", title: title(mode), isSelected: mode == current,
                    section: source == .battery ? L("On battery") : L("On power adapter")
                )
            }
        }
    }

    private static func title(_ mode: PowerMode) -> String {
        switch mode {
        case .automatic: L("Automatic")
        case .low: L("Low Power")
        case .high: L("High Power")
        }
    }
}
