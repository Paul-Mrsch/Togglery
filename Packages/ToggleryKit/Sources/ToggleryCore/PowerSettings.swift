import Foundation

public enum PowerSource: Int, CaseIterable, Sendable {
    case battery, adapter

    /// `pmset`'s option for this source.
    var flag: String { self == .battery ? "-b" : "-c" }
    fileprivate var header: String { self == .battery ? "Battery Power:" : "AC Power:" }
}

public enum PowerMode: Int, CaseIterable, Sendable {
    case automatic, low, high
}

/// The energy modes, as `pmset -g custom` prints them. macOS keeps one for the battery and one for the adapter.
public struct PowerSettings: Equatable, Sendable {
    public private(set) var modes: [PowerSource: PowerMode] = [:]
    /// Macs with a High Power mode name this setting differently.
    public private(set) var supportsHigh = false

    public init(pmset text: String) {
        var source: PowerSource?
        for line in text.split(separator: "\n") {
            if let header = PowerSource.allCases.first(where: { line.hasPrefix($0.header) }) { source = header; continue }
            let words = line.split(separator: " ")
            guard let source, words.count == 2, let mode = Int(words[1]).flatMap(PowerMode.init) else { continue }
            switch words[0] {
            case "powermode":
                supportsHigh = true
                modes[source] = mode
            case "lowpowermode": modes[source] = modes[source] ?? mode
            default: break
            }
        }
    }

    /// The arguments that change a mode, or nil when this Mac cannot do it.
    public func arguments(setting mode: PowerMode, on source: PowerSource) -> [String]? {
        guard modes[source] != nil, mode != .high || supportsHigh else { return nil }
        return [source.flag, supportsHigh ? "powermode" : "lowpowermode", String(mode.rawValue)]
    }
}

public struct BatteryStatus: Equatable, Sendable {
    public let level: Int
    public let isOnBattery: Bool

    public init(level: Int, isOnBattery: Bool) {
        self.level = level
        self.isOnBattery = isOnBattery
    }

    /// With the lid closed nobody sees the low battery warning, so macOS must be allowed to sleep again.
    public var isTooLowForClosedLid: Bool { isOnBattery && level <= 10 }
}
