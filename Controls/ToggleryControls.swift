import AppIntents
import SwiftUI
import ToggleryCore
import WidgetKit

@main
struct ToggleryControls: WidgetBundle {
    var body: some Widget { SwitchControl() }
}

enum Link {
    static var shared: ControlLink? {
        (Bundle.main.object(forInfoDictionaryKey: "ToggleryAppGroup") as? String).flatMap(ControlLink.init(group:))
    }
}

struct SwitchEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Switch"
    static let defaultQuery = SwitchQuery()

    let id: String
    let title: String
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", image: .init(systemName: symbol))
    }
}

struct SwitchQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SwitchEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [SwitchEntity] { all() }

    private func all() -> [SwitchEntity] {
        (Link.shared?.readStates() ?? []).filter(\.isToggle).map { SwitchEntity(id: $0.id, title: $0.title, symbol: $0.symbol) }
    }
}

struct ChooseSwitchIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a Switch"
    static let isDiscoverable = false

    @Parameter(title: "Switch") var item: SwitchEntity?
}

struct SetSwitchIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Change a Switch"
    static let isDiscoverable = false

    @Parameter(title: "Identifier") var id: String
    @Parameter(title: "On") var value: Bool

    init() {}
    init(id: String) { self.id = id }

    func perform() async throws -> some IntentResult {
        guard let link = Link.shared else { return .result() }
        try link.send(ControlRequest(id: id, isOn: value))
        // Control Center reads the value again right after this returns, so wait for the app to apply it.
        for _ in 0..<30 where link.readStates().first(where: { $0.id == id })?.isOn != value {
            try await Task.sleep(for: .milliseconds(100))
        }
        return .result()
    }
}

struct SwitchControl: ControlWidget {
    static let kind = "com.pmareschi.togglery.control.switch"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: Provider()) { value in
            ControlWidgetToggle(value.title, isOn: value.isOn, action: SetSwitchIntent(id: value.id)) { _ in
                Image(systemName: value.symbol)
            }
        }
        .displayName("Switch")
        .description("Turns a Togglery switch on or off.")
        .promptsForUserConfiguration()
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: ChooseSwitchIntent) -> ControlSwitch { value(configuration) }
        func currentValue(configuration: ChooseSwitchIntent) async throws -> ControlSwitch { value(configuration) }

        private func value(_ configuration: ChooseSwitchIntent) -> ControlSwitch {
            Link.shared?.readStates().first { $0.id == configuration.item?.id }
                ?? ControlSwitch(id: "", title: "Togglery", symbol: "switch.2", isToggle: true, isOn: false)
        }
    }
}
