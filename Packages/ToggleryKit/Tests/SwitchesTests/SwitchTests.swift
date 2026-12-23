import AppKit
import Foundation
import Testing
import ToggleryCore
@testable import Switches

@MainActor
struct SwitchTests {
    @Test func catalogIsConsistent() {
        let items = Catalog.makeItems()
        let ids = Set(items.map(\.id))
        #expect(ids.count == items.count)
        #expect(Set(Catalog.defaultVisible).isSubset(of: ids))
        for item in items {
            #expect(NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil) != nil, "\(item.symbol)")
        }
    }

    @Test func clipboardIsEmptied() async throws {
        let pasteboard = NSPasteboard(name: .init("togglery.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.setString("secret", forType: .string)
        let item = EmptyPasteboardSwitch(pasteboard: pasteboard)
        #expect(await item.readState().detail == nil)
        try await item.apply(on: true)
        #expect(pasteboard.string(forType: .string) == nil)
        #expect(await item.readState().detail == L("Empty"))
    }

    @Test func excludedDisksAreRememberedAndNotCounted() async throws {
        let defaults = UserDefaults(suiteName: "togglery.tests.\(UUID().uuidString)")!
        let disks = ["A", "B"].map {
            Volume(id: $0, name: $0, url: URL(filePath: "/nowhere/\($0)"), isInternal: false, isEjectable: true, isLocal: true)
        }
        let item = EjectDisksSwitch(defaults: defaults) { disks }
        #expect(await item.readState().detail == L("%d disks", 2))
        try await item.select(option: "A")
        let state = await EjectDisksSwitch(defaults: defaults) { disks }.readState()
        #expect(state.detail == L("1 disk"))
        #expect(state.options.map(\.isSelected) == [false, true])
    }

    /// Compares with what macOS itself reports, not only with the switch's own state.
    @Test func keepAwakeHoldsAndReleasesARealAssertion() async throws {
        // Its own name: other tests of this process hold assertions at the same time.
        let name = "togglery.tests.\(UUID().uuidString)"
        func isHeld() async throws -> Bool {
            try await Shell.run("/usr/bin/pmset", ["-g", "assertions"]).contains(name)
        }
        let item = KeepAwakeSwitch(assertionName: name)
        try await item.select(option: "30")
        #expect(try await isHeld())
        #expect(await item.readState().isOn)
        try await item.apply(on: false)
        #expect(try await !isHeld())
        #expect(await !item.readState().isOn)
    }

    @Test func failingToolReportsItsStatus() async {
        await #expect(throws: Shell.Failure.self) { try await Shell.run("/usr/bin/false", []) }
    }

    @Test func slowToolIsStopped() async {
        let start = Date()
        await #expect(throws: Shell.Failure.self) { try await Shell.run("/bin/sleep", ["20"], timeout: 0.3) }
        #expect(Date().timeIntervalSince(start) < 5)
    }

    /// Without an answer, the screen must go back to a readable resolution.
    @Test func unansweredPromptMeansRevert() async {
        let start = Date()
        #expect(await KeepChangePrompt.ask("Test", seconds: 1) == false)
        #expect(Date().timeIntervalSince(start) < 5)
    }
}
