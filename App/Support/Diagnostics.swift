#if DEBUG
import AppKit
import ServiceManagement
import Switches
import ToggleryCore

/// `Togglery --diagnose` prints what only the app itself is allowed to see, then quits.
/// `--home-assistant <address> <token>`, before `--run` or `--snapshots`, uses all entities of a test server,
/// with separate settings.
/// `Togglery --run <switch> on|off|<option>...` uses switches as the app does, printing each result, then quits.
@MainActor
enum Diagnostics {
    static var usesTestServer: Bool { CommandLine.arguments.contains("--home-assistant") }

    /// Goes through the same steps as the user in the settings.
    static func connectToTestServer(_ home: HomeAssistantService) async {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--home-assistant"), arguments.count > index + 2 else { return }
        do {
            try await home.connect(to: arguments[index + 1], token: arguments[index + 2])
            for entity in try await home.hub.allEntities() { await home.choose(entity, true) }
        } catch { print("error: \(error.localizedDescription)") }
    }

    static func printIfRequested(store: SwitchStore, home: HomeAssistantService) -> Bool {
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
        home.onItemsChange = { store.setItems(store.items.filter { !($0 is HomeAssistantSwitch) } + home.items) }
        Task {
            await connectToTestServer(home)
            if let item = store.item(SwitchID(arguments[index + 1])) {
                for action in arguments[(index + 2)...] {
                    // "wait" leaves time to check the effect from outside.
                    if action == "wait" { try? await Task.sleep(for: .seconds(3)); continue }
                    await item.prepare()
                    do {
                        if let level = action.hasSuffix("%") ? Double(action.dropLast()) : nil { try await item.setLevel(level / 100) } else if ["on", "off"].contains(action) { try await item.apply(on: action == "on") } else { try await item.select(option: action) }
                    } catch { print("error: \(error.localizedDescription)") }
                    let state = await item.readState()
                    print("\(action): \(state.isOn ? "on" : "off") \(state.detail ?? "") selected=\(state.options.filter(\.isSelected).map(\.id))")
                }
            }
            if usesTestServer { await home.disconnect() }
            NSApp.terminate(nil)
        }
        return true
    }
}
#endif
