import Foundation
import Testing
import ToggleryCore
@testable import Switches

@MainActor
struct KeepAwakeTests {
    private final class FakeLid: LidKeeper {
        var isHeld = false
        var error: SwitchError?
        var onLost: (@MainActor () -> Void)?
        func prepare() async throws { if let error { throw error } }
        func hold(onLost: @escaping @MainActor () -> Void) async throws {
            if let error { throw error }
            isHeld = true
            self.onLost = onLost
        }
        func release() async throws { isHeld = false }
    }

    private final class Battery { var status = BatteryStatus(level: 80, isOnBattery: true) }

    private let defaults = UserDefaults(suiteName: "togglery.tests.\(UUID().uuidString)")!
    private let lid = FakeLid()
    private let battery = Battery()

    private func makeSwitch() -> KeepAwakeSwitch {
        KeepAwakeSwitch(defaults: defaults, lid: lid, battery: { [battery] in battery.status }, checkInterval: .milliseconds(10))
    }

    private func lidOption(_ item: KeepAwakeSwitch) async -> Bool {
        await item.readState().options.first { $0.id == "lid" }?.isSelected ?? false
    }

    @Test func lidFollowsTheSession() async throws {
        let item = makeSwitch()
        try await item.select(option: "lid")
        #expect(!lid.isHeld)
        try await item.apply(on: true)
        #expect(lid.isHeld)
        try await item.apply(on: false)
        #expect(!lid.isHeld)
        #expect(await lidOption(item))
    }

    @Test func lidCanChangeDuringASession() async throws {
        let item = makeSwitch()
        try await item.apply(on: true)
        #expect(!lid.isHeld)
        try await item.select(option: "lid")
        #expect(lid.isHeld)
        try await item.select(option: "lid")
        #expect(!lid.isHeld)
        #expect(await item.readState().isOn)
        try await item.apply(on: false)
    }

    @Test func withoutApprovalNothingIsRemembered() async throws {
        let item = makeSwitch()
        lid.error = SwitchError("approve first")
        await #expect(throws: SwitchError.self) { try await item.select(option: "lid") }
        #expect(await !lidOption(item))
    }

    @Test func lowBatteryLetsAClosedMacSleep() async throws {
        let item = makeSwitch()
        try await item.select(option: "lid")
        try await item.apply(on: true)
        battery.status = BatteryStatus(level: 10, isOnBattery: true)
        for _ in 0..<200 where lid.isHeld { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!lid.isHeld)
        #expect(await item.readState().isOn)
        try await item.apply(on: false)
        await #expect(throws: SwitchError.self) { try await item.apply(on: true) }
        #expect(!lid.isHeld)
        try await item.apply(on: false)
    }

    @Test func energyModesOfThisMac() {
        let options = EnergyModeSwitch.options(PowerSettings(pmset: "Battery Power:\n lowpowermode 1\nAC Power:\n lowpowermode 0\n"))
        #expect(options.map(\.id) == ["0:0", "0:1", "1:0", "1:1"])
        #expect(options.filter(\.isSelected).map(\.id) == ["0:1", "1:0"])
    }
}
