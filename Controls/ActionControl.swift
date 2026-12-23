import AppIntents
import SwiftUI
import ToggleryCore
import WidgetKit

/// Runs the chosen action, such as locking the screen.
struct ActionControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "com.pmareschi.togglery.control.action", provider: Provider()) { item in
            ControlWidgetButton(action: RunActionIntent(id: item.id)) {
                Label(item.title, systemImage: item.symbol)
            }
            .disabled(!item.isAvailable)
        }
        .displayName("Action")
        .description("Runs a Togglery action.")
        .promptsForUserConfiguration()
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: ChooseActionIntent) -> ControlSwitch { value(configuration) }
        func currentValue(configuration: ChooseActionIntent) async throws -> ControlSwitch { value(configuration) }

        private func value(_ configuration: ChooseActionIntent) -> ControlSwitch {
            Link.switches(.action).first { $0.id == configuration.item?.id }
                ?? ControlSwitch(id: "", title: "Togglery", symbol: "play", kind: .action)
        }
    }
}

struct ActionEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
    static let defaultQuery = ActionQuery()

    let id: String
    let title: String
    let symbol: String

    var displayRepresentation: DisplayRepresentation { .init(title: "\(title)", image: .init(systemName: symbol)) }
}

struct ActionQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ActionEntity] { all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [ActionEntity] { all }
    private var all: [ActionEntity] { Link.switches(.action).map { .init(id: $0.id, title: $0.title, symbol: $0.symbol) } }
}

struct ChooseActionIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose an Action"
    static let isDiscoverable = false

    @Parameter(title: "Action") var item: ActionEntity?
}

struct RunActionIntent: AppIntent {
    static let title: LocalizedStringResource = "Run an Action"
    static let isDiscoverable = false

    @Parameter(title: "Identifier") var id: String

    init() {}
    init(id: String) { self.id = id }

    func perform() async throws -> some IntentResult {
        if !id.isEmpty { try await Link.deliver(ControlRequest(id: id, isOn: nil)) }
        return .result()
    }
}
