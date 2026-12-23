import Foundation
import ToggleryCore

/// Runs as administrator. Every command is fixed here: the app only chooses between on and off.
final class Helper: NSObject, HelperProtocol, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: (any HelperProtocol).self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func setLowPowerMode(_ on: Bool, reply: @escaping @Sendable (Bool) -> Void) {
        reply(pmset("lowpowermode", on ? "1" : "0"))
    }

    private func pmset(_ setting: String, _ value: String) -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/pmset")
        process.arguments = ["-a", setting, value]
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}

// Without a team, nobody can be recognized, so nobody is served.
guard let team = HelperInfo.currentTeam else { exit(1) }
let helper = Helper()
let listener = NSXPCListener(machServiceName: HelperInfo.machService)
listener.setConnectionCodeSigningRequirement(HelperInfo.requirement(identifier: HelperInfo.appIdentifier, team: team))
listener.delegate = helper
listener.resume()
RunLoop.main.run()
