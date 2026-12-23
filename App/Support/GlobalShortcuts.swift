import KeyboardShortcuts
import ToggleryCore

extension SwitchID {
    var shortcutName: KeyboardShortcuts.Name { .init("switch_\(rawValue)") }
}

@MainActor
enum GlobalShortcuts {
    private static var registered: Set<SwitchID> = []

    /// Called again when the list of switches changes.
    static func register(store: SwitchStore) {
        let ids = Set(store.items.filter { $0.kind != .picker }.map(\.id))
        for id in ids.subtracting(registered) {
            KeyboardShortcuts.onKeyUp(for: id.shortcutName) {
                Task { await OutsidePanel.activate(id, store: store) }
            }
        }
        for id in registered.subtracting(ids) {
            KeyboardShortcuts.removeHandler(for: id.shortcutName)
            // Gives the keys back to other apps.
            KeyboardShortcuts.setShortcut(nil, for: id.shortcutName)
        }
        registered = ids
    }
}
