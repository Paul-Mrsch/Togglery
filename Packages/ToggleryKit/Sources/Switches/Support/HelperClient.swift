import Foundation
import ServiceManagement
import Synchronization
import ToggleryCore

/// Talks to the administrator helper, which macOS runs only once the user has allowed it.
@MainActor
enum HelperClient {
    typealias Reply = @Sendable (Bool) -> Void
    private enum Answer { case done, refused, unreachable }

    private static var service: SMAppService { .daemon(plistName: HelperInfo.plistName) }

    static func setPowerMode(_ mode: PowerMode, on source: PowerSource) async throws {
        let connection = try await open { helper, reply in
            helper.setPowerMode(mode.rawValue, source: source.rawValue, reply: reply)
        }
        connection.invalidate()
    }

    /// Keeps the Mac awake with its lid closed for as long as the returned connection is open.
    static func disableSleep() async throws -> NSXPCConnection {
        try await open { helper, reply in helper.setSleepDisabled(true, reply: reply) }
    }

    /// Closing the connection would be enough, but this waits until normal sleep is back.
    static func restoreSleep(_ connection: NSXPCConnection) async throws {
        defer { connection.invalidate() }
        let answer = await call(connection) { helper, reply in helper.setSleepDisabled(false, reply: reply) }
        // When it cannot be reached, the helper restores sleep by itself.
        if answer == .refused { throw SwitchError(L("macOS refused to change this setting.")) }
    }

    /// Makes a first call, and returns its connection once the helper has accepted.
    private static func open(_ body: @escaping (any HelperProtocol, @escaping Reply) -> Void) async throws -> NSXPCConnection {
        try prepare()
        for isRetry in [false, true] {
            let connection = try connect()
            switch await call(connection, body) {
            case .done: return connection
            case .refused:
                connection.invalidate()
                throw SwitchError(L("macOS refused to change this setting."))
            case .unreachable:
                connection.invalidate()
                // After an update or a move of the app, macOS may still point to the previous helper.
                if !isRetry { try? await service.unregister(); try prepare() }
            }
        }
        throw SwitchError(L("The administrator helper did not respond."))
    }

    private static func prepare() throws {
        if service.status == .enabled { return }
        // Fails while the user has not allowed it yet, which the status below tells more precisely.
        try? service.register()
        switch service.status {
        case .enabled: return
        case .requiresApproval:
            SMAppService.openSystemSettingsLoginItems()
            throw SwitchError(L("Allow Togglery in System Settings › General › Login Items, then try again."))
        default: throw SwitchError(L("The administrator helper could not be installed."))
        }
    }

    private static func connect() throws -> NSXPCConnection {
        guard let team = HelperInfo.currentTeam else { throw SwitchError(L("The administrator helper could not be installed.")) }
        let connection = NSXPCConnection(machServiceName: HelperInfo.machService, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: (any HelperProtocol).self)
        connection.setCodeSigningRequirement(HelperInfo.requirement(identifier: HelperInfo.machService, team: team))
        connection.resume()
        return connection
    }

    private static func call(
        _ connection: NSXPCConnection, _ body: (any HelperProtocol, @escaping Reply) -> Void
    ) async -> Answer {
        await withCheckedContinuation { continuation in
            let pending = Pending(continuation)
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) { pending.finish(.unreachable) }
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in pending.finish(.unreachable) }
            guard let helper = proxy as? any HelperProtocol else { return pending.finish(.unreachable) }
            body(helper) { pending.finish($0 ? .done : .refused) }
        }
    }

    /// Answers exactly once, whichever comes first: the reply, an error, or the time limit.
    private final class Pending: Sendable {
        private let continuation: Mutex<CheckedContinuation<Answer, Never>?>
        init(_ continuation: CheckedContinuation<Answer, Never>) { self.continuation = Mutex(continuation) }
        func finish(_ answer: Answer) {
            continuation.withLock { value in
                value?.resume(returning: answer)
                value = nil
            }
        }
    }
}
