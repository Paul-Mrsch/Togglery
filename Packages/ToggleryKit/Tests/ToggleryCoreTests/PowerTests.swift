import Foundation
import Synchronization
import Testing
@testable import ToggleryCore

struct PowerSettingsTests {
    private let air = "Battery Power:\n Sleep On Power Button 1\n lowpowermode         1\n sleep                1\nAC Power:\n lowpowermode         0\n displaysleep         10\n"
    private let pro = "Battery Power:\n powermode            0\n lowpowermode         0\nAC Power:\n lowpowermode         0\n powermode            2\n"

    @Test func readsEachSource() {
        let settings = PowerSettings(pmset: air)
        #expect(settings.modes == [.battery: .low, .adapter: .automatic])
        #expect(!settings.supportsHigh)
    }

    @Test func readsHighPower() {
        let settings = PowerSettings(pmset: pro)
        #expect(settings.modes == [.battery: .automatic, .adapter: .high])
        #expect(settings.supportsHigh)
    }

    @Test func buildsOnlyKnownCommands() {
        #expect(PowerSettings(pmset: air).arguments(setting: .low, on: .battery) == ["-b", "lowpowermode", "1"])
        #expect(PowerSettings(pmset: air).arguments(setting: .high, on: .adapter) == nil)
        #expect(PowerSettings(pmset: pro).arguments(setting: .high, on: .adapter) == ["-c", "powermode", "2"])
        // A desktop Mac has no battery settings.
        #expect(PowerSettings(pmset: "AC Power:\n lowpowermode 0\n").arguments(setting: .low, on: .battery) == nil)
        #expect(PowerSettings(pmset: "").modes.isEmpty)
    }

    @Test func lowBatteryOnlyMattersWhenUnplugged() {
        #expect(BatteryStatus(level: 10, isOnBattery: true).isTooLowForClosedLid)
        #expect(!BatteryStatus(level: 11, isOnBattery: true).isTooLowForClosedLid)
        #expect(!BatteryStatus(level: 3, isOnBattery: false).isTooLowForClosedLid)
    }
}

struct SleepGuardTests {
    private final class FakeSystem: Sendable {
        let disabled = Mutex(false)
        let refuses = Mutex(false)
        var system: SleepGuard.System {
            .init(isSleepDisabled: { self.disabled.withLock { $0 } }, setSleepDisabled: { value in
                guard !self.refuses.withLock({ $0 }) else { return false }
                self.disabled.withLock { $0 = value }
                return true
            })
        }
        var isDisabled: Bool { disabled.withLock { $0 } }
    }

    private let fake = FakeSystem()
    private let marker = FileManager.default.temporaryDirectory.appending(path: "togglery-\(UUID().uuidString)")
    private var hasMarker: Bool { FileManager.default.fileExists(atPath: marker.path) }

    @Test func lastHolderRestoresSleep() {
        let guardian = SleepGuard(marker: marker, system: fake.system)
        let first = UUID(), second = UUID()
        #expect(guardian.acquire(first))
        #expect(guardian.acquire(second))
        guardian.release(first)
        #expect(fake.isDisabled)
        guardian.release(second)
        #expect(!fake.isDisabled)
        #expect(!hasMarker)
    }

    @Test func nextHelperRestoresSleepAfterACrash() {
        #expect(SleepGuard(marker: marker, system: fake.system).acquire(UUID()))
        #expect(fake.isDisabled)
        // The first one is gone without releasing.
        #expect(SleepGuard(marker: marker, system: fake.system).recover())
        #expect(!fake.isDisabled)
        #expect(!hasMarker)
    }

    @Test func anotherToolsChoiceIsLeftAlone() {
        fake.disabled.withLock { $0 = true }
        let guardian = SleepGuard(marker: marker, system: fake.system)
        let holder = UUID()
        #expect(guardian.acquire(holder))
        guardian.release(holder)
        #expect(guardian.recover())
        #expect(fake.isDisabled)
    }

    @Test func failedRestoreIsTriedAgain() {
        let guardian = SleepGuard(marker: marker, system: fake.system)
        let holder = UUID()
        #expect(guardian.acquire(holder))
        fake.refuses.withLock { $0 = true }
        #expect(!guardian.release(holder))
        #expect(!guardian.recover())
        #expect(hasMarker)
        fake.refuses.withLock { $0 = false }
        #expect(guardian.recover())
        #expect(!fake.isDisabled)
    }
}
