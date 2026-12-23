import Foundation
import HomeAssistant
import Observation
import ToggleryCore

/// The user's Home Assistant server, and the entities they chose to use as switches.
@MainActor
@Observable
public final class HomeAssistantService {
    /// What must be known about an entity before the server answers, or when it does not.
    struct Choice: Codable, Equatable {
        let id: String
        var name: String
        var isDimmable: Bool
    }

    public let hub: HomeAssistantHub
    public private(set) var address: String?
    public private(set) var items: [HomeAssistantSwitch] = []
    /// Called when `items` changes.
    @ObservationIgnored public var onItemsChange: (@MainActor () -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let tokens: any TokenStore

    private enum Key {
        static let address = "homeAssistantAddress"
        static let choices = "homeAssistantEntities"
    }

    public convenience init(defaults: UserDefaults = .standard) { self.init(defaults: defaults, tokens: KeychainTokens()) }

    #if DEBUG
    /// Settings and tokens of its own, to try a test server without touching the user's.
    public static func forTesting() -> HomeAssistantService {
        let defaults = UserDefaults(suiteName: "togglery.home-assistant-test")!
        defaults.removePersistentDomain(forName: "togglery.home-assistant-test")
        return HomeAssistantService(defaults: defaults, tokens: KeychainTokens(service: "com.pmareschi.togglery.test"))
    }
    #endif

    init(defaults: UserDefaults, tokens: any TokenStore, hub: HomeAssistantHub = HomeAssistantHub()) {
        self.defaults = defaults
        self.tokens = tokens
        self.hub = hub
        address = defaults.string(forKey: Key.address)
        let choices = defaults.data(forKey: Key.choices).flatMap { try? JSONDecoder().decode([Choice].self, from: $0) } ?? []
        items = choices.compactMap { HomeAssistantSwitch($0, hub: hub) }
        items.forEach(watch)
    }

    // MARK: Server

    /// Connects to the saved server, if any.
    public func start() async {
        guard let address, let server = HomeAssistantAddress(address) else { return }
        await hub.follow(items.map(\.entityID))
        guard let token = await tokens.token(for: address) else { return hub.fail(.tokenRefused) }
        hub.start(server, token: token)
    }

    /// Saves the server only once it has accepted the token.
    public func connect(to text: String, token: String) async throws {
        guard let server = HomeAssistantAddress(text) else { throw SwitchError(L("This address is not valid.")) }
        let new = server.url.absoluteString
        var token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if token.isEmpty {
            guard let saved = await tokens.token(for: new) else { throw SwitchError(L("Enter an access token for this address.")) }
            token = saved
        }
        await hub.follow(items.map(\.entityID))
        hub.start(server, token: token)
        await hub.settle(limit: .seconds(12))
        guard hub.status == .connected else {
            let reason = hub.status.problem ?? L("Home Assistant did not answer in time.")
            // Back to the server that worked.
            if address == nil { hub.stop() } else { await start() }
            throw SwitchError(reason)
        }
        try await tokens.save(token, for: new)
        if let address, address != new { await tokens.delete(for: address) }
        address = new
        defaults.set(new, forKey: Key.address)
    }

    /// Forgets the server, its token and the chosen entities.
    public func disconnect() async {
        hub.stop()
        if let address { await tokens.delete(for: address) }
        address = nil
        defaults.removeObject(forKey: Key.address)
        await setItems([])
    }

    // MARK: Entities

    public func isChosen(_ id: String) -> Bool { items.contains { $0.entityID == id } }

    public func choose(_ entity: HomeAssistantEntity, _ isChosen: Bool) async {
        guard isChosen != self.isChosen(entity.id) else { return }
        if isChosen {
            let choice = Choice(id: entity.id, name: entity.name, isDimmable: entity.isDimmable)
            guard let item = HomeAssistantSwitch(choice, hub: hub) else { return }
            watch(item)
            await setItems(items + [item])
        } else {
            await setItems(items.filter { $0.entityID != entity.id })
        }
    }

    private func setItems(_ new: [HomeAssistantSwitch]) async {
        items = new
        saveChoices()
        onItemsChange?()
        await hub.follow(new.map(\.entityID))
    }

    /// Keeps the saved names up to date with the server.
    private func watch(_ item: HomeAssistantSwitch) {
        item.onRename = { [weak self] in self?.saveChoices() }
    }

    private func saveChoices() {
        defaults.set(try? JSONEncoder().encode(items.map(\.choice)), forKey: Key.choices)
    }
}

extension HomeAssistantHub.Status {
    /// Why entities cannot be used now. Nil when connected.
    public var problem: String? {
        switch self {
        case .connected: nil
        case .off: L("Not connected to Home Assistant.")
        case .connecting: L("Connecting to Home Assistant…")
        case .failed(let error): error.text
        }
    }
}

extension HomeAssistantError {
    var text: String {
        switch self {
        case .tokenRefused: L("Home Assistant refused the access token.")
        case .unreachable: L("Home Assistant cannot be reached at this address.")
        case .certificate: L("The security certificate of this server is not trusted.")
        case .notHomeAssistant: L("This address does not answer like Home Assistant.")
        case .timedOut: L("Home Assistant did not answer in time.")
        case .disconnected: L("The connection to Home Assistant was lost.")
        case .refused(let reason): L("Home Assistant refused: %@", reason)
        }
    }
}
