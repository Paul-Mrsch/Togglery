import Foundation
import Observation
import SystemBridge
import ToggleryCore

@Observable
public final class DarkModeSwitch: SwitchItem {
    public enum Mode: String, CaseIterable, Sendable {
        case manual, sun, custom
    }

    public let id = SwitchID("darkMode")
    public var title: String { L("Dark Mode") }
    public let symbol = "circle.lefthalf.filled"
    public let kind = SwitchKind.toggle
    @ObservationIgnored public var onChange: (@MainActor () -> Void)? { didSet { startObserving() } }

    /// Used by the custom mode only.
    public var schedule: DailySchedule {
        didSet {
            defaults.set([schedule.start, schedule.end], forKey: Key.schedule)
            if isCustom { followSchedule(from: .distantPast) }
        }
    }
    private var isCustom: Bool {
        didSet { defaults.set(isCustom, forKey: Key.isCustom) }
    }

    private enum Key {
        static let schedule = "darkModeSchedule"
        static let isCustom = "darkModeIsCustom"
        static let appliedAt = "darkModeAppliedAt"
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.array(forKey: Key.schedule) as? [Int]
        schedule = saved.flatMap { $0.count == 2 ? DailySchedule(start: $0[0], end: $0[1]) : nil }
            ?? DailySchedule(start: 20 * 60, end: 7 * 60)
        isCustom = defaults.bool(forKey: Key.isCustom)
    }

    public var mode: Mode { isCustom ? .custom : TGAppearanceIsAutomatic() ? .sun : .manual }

    public func readState() async -> SwitchState {
        guard TGAppearanceSupported() else {
            return SwitchState(availability: .unsupported(L("This version of macOS does not allow it.")))
        }
        let mode = mode
        let titles: [Mode: String] = [
            .manual: L("Change manually"), .sun: L("From sunset to sunrise"), .custom: L("At set times"),
        ]
        return SwitchState(
            isOn: TGAppearanceIsDark(), detail: detail(mode),
            options: Mode.allCases.map { SwitchOption(id: $0.rawValue, title: titles[$0] ?? "", isSelected: $0 == mode) }
        )
    }

    private func detail(_ mode: Mode) -> String? {
        switch mode {
        case .manual: nil
        case .sun: L("Automatic")
        case .custom: schedule.nextChange(after: Date()).map { L("Until %@", $0.formatted(date: .omitted, time: .shortened)) }
        }
    }

    /// In the custom mode, a manual change lasts until the next set time.
    public func apply(on: Bool) async throws {
        TGAppearanceSetDark(on)
        for _ in 0..<20 where TGAppearanceIsDark() != on { try await Task.sleep(for: .milliseconds(50)) }
    }

    public func select(option: String) async throws {
        guard let mode = Mode(rawValue: option) else { return }
        TGAppearanceSetAutomatic(mode == .sun)
        isCustom = mode == .custom
        if isCustom { followSchedule(from: .distantPast) } else { timer?.cancel() }
    }

    // MARK: Schedule

    private func startObserving() {
        guard observer == nil, onChange != nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(
            forName: .init("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
        if isCustom { followSchedule(from: defaults.object(forKey: Key.appliedAt) as? Date ?? .distantPast) }
    }

    /// Changes the appearance when a set time has passed since `date`, even if the Mac slept or the app was closed.
    private func followSchedule(from date: Date) {
        timer?.cancel()
        timer = Task { [weak self] in
            var appliedAt = date
            while !Task.isCancelled {
                guard let schedule = self?.schedule else { return }
                let now = Date()
                if let change = schedule.previousChange(before: now), change > appliedAt {
                    TGAppearanceSetDark(schedule.contains(now))
                    appliedAt = now
                    self?.defaults.set(now, forKey: Key.appliedAt)
                }
                let wait = schedule.nextChange(after: now).map { $0.timeIntervalSince(now) } ?? 60
                try? await Task.sleep(for: .seconds(max(1, min(60, wait))))
            }
        }
    }
}
