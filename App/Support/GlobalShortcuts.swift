import KeyboardShortcuts
import ToggleryCore

extension SwitchID {
    var shortcutName: KeyboardShortcuts.Name { .init("switch_\(rawValue)") }
}

@MainActor
enum GlobalShortcuts {
    static func register(store: SwitchStore) {
        for item in store.items where item.kind != .picker {
            let id = item.id
            KeyboardShortcuts.onKeyUp(for: id.shortcutName) {
                Task { await OutsidePanel.activate(id, store: store) }
            }
        }
    }
}
