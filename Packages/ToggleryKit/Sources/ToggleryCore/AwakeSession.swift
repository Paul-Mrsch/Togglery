import Foundation

/// How long the Mac must stay awake. No end means until the user turns it off.
public struct AwakeSession: Equatable, Sendable {
    public let end: Date?

    public init(end: Date?) { self.end = end }

    public init(minutes: Int?, from now: Date = Date()) {
        end = minutes.map { now.addingTimeInterval(TimeInterval($0) * 60) }
    }

    public func isActive(at now: Date = Date()) -> Bool {
        end.map { $0 > now } ?? true
    }
}
