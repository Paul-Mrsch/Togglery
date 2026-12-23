import Foundation
import SystemBridge
import ToggleryCore

final class NightShiftSwitch: SwitchItem {
    let id = SwitchID("nightShift")
    let title = "Night Shift"
    let symbol = "sun.horizon"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? { didSet { observe() } }

    private var isObserving = false

    func readState() async -> SwitchState {
        guard TGNightShiftSupported() else { return SwitchState(availability: .unsupported(L("Not supported on this Mac."))) }
        return SwitchState(isOn: TGNightShiftIsOn())
    }

    func apply(on: Bool) async throws {
        guard TGNightShiftSet(on) else { throw SwitchError(L("macOS refused to change this setting.")) }
        for _ in 0..<20 where TGNightShiftIsOn() != on { try await Task.sleep(for: .milliseconds(50)) }
    }

    private func observe() {
        guard !isObserving, onChange != nil else { return }
        isObserving = true
        TGNightShiftObserve { [weak self] in
            Task { @MainActor in self?.onChange?() }
        }
    }
}

final class TrueToneSwitch: SwitchItem {
    let id = SwitchID("trueTone")
    let title = "True Tone"
    let symbol = "sun.max"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? {
        didSet {
            // macOS offers no simple way to be told, and this rarely changes elsewhere.
            timer?.cancel()
            timer = onChange == nil ? nil : Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60), tolerance: .seconds(20))
                    self?.onChange?()
                }
            }
        }
    }
    private var timer: Task<Void, Never>?

    func readState() async -> SwitchState {
        guard TGTrueToneSupported() else { return SwitchState(availability: .unsupported(L("Not supported on this Mac."))) }
        guard TGTrueToneAvailable() else { return SwitchState(availability: .unsupported(L("Not supported by this display."))) }
        return SwitchState(isOn: TGTrueToneIsOn())
    }

    func apply(on: Bool) async throws {
        guard TGTrueToneSet(on) else { throw SwitchError(L("macOS refused to change this setting.")) }
        for _ in 0..<20 where TGTrueToneIsOn() != on { try await Task.sleep(for: .milliseconds(50)) }
    }
}
