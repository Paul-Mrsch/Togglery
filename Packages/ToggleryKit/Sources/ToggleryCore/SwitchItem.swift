import Foundation

public struct SwitchID: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

public enum SwitchKind: Sendable {
    /// Has an on/off state.
    case toggle
    /// Runs once.
    case action
    /// Only offers a choice between its options.
    case picker
}

public enum SwitchAvailability: Equatable, Sendable {
    case available
    /// Cannot work on this Mac; the text says why.
    case unsupported(String)
}

/// An entry in a switch's submenu.
public struct SwitchOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let isSelected: Bool
    /// Options with the same section are shown together, under its name.
    public let section: String?

    public init(id: String, title: String, isSelected: Bool = false, section: String? = nil) {
        self.id = id
        self.title = title
        self.isSelected = isSelected
        self.section = section
    }
}

public struct SwitchState: Equatable, Sendable {
    public var isOn: Bool
    public var detail: String?
    public var availability: SwitchAvailability
    public var options: [SwitchOption]
    /// From 0 to 1, for a switch that also has a slider. Nil when it cannot be changed for now.
    public var level: Double?
    /// Whether the level has no effect for now, as when the sound is muted.
    public var isLevelIdle = false

    public init(
        isOn: Bool = false, detail: String? = nil,
        availability: SwitchAvailability = .available, options: [SwitchOption] = [], level: Double? = nil, isLevelIdle: Bool = false
    ) {
        self.isOn = isOn
        self.detail = detail
        self.availability = availability
        self.options = options
        self.level = level
        self.isLevelIdle = isLevelIdle
    }
}

/// A failure whose text is ready to show to the user.
public struct SwitchError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// The list, the grid and the keyboard shortcuts all work from this protocol.
@MainActor
public protocol SwitchItem: AnyObject {
    var id: SwitchID { get }
    var title: String { get }
    var symbol: String { get }
    var kind: SwitchKind { get }
    /// The name of the slider shown in the panel for `SwitchState.level`. Nil without a slider.
    var levelTitle: String? { get }
    /// Asked before running, for actions that cannot be undone.
    var confirmation: String? { get }
    /// Called by the switch when its state changes outside of a user action.
    var onChange: (@MainActor () -> Void)? { get set }

    /// Waits until the switch can be used, for one that depends on a connection.
    func prepare() async
    /// Reads the real system state. Must never trigger a permission prompt.
    func readState() async -> SwitchState
    /// `on` is ignored by actions.
    func apply(on: Bool) async throws
    func select(option: String) async throws
    /// Called many times while the slider moves, so it must be quick.
    func setLevel(_ level: Double) async throws
}

extension SwitchItem {
    public var confirmation: String? { nil }
    public var levelTitle: String? { nil }
    public var hasLevel: Bool { levelTitle != nil }
    public func prepare() async {}
    public func select(option: String) async throws {}
    public func setLevel(_ level: Double) async throws {}
}
