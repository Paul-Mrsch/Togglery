import Foundation

/// What the Control Center extension knows about a switch.
public struct ControlSwitch: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case toggle, action }

    public let id: String
    public let title: String
    public let symbol: String
    public let kind: Kind
    public let isOn: Bool
    public let isAvailable: Bool

    public init(id: String, title: String, symbol: String, kind: Kind, isOn: Bool = false, isAvailable: Bool = true) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.kind = kind
        self.isOn = isOn
        self.isAvailable = isAvailable
    }
}

/// Something the extension asks the app to do.
public struct ControlRequest: Codable, Equatable, Sendable {
    public let id: String
    /// The wanted state of a toggle. Nil runs an action.
    public let isOn: Bool?
    public let date: Date

    public init(id: String, isOn: Bool?, date: Date = Date()) {
        self.id = id
        self.isOn = isOn
        self.date = date
    }

    /// An old request, left while the app was closed, must not run when it opens.
    public func isRecent(at now: Date = Date()) -> Bool { abs(now.timeIntervalSince(date)) < 10 }
}

/// Folder shared by the app and its sandboxed extension. The app writes the states. The extension writes one file
/// for each request, which the app deletes once it is carried out.
public struct ControlLink: Sendable {
    public static let requestNotification = "\(HelperInfo.appIdentifier).control.request"

    public struct Pending: Sendable {
        public let request: ControlRequest
        fileprivate let file: URL
    }

    private let folder: URL
    public init(folder: URL) { self.folder = folder }

    public init?(group: String) {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        self.init(folder: url)
    }

    private var statesURL: URL { folder.appending(path: "states.json") }
    private var requestsURL: URL { folder.appending(path: "requests", directoryHint: .isDirectory) }

    // MARK: States

    public func readStates() -> [ControlSwitch] {
        (try? JSONDecoder().decode([ControlSwitch].self, from: Data(contentsOf: statesURL))) ?? []
    }

    public func writeStates(_ states: [ControlSwitch]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(states).write(to: statesURL, options: .atomic)
    }

    // MARK: Extension side

    /// Hands a request to the app, which `launch` opens if needed, and waits until it is carried out.
    /// Returns false, and takes the request back, when the app does not answer in time.
    public func deliver(
        _ request: ControlRequest, timeout: Duration = .seconds(8), launch: () async -> Void
    ) async throws -> Bool {
        try FileManager.default.createDirectory(at: requestsURL, withIntermediateDirectories: true)
        let file = requestsURL.appending(path: "\(UUID().uuidString).json")
        try JSONEncoder().encode(request).write(to: file, options: .atomic)
        let start = ContinuousClock.now
        await launch()
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(Self.requestNotification as CFString), nil, nil, true
        )
        while FileManager.default.fileExists(atPath: file.path) {
            guard ContinuousClock.now - start < timeout, !Task.isCancelled else {
                try? FileManager.default.removeItem(at: file)
                return false
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    // MARK: App side

    /// The waiting requests, oldest first. Those that are too old, or unreadable, are deleted.
    public func pendingRequests(at now: Date = Date()) -> [Pending] {
        let files = (try? FileManager.default.contentsOfDirectory(at: requestsURL, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let request = try? JSONDecoder().decode(ControlRequest.self, from: Data(contentsOf: file)),
                  request.isRecent(at: now) else {
                try? FileManager.default.removeItem(at: file)
                return nil
            }
            return Pending(request: request, file: file)
        }
        .sorted { $0.request.date < $1.request.date }
    }

    /// Tells the extension that the request is carried out. The states must be written first.
    public func finish(_ pending: Pending) {
        try? FileManager.default.removeItem(at: pending.file)
    }
}
