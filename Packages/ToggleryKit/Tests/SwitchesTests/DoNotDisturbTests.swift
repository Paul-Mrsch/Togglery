import Foundation
import Synchronization
import Testing
import ToggleryCore
@testable import Switches

@MainActor
struct DoNotDisturbTests {
    private final class Log: Sendable {
        private let entries = Mutex<[String]>([])
        var all: [String] { entries.withLock { $0 } }
        func add(_ entry: String) { entries.withLock { $0.append(entry) } }
    }

    private let defaults = UserDefaults(suiteName: "togglery.tests.\(UUID().uuidString)")!
    private let log = Log()

    private func makeSwitch(installed: Bool = true) -> DoNotDisturbSwitch {
        let log = log
        return DoNotDisturbSwitch(defaults: defaults, shortcuts: .init(
            list: { installed ? [DoNotDisturbSwitch.shortcutOn, DoNotDisturbSwitch.shortcutOff] : [] },
            run: { log.add($0) }, install: { log.add("install") }
        ))
    }

    @Test func offersTheShortcutsWhenTheyAreMissing() async {
        let item = makeSwitch(installed: false)
        await #expect(throws: SwitchError.self) { try await item.apply(on: true) }
        #expect(log.all == ["install"])
        #expect(await !item.readState().isOn)
    }

    @Test func turnsOnAndOff() async throws {
        let item = makeSwitch()
        try await item.apply(on: true)
        #expect(await item.readState().isOn)
        try await item.apply(on: false)
        #expect(await !item.readState().isOn)
        #expect(log.all == [DoNotDisturbSwitch.shortcutOn, DoNotDisturbSwitch.shortcutOff])
    }

    @Test func endsASessionThatExpiredWhileTheAppWasClosed() async throws {
        defaults.set(true, forKey: "doNotDisturbIsOn")
        defaults.set(Date(timeIntervalSinceNow: -60), forKey: "doNotDisturbEnd")
        let item = makeSwitch()
        // Called last, once the new state is saved. The log is filled before that.
        await confirmation { ended in
            await withCheckedContinuation { done in
                item.onChange = {
                    item.onChange = nil
                    ended()
                    done.resume()
                }
            }
        }
        #expect(log.all == [DoNotDisturbSwitch.shortcutOff])
        #expect(await !item.readState().isOn)
    }

    @Test func shortcutsAreInTheBundle() {
        for name in [DoNotDisturbSwitch.shortcutOn, DoNotDisturbSwitch.shortcutOff] {
            #expect(Bundle.module.url(forResource: name, withExtension: "shortcut", subdirectory: "Shortcuts") != nil)
        }
    }

    @Test func headphoneBattery() {
        #expect(HeadphonesSwitch.batteryText(left: 80, right: 75, single: nil) == L("L %d%%, R %d%%", 80, 75))
        #expect(HeadphonesSwitch.batteryText(left: nil, right: 75, single: nil) == "75 %")
        #expect(HeadphonesSwitch.batteryText(left: nil, right: nil, single: 60) == "60 %")
        #expect(HeadphonesSwitch.batteryText(left: nil, right: nil, single: nil) == nil)
    }
}
