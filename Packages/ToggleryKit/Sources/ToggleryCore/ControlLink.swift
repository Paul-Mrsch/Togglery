import Foundation

/// What the Control Center extension knows about a switch.
public struct ControlSwitch: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let symbol: String
    public let isToggle: Bool
    public var isOn: Bool

    public init(id: String, title: String, symbol: String, isToggle: Bool, isOn: Bool) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.isToggle = isToggle
        self.isOn = isOn
    }
}

/// A value the extension asks the app to apply.
public struct ControlRequest: Codable, Equatable, Sendable {
    public let id: String
    public let isOn: Bool
    public let date: Date

    public init(id: String, isOn: Bool, date: Date = Date()) {
        self.id = id
        self.isOn = isOn
        self.date = date
    }

    /// An old request, left while the app was closed, must not run when it opens.
    public func isRecent(at now: Date = Date()) -> Bool { abs(now.timeIntervalSince(date)) < 10 }
}

/// Folder shared by the app and its sandboxed extension: the app writes the states, the extension the requests.
public struct ControlLink: Sendable {
    public static let requestNotification = "com.pmareschi.togglery.control.request"

    private let folder: URL
    public init(folder: URL) { self.folder = folder }

    public init?(group: String) {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        self.init(folder: url)
    }

    private var statesURL: URL { folder.appending(path: "states.json") }
    private var requestsURL: URL { folder.appending(path: "requests", directoryHint: .isDirectory) }

    public func readStates() -> [ControlSwitch] {
        (try? JSONDecoder().decode([ControlSwitch].self, from: Data(contentsOf: statesURL))) ?? []
    }

    public func writeStates(_ states: [ControlSwitch]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(states).write(to: statesURL, options: .atomic)
    }

    public func send(_ request: ControlRequest) throws {
        try FileManager.default.createDirectory(at: requestsURL, withIntermediateDirectories: true)
        try JSONEncoder().encode(request).write(to: requestsURL.appending(path: "\(UUID().uuidString).json"), options: .atomic)
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(Self.requestNotification as CFString), nil, nil, true
        )
    }

    /// Returns the waiting requests, oldest first, and forgets them.
    public func takeRequests() -> [ControlRequest] {
        let files = (try? FileManager.default.contentsOfDirectory(at: requestsURL, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            defer { try? FileManager.default.removeItem(at: file) }
            return try? JSONDecoder().decode(ControlRequest.self, from: Data(contentsOf: file))
        }
        .sorted { $0.date < $1.date }
    }
}
