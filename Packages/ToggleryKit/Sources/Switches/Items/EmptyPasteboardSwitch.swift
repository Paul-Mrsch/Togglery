import AppKit
import ToggleryCore

final class EmptyPasteboardSwitch: SwitchItem {
    let id = SwitchID("emptyPasteboard")
    var title: String { L("Empty Clipboard") }
    let symbol = "clipboard"
    let kind = SwitchKind.action
    var onChange: (@MainActor () -> Void)?

    private let pasteboard: NSPasteboard
    init(pasteboard: NSPasteboard = .general) { self.pasteboard = pasteboard }

    func readState() async -> SwitchState {
        // Only looks at the kinds of data, never at the content.
        SwitchState(detail: pasteboard.types?.isEmpty ?? true ? L("Empty") : nil)
    }

    func apply(on: Bool) async throws { pasteboard.clearContents() }
}
