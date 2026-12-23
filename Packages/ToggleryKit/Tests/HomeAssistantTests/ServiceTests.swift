import Foundation
import Synchronization
import Testing
import ToggleryCore
@testable import HomeAssistant
@testable import Switches

/// The whole way from the settings to a switch, with a fake server and a fake Keychain.
@MainActor
struct ServiceTests {
    private final class MemoryTokens: TokenStore {
        let all = Mutex<[String: String]>([:])
        func token(for address: String) async -> String? { all.withLock { $0[address] } }
        func save(_ token: String, for address: String) async throws { all.withLock { $0[address] = token } }
        func delete(for address: String) async { all.withLock { $0[address] = nil } }
    }

    private let defaults = UserDefaults(suiteName: "togglery.tests.\(UUID().uuidString)")!
    private let tokens = MemoryTokens()

    private func makeService() -> HomeAssistantService { HomeAssistantService(defaults: defaults, tokens: tokens) }

    /// Runs `body` with a service connected to a fake server that follows `ids`.
    private func withService(
        choosing ids: [String], _ body: (HomeAssistantService, FakeServer, String) async throws -> Void
    ) async throws {
        let server = try FakeServer()
        let address = "http://127.0.0.1:\(await server.start())"
        let service = makeService()
        do {
            try await service.connect(to: address, token: " \(FakeServer.token)\n")
            for entity in try await service.hub.allEntities() where ids.contains(entity.id) { await service.choose(entity, true) }
            #expect(await eventually { service.hub.entities.count == ids.count })
            try await body(service, server, address)
        } catch { service.hub.stop(); await server.stop(); throw error }
        service.hub.stop()
        await server.stop()
    }

    private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
        for _ in 0..<500 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    private func item(_ service: HomeAssistantService, _ id: String) throws -> HomeAssistantSwitch {
        try #require(service.items.first { $0.entityID == id })
    }

    @Test func entitiesBecomeSwitches() async throws {
        try await withService(choosing: ["light.kitchen", "light.hall", "scene.movie", "switch.garden"]) { service, server, _ in
            let kitchen = try item(service, "light.kitchen"), movie = try item(service, "scene.movie")
            #expect(kitchen.id.rawValue == "homeAssistant-light-kitchen")
            #expect(kitchen.levelTitle != nil)
            #expect(try item(service, "light.hall").levelTitle == nil)
            #expect(await kitchen.readState() == SwitchState(level: 0))
            try await kitchen.apply(on: true)
            #expect(await kitchen.readState().isOn)
            #expect(await kitchen.readState().level == 1)
            #expect(movie.kind == .action)
            try await movie.apply(on: false)
            #expect(await server.calls.last == "scene.turn_on scene.movie")
            #expect(try await item(service, "switch.garden").readState().availability == .unsupported(L("This device does not answer.")))
            await server.remove("light.hall")
            #expect(await eventually { service.hub.entities["light.hall"] == nil })
            #expect(try await item(service, "light.hall").readState().availability == .unsupported(L("No longer in Home Assistant.")))
        }
    }

    @Test func sliderSendsTheLastPositionWithoutFloodingTheServer() async throws {
        try await withService(choosing: ["light.kitchen"]) { service, server, _ in
            let kitchen = try item(service, "light.kitchen")
            // Like the panel: one task for each position, started in order.
            let moves = (1...100).map { step in Task { try? await kitchen.setLevel(Double(step) / 100) } }
            for move in moves { await move.value }
            #expect(await kitchen.readState().level == 1)
            #expect(await server.calls.last == "light.turn_on light.kitchen 255")
            #expect(await server.calls.count < 60)
        }
    }

    @Test func choicesAndTokenAreRemembered() async throws {
        try await withService(choosing: ["switch.coffee"]) { first, server, address in
            await server.rename("switch.coffee", "Espresso")
            let store = SwitchStore(items: first.items, defaultVisible: [], defaults: defaults)
            #expect(await eventually { first.items[0].choice.name == "Espresso" })
            _ = store
            first.hub.stop()

            let second = makeService()
            #expect(second.items.map(\.title) == ["Espresso"])
            #expect(await second.items[0].readState().availability == .unsupported(L("Not connected to Home Assistant.")))
            await second.start()
            await second.items[0].prepare()
            #expect(await second.items[0].readState().availability == .available)
            // The token is only in the Keychain.
            #expect(tokens.all.withLock { $0 } == [address: FakeServer.token])
            #expect(!"\(defaults.dictionaryRepresentation())".contains(FakeServer.token))

            await second.disconnect()
            #expect(tokens.all.withLock { $0.isEmpty })
            #expect(makeService().items.isEmpty)
            #expect(makeService().address == nil)
        }
    }

    @Test func tokenIsNotSentToAnotherAddress() async throws {
        try await withService(choosing: []) { service, _, address in
            let other = try FakeServer()
            let otherAddress = "http://127.0.0.1:\(await other.start())"
            await #expect(throws: SwitchError.self) { try await service.connect(to: otherAddress, token: "") }
            #expect(await other.signIns == 0)
            // A wrong token leaves the server that worked in place.
            await #expect(throws: SwitchError(L("Home Assistant refused the access token."))) {
                try await service.connect(to: otherAddress, token: "wrong")
            }
            #expect(service.address == address)
            #expect(tokens.all.withLock { $0.keys.sorted() } == [address])
            await service.hub.settle()
            #expect(service.hub.status == .connected)
            await other.stop()
        }
    }

    @Test func errorsAreReadable() async throws {
        try await withService(choosing: ["switch.coffee"]) { service, server, _ in
            let coffee = try item(service, "switch.coffee")
            await server.dropClients()
            #expect(await eventually { service.hub.status != .connected })
            await #expect(throws: SwitchError.self) { try await coffee.apply(on: true) }
            await #expect(throws: SwitchError(L("This address is not valid."))) { try await service.connect(to: "my house", token: "x") }
        }
    }
}
