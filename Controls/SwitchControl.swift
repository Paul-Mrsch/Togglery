import AppIntents
import SwiftUI
import ToggleryCore
import WidgetKit

/// Turns the chosen switch on or off.
struct SwitchControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.pmareschi.togglery.control.switch", provider: Provider()) { item in
            ControlWidgetToggle(item.title, isOn: item.isOn, action: SetSwitchIntent(id: item.id)) { _ in
                Image(systemName: item.symbol)
            }
            .disabled(!item.isAvailable)
        }
        .displayName("Switch")
        .description("Turns a Togglery switch on or off.")
        .promptsForUserConfiguration()
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: ChooseSwitchIntent) -> ControlSwitch { value(configuration) }
        func currentValue(configuration: ChooseSwitchIntent) async throws -> ControlSwitch { value(configuration) }

        private func value(_ configuration: ChooseSwitchIntent) -> ControlSwitch {
            Link.switches(.toggle).first { $0.id == configuration.item?.id }
                ?? ControlSwitch(id: "", title: "Togglery", symbol: "switch.2", kind: .toggle)
        }
    }
}

struct SwitchEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Switch"
    static let defaultQuery = SwitchQuery()

    let id: String
    let title: String
    let symbol: String

    var displayRepresentation: DisplayRepresentation { .init(title: "\(title)", image: .init(systemName: symbol)) }
}

struct SwitchQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [SwitchEntity] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [SwitchEntity] { all }
    private var all: [SwitchEntity] { Link.switches(.toggle).map { .init(id: $0.id, title: $0.title, symbol: $0.symbol) } }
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
        if !id.isEmpty { try await Link.deliver(ControlRequest(id: id, isOn: value)) }
        return .result()
    }
}
