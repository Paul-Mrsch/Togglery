import Foundation
import IOKit.pwr_mgt
import ToggleryCore

final class KeepAwakeSwitch: SwitchItem {
    let id = SwitchID("keepAwake")
    var title: String { L("Keep Awake") }
    let symbol = "cup.and.saucer"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)?

    private static let durations = [5, 30, 60, 120, 300, 480]
    private static let forever = "forever"

    private var session: AwakeSession?
    private var assertion = IOPMAssertionID(kIOPMNullAssertionID)
    private var expiry: Task<Void, Never>?

    func readState() async -> SwitchState {
        let isOn = session?.isActive() ?? false
        let detail = !isOn ? nil : session?.end.map { L("Until %@", $0.formatted(date: .omitted, time: .shortened)) } ?? L("Until turned off")
        return SwitchState(
            isOn: isOn, detail: detail,
            options: Self.durations.map { SwitchOption(id: String($0), title: Self.title(minutes: $0)) }
                + [SwitchOption(id: Self.forever, title: L("Until turned off"))]
        )
    }

    func apply(on: Bool) async throws {
        if on { try start(minutes: nil) } else { stop() }
    }

    func select(option: String) async throws { try start(minutes: Int(option)) }

    private func start(minutes: Int?) throws {
        stop()
        // macOS drops the assertion by itself if the app quits or crashes.
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Togglery: Keep Awake" as CFString, &assertion
        )
        guard result == kIOReturnSuccess else { throw SwitchError(L("macOS refused to keep the Mac awake.")) }
        let session = AwakeSession(minutes: minutes)
        self.session = session
        guard let end = session.end else { return }
        expiry = Task { [weak self] in
            // Checks the clock again after waking, in case the Mac slept anyway.
            while !Task.isCancelled, session.isActive() {
                try? await Task.sleep(for: .seconds(max(0.1, min(30, end.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled else { return }
            self?.stop()
            self?.onChange?()
        }
    }

    private func stop() {
        expiry?.cancel()
        expiry = nil
        session = nil
        guard assertion != IOPMAssertionID(kIOPMNullAssertionID) else { return }
        IOPMAssertionRelease(assertion)
        assertion = IOPMAssertionID(kIOPMNullAssertionID)
    }

    static func title(minutes: Int) -> String {
        switch minutes {
        case 60: L("1 hour")
        case let value where value % 60 == 0: L("%d hours", value / 60)
        default: L("%d minutes", minutes)
        }
    }
}
