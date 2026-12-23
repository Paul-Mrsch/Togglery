import Foundation

public struct Volume: Equatable, Sendable, Identifiable {
    /// The volume's UUID when it has one, otherwise its path.
    public let id: String
    public let name: String
    public let url: URL
    public let isInternal: Bool
    public let isEjectable: Bool
    public let isLocal: Bool

    public init(id: String, name: String, url: URL, isInternal: Bool, isEjectable: Bool, isLocal: Bool) {
        self.id = id
        self.name = name
        self.url = url
        self.isInternal = isInternal
        self.isEjectable = isEjectable
        self.isLocal = isLocal
    }

    /// External drives, cards and disk images. Never the system disk or a network share.
    public var canBeEjected: Bool {
        isLocal && url.path != "/" && (isEjectable || !isInternal)
    }
}
