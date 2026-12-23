import AppKit
import KeyboardShortcuts
import Switches
import ToggleryCore

extension SwitchID {
    var shortcutName: KeyboardShortcuts.Name { .init("switch_\(rawValue)") }
}

@MainActor
enum GlobalShortcuts {
    static func register(store: SwitchStore) {
        for item in store.items {
            let id = item.id
            KeyboardShortcuts.onKeyUp(for: id.shortcutName) {
                Task { await trigger(id, store: store) }
            }
        }
    }

    /// The panel is closed at this point, so questions and errors need their own window.
    private static func trigger(_ id: SwitchID, store: SwitchStore) async {
        guard let item = store.item(id) else { return }
        if store.needsConfirmation(id), let question = item.confirmation {
            let alert = NSAlert()
            alert.messageText = item.title
            alert.informativeText = question
            alert.addButton(withTitle: L("Confirm")).hasDestructiveAction = true
            alert.addButton(withTitle: L("Cancel"))
            NSApp.activate()
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        await store.activate(id, confirmed: true)
        if let failure = store.failure, failure.id == id {
            let alert = NSAlert()
            alert.messageText = item.title
            alert.informativeText = failure.message
            NSApp.activate()
            alert.runModal()
            store.dismissFailure()
        }
    }
}
