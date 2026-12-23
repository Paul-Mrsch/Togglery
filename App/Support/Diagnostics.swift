#if DEBUG
import AppKit
import ServiceManagement
import Switches
import ToggleryCore

/// `Togglery --diagnose` prints what only the app itself is allowed to see, then quits.
/// `Togglery --run <switch> on|off|<option>...` uses switches as the app does, printing each result, then quits.
@MainActor
enum Diagnostics {
    static func printIfRequested(store: SwitchStore) -> Bool {
        let arguments = CommandLine.arguments
        if arguments.contains("--diagnose") {
            let group = Bundle.main.object(forInfoDictionaryKey: "ToggleryAppGroup") as? String ?? ""
            let states = ControlLink(group: group)?.readStates() ?? []
            print("shared switches: \(states.count), on: \(states.filter(\.isOn).map(\.id))")
            print("helper status: \(SMAppService.daemon(plistName: HelperInfo.plistName).status.rawValue) (0 not registered, 1 enabled, 2 needs approval, 3 not found)")
            NSApp.terminate(nil)
            return true
        }
        guard let index = arguments.firstIndex(of: "--run"), arguments.count > index + 2 else { return false }
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            if let item = store.item(SwitchID(arguments[index + 1])) {
                for action in arguments[(index + 2)...] {
                    // "wait" leaves time to check the effect from outside.
                    if action == "wait" { try? await Task.sleep(for: .seconds(3)); continue }
                    do {
                        if ["on", "off"].contains(action) { try await item.apply(on: action == "on") } else { try await item.select(option: action) }
                    } catch { print("error: \(error.localizedDescription)") }
                    let state = await item.readState()
                    print("\(action): \(state.isOn ? "on" : "off") \(state.detail ?? "") selected=\(state.options.filter(\.isSelected).map(\.id))")
                }
            }
            NSApp.terminate(nil)
        }
        return true
    }
}
#endif
