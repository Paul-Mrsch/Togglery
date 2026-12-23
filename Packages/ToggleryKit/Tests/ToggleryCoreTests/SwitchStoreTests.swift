import Foundation
import Testing
@testable import ToggleryCore

@MainActor
private final class FakeSwitch: SwitchItem {
    let id: SwitchID
    var title: String { id.rawValue }
    let symbol = "circle"
    let kind: SwitchKind
    var confirmation: String?
    var onChange: (@MainActor () -> Void)?
    var isOn = false
    var error: SwitchError?
    var availability = SwitchAvailability.available
    var applied: [Bool] = []
    var selected: [String] = []
    var levels: [Double] = []

    init(_ id: String, kind: SwitchKind = .toggle) {
        self.id = SwitchID(id)
        self.kind = kind
    }

    func readState() async -> SwitchState { SwitchState(isOn: isOn, availability: availability) }
    func apply(on: Bool) async throws {
        applied.append(on)
        if let error { throw error }
        isOn = on
    }
    func select(option: String) async throws { selected.append(option) }
    func setLevel(_ level: Double) async throws {
        if let error { throw error }
        levels.append(level)
    }
}

@MainActor
struct SwitchStoreTests {
    private let defaults: UserDefaults
    private let a = FakeSwitch("a"), b = FakeSwitch("b"), c = FakeSwitch("c", kind: .action)

    init() {
        defaults = UserDefaults(suiteName: "togglery.tests.\(UUID().uuidString)")!
    }

    private func makeStore() -> SwitchStore {
        SwitchStore(items: [a, b, c], defaultVisible: [a.id, b.id], defaults: defaults)
    }

    @Test func togglingFlipsTheRealState() async {
        let store = makeStore()
        // Changed outside of the app after the store was created.
        a.isOn = true
        await store.activate(a.id)
        #expect(a.applied == [false])
        #expect(store.state(a.id).isOn == false)
    }

    @Test func failureKeepsTheRealStateAndExplains() async {
        let store = makeStore()
        a.error = SwitchError("nope")
        await store.activate(a.id)
        #expect(store.state(a.id).isOn == false)
        #expect(store.failure == .init(id: a.id, message: "nope"))
        #expect(store.busy.isEmpty)
    }

    @Test func unsupportedSwitchIsNeverApplied() async {
        let store = makeStore()
        a.availability = .unsupported("missing")
        await store.activate(a.id)
        #expect(a.applied.isEmpty)
        #expect(store.failure?.message == "missing")
    }

    @Test func confirmationIsRequiredOnce() async {
        let store = makeStore()
        c.confirmation = "Sure?"
        await store.activate(c.id)
        #expect(c.applied.isEmpty)
        #expect(store.pendingConfirmation == c.id)
        await store.activate(c.id, confirmed: true)
        #expect(c.applied == [true])
        #expect(store.pendingConfirmation == nil)
    }

    @Test func confirmationCanBeTurnedOff() async {
        let store = makeStore()
        c.confirmation = "Sure?"
        store.asksConfirmation = false
        await store.activate(c.id)
        #expect(c.applied == [true])
    }

    @Test func customizationIsSaved() {
        let store = makeStore()
        store.setVisible(true, c.id)
        store.move(from: IndexSet(integer: 2), to: 0)
        store.setVisible(false, a.id)
        store.layout = .grid
        let reloaded = makeStore()
        #expect(reloaded.visibleIDs == [c.id, b.id])
        #expect(reloaded.layout == .grid)
        #expect(reloaded.hiddenItems.map(\.id) == [a.id])
    }

    @Test func movingDownFollowsSwiftUIConvention() {
        let store = makeStore()
        store.setVisible(true, c.id)
        store.move(from: IndexSet(integer: 0), to: 2)
        #expect(store.visibleIDs == [b.id, a.id, c.id])
    }

    @Test func unknownAndDuplicateSavedSwitchesAreDropped() {
        defaults.set(["gone", "b", "b"], forKey: "visibleSwitches")
        #expect(makeStore().visibleIDs == [b.id])
    }

    @Test func outsideChangeRefreshesTheState() async throws {
        let store = makeStore()
        a.isOn = true
        a.onChange?()
        for _ in 0..<100 where !store.state(a.id).isOn { try await Task.sleep(for: .milliseconds(5)) }
        #expect(store.state(a.id).isOn)
    }

    @Test func levelStaysInRangeAndReportsFailures() async {
        let store = makeStore()
        for level in [-1, 0.4, 2] { await store.setLevel(level, for: a.id) }
        #expect(a.levels == [0, 0.4, 1])
        a.error = SwitchError("unplugged")
        await store.setLevel(0.5, for: a.id)
        #expect(store.failure?.message == "unplugged")
    }

    @Test func listOfSwitchesCanChange() async {
        let store = makeStore(), d = FakeSwitch("d")
        store.move(from: [1], to: 0)
        d.isOn = true
        store.setItems([a, c, d])
        // The order is kept, and the new one comes last.
        #expect(store.visibleIDs == [a.id, d.id])
        #expect(b.onChange == nil && d.onChange != nil)
        for _ in 0..<100 where !store.state(d.id).isOn { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(store.state(d.id).isOn)
        #expect(SwitchStore(items: [a, b, c, d], defaultVisible: [], defaults: defaults).visibleIDs == [a.id, d.id])
        // Hidden ones stay hidden.
        store.setVisible(false, d.id)
        store.setItems([a, d])
        #expect(store.visibleIDs == [a.id])
    }
}
