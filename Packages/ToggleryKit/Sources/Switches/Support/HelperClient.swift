import Foundation
import ServiceManagement
import Synchronization
import ToggleryCore

/// Talks to the administrator helper, which macOS runs only once the user has allowed it.
@MainActor
enum HelperClient {
    private static var service: SMAppService { .daemon(plistName: HelperInfo.plistName) }

    static func setLowPowerMode(_ on: Bool) async throws {
        try await call { helper, reply in helper.setLowPowerMode(on, reply: reply) }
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

    private static func call(_ body: @escaping (any HelperProtocol, @escaping @Sendable (Bool) -> Void) -> Void) async throws {
        try prepare()
        guard let team = HelperInfo.currentTeam else { throw SwitchError(L("The administrator helper could not be installed.")) }
        let connection = NSXPCConnection(machServiceName: HelperInfo.machService, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: (any HelperProtocol).self)
        connection.setCodeSigningRequirement(HelperInfo.requirement(identifier: HelperInfo.machService, team: team))
        connection.resume()
        defer { connection.invalidate() }
        let succeeded = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let box = Pending(continuation)
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) { box.finish(false) }
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in box.finish(false) }
            guard let helper = proxy as? any HelperProtocol else { return box.finish(false) }
            body(helper) { box.finish($0) }
        }
        if !succeeded { throw SwitchError(L("The administrator helper did not respond.")) }
    }

    /// Answers exactly once, whichever comes first: the reply, an error, or the time limit.
    private final class Pending: Sendable {
        private let continuation: Mutex<CheckedContinuation<Bool, Never>?>
        init(_ continuation: CheckedContinuation<Bool, Never>) { self.continuation = Mutex(continuation) }
        func finish(_ result: Bool) {
            continuation.withLock { value in
                value?.resume(returning: result)
                value = nil
            }
        }
    }
}
