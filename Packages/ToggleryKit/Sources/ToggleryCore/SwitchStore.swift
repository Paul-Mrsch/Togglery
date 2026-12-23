import Foundation
import Observation

public enum PanelLayout: String, CaseIterable, Sendable {
    case list, grid
}

/// Holds every switch, its last known state, and the user's selection and order.
@MainActor
@Observable
public final class SwitchStore {
    public struct Failure: Equatable, Sendable {
        public let id: SwitchID
        public let message: String
    }

    public private(set) var items: [any SwitchItem]
    public private(set) var states: [SwitchID: SwitchState] = [:]
    public private(set) var busy: Set<SwitchID> = []
    public private(set) var failure: Failure?
    public private(set) var pendingConfirmation: SwitchID?
    /// Switches shown in the panel, in the user's order.
    public private(set) var visibleIDs: [SwitchID]

    public var layout: PanelLayout {
        didSet { defaults.set(layout.rawValue, forKey: Key.layout) }
    }
    public var asksConfirmation: Bool {
        didSet { defaults.set(asksConfirmation, forKey: Key.asksConfirmation) }
    }

    private enum Key {
        static let visible = "visibleSwitches"
        static let layout = "panelLayout"
        static let asksConfirmation = "asksConfirmation"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public init(items: [any SwitchItem], defaultVisible: [SwitchID], defaults: UserDefaults = .standard) {
        self.items = items
        self.defaults = defaults
        let known = Set(items.map(\.id))
        let saved = defaults.stringArray(forKey: Key.visible)?.map { SwitchID($0) }
        var seen = Set<SwitchID>()
        visibleIDs = (saved ?? defaultVisible).filter { known.contains($0) && seen.insert($0).inserted }
        layout = defaults.string(forKey: Key.layout).flatMap(PanelLayout.init) ?? .list
        asksConfirmation = defaults.object(forKey: Key.asksConfirmation) as? Bool ?? true
        items.forEach(watch)
    }

    private func watch(_ item: any SwitchItem) {
        let id = item.id
        item.onChange = { [weak self] in
            Task { await self?.refresh(id) }
        }
    }

    /// Replaces the list of switches. The new ones are added at the end of the panel.
    public func setItems(_ new: [any SwitchItem]) {
        let old = Set(items.map(\.id)), kept = Set(new.map(\.id))
        for item in items where !kept.contains(item.id) {
            item.onChange = nil
            states[item.id] = nil
        }
        items = new
        let added = new.filter { !old.contains($0.id) }
        added.forEach(watch)
        visibleIDs = visibleIDs.filter(kept.contains) + added.map(\.id)
        saveVisible()
        Task { await refresh(added.map(\.id)) }
    }

    public func item(_ id: SwitchID) -> (any SwitchItem)? { items.first { $0.id == id } }
    public func state(_ id: SwitchID) -> SwitchState { states[id] ?? SwitchState() }
    public var visibleItems: [any SwitchItem] { visibleIDs.compactMap(item) }
    public var hiddenItems: [any SwitchItem] { items.filter { !visibleIDs.contains($0.id) } }

    // MARK: State

    public func refreshVisible() async { await refresh(visibleIDs) }
    public func refreshAll() async { await refresh(items.map(\.id)) }

    private func refresh(_ ids: [SwitchID]) async {
        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask { await self.refresh(id) }
            }
        }
    }

    public func refresh(_ id: SwitchID) async {
        guard let item = item(id) else { return }
        let state = await item.readState()
        if states[id] != state { states[id] = state }
    }

    // MARK: Actions

    /// Whether running this switch now needs the user's go-ahead first.
    public func needsConfirmation(_ id: SwitchID) -> Bool {
        asksConfirmation && item(id)?.confirmation != nil
    }

    /// Flips a toggle or runs an action. Without `confirmed`, a switch that needs it only becomes pending.
    public func activate(_ id: SwitchID, confirmed: Bool = false) async {
        guard let item = item(id), item.kind != .picker else { return }
        if needsConfirmation(id), !confirmed {
            pendingConfirmation = id
            return
        }
        pendingConfirmation = nil
        await run(item) {
            // The state may have changed elsewhere since the last read.
            let isOn = item.kind == .toggle ? await item.readState().isOn : false
            try await item.apply(on: !isOn)
        }
    }

    public func select(_ option: String, for id: SwitchID) async {
        guard let item = item(id) else { return }
        await run(item) { try await item.select(option: option) }
    }

    /// Not held back by `busy`, unlike other actions: every position of the slider counts.
    public func setLevel(_ level: Double, for id: SwitchID) async {
        guard let item = item(id) else { return }
        do {
            try await item.setLevel(min(1, max(0, level)))
        } catch {
            failure = Failure(id: id, message: error.localizedDescription)
        }
        await refresh(id)
    }

    public func cancelConfirmation() { pendingConfirmation = nil }
    public func dismissFailure() { failure = nil }

    private func run(_ item: any SwitchItem, _ work: () async throws -> Void) async {
        // Ignores a second click while the first is still running.
        guard busy.insert(item.id).inserted else { return }
        defer { busy.remove(item.id) }
        failure = nil
        await item.prepare()
        if case .unsupported(let reason) = await item.readState().availability {
            failure = Failure(id: item.id, message: reason)
            return
        }
        do {
            try await work()
        } catch {
            failure = Failure(id: item.id, message: error.localizedDescription)
        }
        await refresh(item.id)
    }

    // MARK: Customization

    public func setVisible(_ visible: Bool, _ id: SwitchID) {
        guard item(id) != nil, visible != visibleIDs.contains(id) else { return }
        if visible { visibleIDs.append(id) } else { visibleIDs.removeAll { $0 == id } }
        saveVisible()
    }

    /// Same convention as SwiftUI's `onMove`: `destination` is an index in the list before the move.
    public func move(from source: IndexSet, to destination: Int) {
        let moved = source.map { visibleIDs[$0] }
        let insertion = destination - source.count(in: 0..<destination)
        visibleIDs.removeAll { moved.contains($0) }
        visibleIDs.insert(contentsOf: moved, at: insertion)
        saveVisible()
    }

    private func saveVisible() {
        defaults.set(visibleIDs.map(\.rawValue), forKey: Key.visible)
    }
}
