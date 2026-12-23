import AppKit
import Switches
import ToggleryCore

/// Uses a switch from a keyboard shortcut or Control Center. The panel is closed at this point, so questions
/// and errors need their own window.
@MainActor
enum OutsidePanel {
    static func activate(_ id: SwitchID, store: SwitchStore) async {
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
        showFailure(of: id, store: store)
    }

    static func showFailure(of id: SwitchID, store: SwitchStore) {
        guard let failure = store.failure, failure.id == id, let item = store.item(id) else { return }
        store.dismissFailure()
        let alert = NSAlert()
        alert.messageText = item.title
        alert.informativeText = failure.message
        NSApp.activate()
        alert.runModal()
    }
}
