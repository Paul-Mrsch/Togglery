import Foundation
import Synchronization
import ToggleryCore

/// Runs as administrator, only when needed. Every command is fixed here: the app only chooses between known values.
enum Pmset {
    static func read(_ arguments: String...) -> String { run(arguments).output }
    static func write(_ arguments: [String]) -> Bool { run(arguments).succeeded }

    private static func run(_ arguments: [String]) -> (succeeded: Bool, output: String) {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/pmset")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return (false, "") }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus == 0, output)
    }
}

/// One per connection, so that what an app started ends with it, even if it crashes.
final class Session: NSObject, HelperProtocol, Sendable {
    private let id = UUID()
    private let sleep: SleepGuard

    init(sleep: SleepGuard) { self.sleep = sleep }

    func setPowerMode(_ mode: Int, source: Int, reply: @escaping @Sendable (Bool) -> Void) {
        guard let mode = PowerMode(rawValue: mode), let source = PowerSource(rawValue: source),
              let arguments = PowerSettings(pmset: Pmset.read("-g", "custom")).arguments(setting: mode, on: source)
        else { return reply(false) }
        reply(Pmset.write(arguments))
    }

    func setSleepDisabled(_ disabled: Bool, reply: @escaping @Sendable (Bool) -> Void) {
        reply(disabled ? sleep.acquire(id) : sleep.release(id))
    }

    func end() { sleep.release(id) }
}

final class Listener: NSObject, NSXPCListenerDelegate, Sendable {
    private let sleep: SleepGuard
    private let connections = Mutex(0)

    init(sleep: SleepGuard) { self.sleep = sleep }

    private var hasConnections: Bool { connections.withLock { $0 > 0 } }
    private func countConnections(adding change: Int) { connections.withLock { $0 += change } }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let session = Session(sleep: sleep)
        connection.exportedInterface = NSXPCInterface(with: (any HelperProtocol).self)
        connection.exportedObject = session
        connection.invalidationHandler = { [self] in
            session.end()
            countConnections(adding: -1)
            exitWhenIdle()
        }
        countConnections(adding: 1)
        connection.resume()
        return true
    }

    /// macOS starts the helper again when the app needs it.
    func exitWhenIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [self] in
            guard !hasConnections else { return }
            // Any other code than 0 makes macOS start the helper again, for another try.
            exit(sleep.recover() ? 0 : 1)
        }
    }
}

let sleepGuard = SleepGuard(
    marker: URL(filePath: "/var/db/\(HelperInfo.appIdentifier).sleep-disabled"),
    system: .init(
        isSleepDisabled: { Pmset.read("-g").contains(/SleepDisabled\s+1/) },
        setSleepDisabled: { Pmset.write(["-a", "disablesleep", $0 ? "1" : "0"]) }
    )
)
_ = sleepGuard.recover()

// Without a team, nobody can be recognized, so nobody is served.
guard let team = HelperInfo.currentTeam else { exit(0) }
let delegate = Listener(sleep: sleepGuard)
let listener = NSXPCListener(machServiceName: HelperInfo.machService)
listener.setConnectionCodeSigningRequirement(HelperInfo.requirement(identifier: HelperInfo.appIdentifier, team: team))
listener.delegate = delegate
listener.resume()
delegate.exitWhenIdle()
RunLoop.main.run()
