import Foundation
import Switches
import ToggleryCore

// togglery-probe                    every switch and its state
// togglery-probe <id> watch         prints each change seen during 6 seconds
// togglery-probe <id> on|off|run    changes one switch, without asking for confirmation
setvbuf(stdout, nil, _IOLBF, 0)
let items = Catalog.makeItems()
let arguments = CommandLine.arguments.dropFirst()

@MainActor func show(_ item: any SwitchItem) async {
    let state = await item.readState()
    print("\(item.id.rawValue): \(state.isOn ? "on" : "off") \(state.detail ?? "") \(state.availability) options=\(state.options.count)")
}

if let id = arguments.first {
    guard let item = items.first(where: { $0.id.rawValue == id }) else { fatalError("unknown switch \(id)") }
    if arguments.dropFirst().first == "watch" {
        item.onChange = { Task { await show(item) } }
        try? await Task.sleep(for: .seconds(6))
        exit(0)
    }
    if let action = arguments.dropFirst().first {
        do { try await item.apply(on: action != "off") } catch { print("error: \(error.localizedDescription)"); exit(1) }
    }
    await show(item)
} else {
    for item in items { await show(item) }
}
