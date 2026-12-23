import AppKit
import ToggleryCore

/// macOS has no public way to change Focus, except the Shortcuts app. Togglery comes with two shortcuts
/// that the user adds once. The state is the last one Togglery asked for.
final class DoNotDisturbSwitch: SwitchItem {
    let id = SwitchID("doNotDisturb")
    var title: String { L("Do Not Disturb") }
    let symbol = "moon"
    let kind = SwitchKind.toggle
    var onChange: (@MainActor () -> Void)? { didSet { resumeSession() } }

    nonisolated static let shortcutOn = "Togglery DND On"
    nonisolated static let shortcutOff = "Togglery DND Off"
    private static let durations = [30, 60, 120, 480]
    private static let forever = "forever"

    private enum Key {
        static let isOn = "doNotDisturbIsOn"
        static let end = "doNotDisturbEnd"
    }

    /// Runs a shortcut by its name, or lists the names. Replaced in tests.
    struct Shortcuts: Sendable {
        var list: @Sendable () async throws -> Set<String>
        var run: @Sendable (String) async throws -> Void
        var install: @MainActor @Sendable () -> Void

        static let system = Shortcuts(
            list: { Set(try await Shell.run("/usr/bin/shortcuts", ["list"]).split(separator: "\n").map(String.init)) },
            run: { try await Shell.run("/usr/bin/shortcuts", ["run", $0]) },
            install: {
                for name in [shortcutOn, shortcutOff] {
                    if let url = Bundle.module.url(forResource: name, withExtension: "shortcut", subdirectory: "Shortcuts") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        )
    }

    private let defaults: UserDefaults
    private let shortcuts: Shortcuts
    private var expiry: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, shortcuts: Shortcuts = .system) {
        self.defaults = defaults
        self.shortcuts = shortcuts
    }

    private var isOn: Bool { defaults.bool(forKey: Key.isOn) }
    private var end: Date? { defaults.object(forKey: Key.end) as? Date }

    func readState() async -> SwitchState {
        SwitchState(
            isOn: isOn,
            detail: isOn ? end.map { L("Until %@", $0.formatted(date: .omitted, time: .shortened)) } ?? L("Until turned off") : nil,
            options: Self.durations.map { SwitchOption(id: String($0), title: KeepAwakeSwitch.title(minutes: $0)) }
                + [SwitchOption(id: Self.forever, title: L("Until turned off"))]
        )
    }

    func apply(on: Bool) async throws {
        if on { try await turnOn(minutes: nil) } else { try await turnOff() }
    }

    func select(option: String) async throws { try await turnOn(minutes: Int(option)) }

    private func turnOn(minutes: Int?) async throws {
        try await run(Self.shortcutOn)
        defaults.set(true, forKey: Key.isOn)
        defaults.set(AwakeSession(minutes: minutes).end, forKey: Key.end)
        scheduleEnd()
    }

    private func turnOff() async throws {
        expiry?.cancel()
        try await run(Self.shortcutOff)
        defaults.set(false, forKey: Key.isOn)
        defaults.removeObject(forKey: Key.end)
    }

    private func run(_ name: String) async throws {
        guard let names = try? await shortcuts.list() else { throw SwitchError(L("%@ did not respond as expected.", L("Shortcuts"))) }
        guard names.isSuperset(of: [Self.shortcutOn, Self.shortcutOff]) else {
            shortcuts.install()
            throw SwitchError(L("Add the two shortcuts that just opened, then try again. This is only needed once."))
        }
        do { try await shortcuts.run(name) } catch {
            throw SwitchError(L("%@ did not respond as expected.", L("Shortcuts")))
        }
    }

    /// Ends on time even when the app was closed in the meantime.
    private func resumeSession() {
        if onChange != nil, expiry == nil, isOn { scheduleEnd() }
    }

    private func scheduleEnd() {
        expiry?.cancel()
        guard let end else { return }
        expiry = Task { [weak self] in
            while !Task.isCancelled, end > Date() {
                try? await Task.sleep(for: .seconds(max(0.1, min(30, end.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled, let self else { return }
            // Detached from this task, which turning off cancels.
            Task {
                try? await self.turnOff()
                self.onChange?()
            }
        }
    }
}
