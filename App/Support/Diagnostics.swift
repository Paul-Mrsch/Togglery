#if DEBUG
import AppKit
import ServiceManagement
import ToggleryCore

/// `Togglery --diagnose` prints what only the app itself is allowed to see, then quits.
@MainActor
enum Diagnostics {
    static func printIfRequested() -> Bool {
        guard CommandLine.arguments.contains("--diagnose") else { return false }
        let group = Bundle.main.object(forInfoDictionaryKey: "ToggleryAppGroup") as? String ?? ""
        let states = ControlLink(group: group)?.readStates() ?? []
        print("shared switches: \(states.count), on: \(states.filter(\.isOn).map(\.id))")
        print("helper status: \(SMAppService.daemon(plistName: HelperInfo.plistName).status.rawValue) (0 not registered, 1 enabled, 2 needs approval, 3 not found)")
        NSApp.terminate(nil)
        return true
    }
}
#endif
