import SwiftUI
import ToggleryCore

final class LockKeyboardSwitch: SwitchItem {
    let id = SwitchID("lockKeyboard")
    var title: String { L("Lock Keyboard") }
    let symbol = "keyboard"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    /// A forgotten lock must never leave someone without a keyboard.
    private static let limit = Duration.seconds(300)

    private let lock = KeyboardLock()
    private var panel: FloatingPanel?
    private var expiry: Task<Void, Never>?

    func readState() async -> SwitchState {
        SwitchState(isOn: lock.isActive, detail: lock.isActive ? L("Unlocks by itself after 5 minutes") : nil)
    }

    func apply(on: Bool) async throws {
        guard on else { return stop() }
        guard lock.start() else {
            await Permission.accessibility.request()
            throw SwitchError(Permission.accessibility.instructions)
        }
        let panel = FloatingPanel(HStack(spacing: 14) {
            Label(L("Keyboard locked"), systemImage: "keyboard").font(.headline)
            Button(L("Unlock")) { [weak self] in self?.stop() }.buttonStyle(.borderedProminent)
        }.padding(20))
        panel.show()
        self.panel = panel
        expiry = Task { [weak self] in
            try? await Task.sleep(for: Self.limit)
            if !Task.isCancelled { self?.stop() }
        }
    }

    private func stop() {
        expiry?.cancel()
        expiry = nil
        lock.stop()
        panel?.close()
        panel = nil
        onChange?()
    }
}
