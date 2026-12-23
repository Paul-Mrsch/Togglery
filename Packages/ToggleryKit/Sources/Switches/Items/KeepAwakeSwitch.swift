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
    private static let lidOption = "lid"
    private static let lidKey = "keepAwakeWithLidClosed"

    /// Shown by `pmset -g assertions`.
    private let assertionName: String
    private let defaults: UserDefaults
    private let lid: any LidKeeper
    private let battery: @MainActor () -> BatteryStatus?
    private let checkInterval: Duration

    private var session: AwakeSession?
    private var assertion = IOPMAssertionID(kIOPMNullAssertionID)
    private var watch: Task<Void, Never>?

    init(
        assertionName: String = "Togglery: Keep Awake", defaults: UserDefaults = .standard,
        lid: any LidKeeper = HelperLidKeeper(),
        battery: @escaping @MainActor () -> BatteryStatus? = { Power.battery }, checkInterval: Duration = .seconds(30)
    ) {
        self.assertionName = assertionName
        self.defaults = defaults
        self.lid = lid
        self.battery = battery
        self.checkInterval = checkInterval
    }

    private var isActive: Bool { session?.isActive() ?? false }
    private var includesLid: Bool {
        get { defaults.bool(forKey: Self.lidKey) }
        set { defaults.set(newValue, forKey: Self.lidKey) }
    }

    func readState() async -> SwitchState {
        SwitchState(
            isOn: isActive, detail: detail,
            options: Self.durations.map { SwitchOption(id: String($0), title: Self.title(minutes: $0)) } + [
                SwitchOption(id: Self.forever, title: L("Until turned off")),
                SwitchOption(id: Self.lidOption, title: L("Also with the lid closed"), isSelected: includesLid, section: ""),
            ]
        )
    }

    private var detail: String? {
        guard isActive else { return nil }
        let end = session?.end.map { L("Until %@", $0.formatted(date: .omitted, time: .shortened)) } ?? L("Until turned off")
        return lid.isHeld ? "\(end) · \(L("lid closed too"))" : end
    }

    func apply(on: Bool) async throws {
        if on { try await start(minutes: nil) } else { try await stop() }
    }

    func select(option: String) async throws {
        guard option == Self.lidOption else { return try await start(minutes: Int(option)) }
        if includesLid {
            includesLid = false
            try await lid.release()
        } else {
            // Remembered only once it works, which first takes the user's approval.
            if isActive { try await holdLid() } else { try await lid.prepare() }
            includesLid = true
        }
    }

    private func start(minutes: Int?) async throws {
        releaseAssertion()
        // macOS drops the assertion by itself if the app quits or crashes.
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
            assertionName as CFString, &assertion
        )
        guard result == kIOReturnSuccess else {
            try await stop()
            throw SwitchError(L("macOS refused to keep the Mac awake."))
        }
        session = AwakeSession(minutes: minutes)
        startWatch()
        // If this fails, the Mac still stays awake with its lid open.
        if includesLid { try await holdLid() }
    }

    private func holdLid() async throws {
        if battery()?.isTooLowForClosedLid == true { throw SwitchError(L("The battery is too low to stay awake with the lid closed.")) }
        guard !lid.isHeld else { return }
        try await lid.hold { [weak self] in self?.onChange?() }
        // Turned off while the helper was starting.
        if !isActive { try await lid.release() }
    }

    private func stop() async throws {
        watch?.cancel()
        watch = nil
        session = nil
        releaseAssertion()
        try await lid.release()
    }

    private func releaseAssertion() {
        guard assertion != IOPMAssertionID(kIOPMNullAssertionID) else { return }
        IOPMAssertionRelease(assertion)
        assertion = IOPMAssertionID(kIOPMNullAssertionID)
    }

    /// Ends the session on time, and lets a closed Mac sleep before its battery runs out.
    private func startWatch() {
        watch?.cancel()
        watch = Task { [weak self, checkInterval] in
            while !Task.isCancelled {
                guard let self, let session = self.session else { return }
                guard session.isActive() else { break }
                if self.lid.isHeld, self.battery()?.isTooLowForClosedLid == true {
                    try? await self.lid.release()
                    self.onChange?()
                }
                // Checks the clock often, in case the Mac slept anyway.
                let remaining = session.end.map { Duration.seconds(max(0.1, $0.timeIntervalSinceNow)) }
                try? await Task.sleep(for: min(checkInterval, remaining ?? checkInterval))
            }
            guard !Task.isCancelled, let self else { return }
            try? await self.stop()
            self.onChange?()
        }
    }

    static func title(minutes: Int) -> String {
        switch minutes {
        case 60: L("1 hour")
        case let value where value % 60 == 0: L("%d hours", value / 60)
        default: L("%d minutes", minutes)
        }
    }
}

/// Keeps the Mac awake with its lid closed. Replaced in tests.
@MainActor
protocol LidKeeper: AnyObject {
    var isHeld: Bool { get }
    /// Makes sure that it will work later, without changing anything.
    func prepare() async throws
    func hold(onLost: @escaping @MainActor () -> Void) async throws
    func release() async throws
}

final class HelperLidKeeper: LidKeeper {
    private var connection: NSXPCConnection?
    private var holdID: UUID?
    var isHeld: Bool { connection != nil }

    nonisolated init() {}

    func prepare() async throws { try await HelperClient.restoreSleep(HelperClient.disableSleep()) }

    func hold(onLost: @escaping @MainActor () -> Void) async throws {
        let connection = try await HelperClient.disableSleep()
        let id = UUID()
        self.connection = connection
        holdID = id
        // The helper stopped: the next one restores normal sleep, so this is over.
        let lost: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self, self.holdID == id else { return }
                self.connection?.invalidate()
                self.connection = nil
                self.holdID = nil
                onLost()
            }
        }
        connection.interruptionHandler = lost
        connection.invalidationHandler = lost
    }

    func release() async throws {
        guard let connection else { return }
        self.connection = nil
        holdID = nil
        try await HelperClient.restoreSleep(connection)
    }
}
