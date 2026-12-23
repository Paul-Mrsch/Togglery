import Foundation
import Network
import Testing
@testable import HomeAssistant

@MainActor
struct HubTests {
    private static var timing: HomeAssistantHub.Timing {
        var timing = HomeAssistantHub.Timing()
        timing.retries = [.milliseconds(50)]
        return timing
    }

    /// Runs `body` with a connected hub, and always stops both sides.
    private func withHub(
        following ids: [String] = [], timing: HomeAssistantHub.Timing = timing, token: String = FakeServer.token,
        _ body: (HomeAssistantHub, FakeServer) async throws -> Void
    ) async throws {
        let server = try FakeServer()
        let port = await server.start()
        let hub = HomeAssistantHub(timing: timing)
        await hub.follow(ids)
        hub.start(try #require(HomeAssistantAddress("http://127.0.0.1:\(port)")), token: token)
        await hub.settle()
        do { try await body(hub, server) } catch { hub.stop(); await server.stop(); throw error }
        hub.stop()
        await server.stop()
    }

    private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
        for _ in 0..<500 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    @Test func listsOnlyWhatTogglerySupports() async throws {
        try await withHub { hub, _ in
            #expect(hub.status == .connected)
            let all = try await hub.allEntities()
            #expect(all.map(\.name) == ["Coffee machine", "Garden pump", "Good night", "Guests", "Hall", "Kitchen", "Movie night"])
            #expect(all.filter(\.isDimmable).map(\.id) == ["light.kitchen"])
            #expect(all.filter { !$0.isAvailable }.map(\.id) == ["switch.garden"])
            #expect(hub.entities.isEmpty)
        }
    }

    @Test func followsChangesMadeElsewhere() async throws {
        try await withHub(following: ["light.kitchen", "switch.coffee"]) { hub, server in
            #expect(hub.status == .connected)
            #expect(hub.entities.keys.sorted() == ["light.kitchen", "switch.coffee"])
            var changes = 0
            hub.observe("light.kitchen") { changes += 1 }
            await server.setBrightness("light.kitchen", 51)
            #expect(await eventually { hub.entities["light.kitchen"]?.brightness == 0.2 })
            #expect(hub.entities["light.kitchen"]?.isOn == true)
            #expect(changes == 1)
            await server.setBrightness("light.kitchen", nil)
            #expect(await eventually { hub.entities["light.kitchen"]?.isOn == false })
            #expect(hub.entities["light.kitchen"]?.brightness == nil)
            await server.rename("switch.coffee", "Espresso")
            #expect(await eventually { hub.entities["switch.coffee"]?.name == "Espresso" })
            await server.change("light.kitchen", removing: ["supported_color_modes"])
            #expect(await eventually { hub.entities["light.kitchen"]?.isDimmable == false })
            await server.remove("switch.coffee")
            #expect(await eventually { hub.entities["switch.coffee"] == nil })
        }
    }

    @Test func callsServices() async throws {
        try await withHub(following: ["light.kitchen", "switch.coffee"]) { hub, server in
            try await hub.turn("switch.coffee", on: true)
            #expect(await eventually { hub.entities["switch.coffee"]?.isOn == true })
            try await hub.setBrightness(0.5, "light.kitchen")
            try await hub.setBrightness(0.0001, "light.kitchen")
            try await hub.setBrightness(0, "light.kitchen")
            try await hub.turn("scene.movie", on: true)
            #expect(await server.calls == [
                "switch.turn_on switch.coffee", "light.turn_on light.kitchen 128", "light.turn_on light.kitchen 1",
                "light.turn_off light.kitchen", "scene.turn_on scene.movie",
            ])
            await #expect(throws: HomeAssistantError.refused("Entity not found: switch.gone")) { try await hub.turn("switch.gone", on: true) }
        }
    }

    @Test func manyCallsAtOnceKeepTheirOrder() async throws {
        try await withHub { hub, server in
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<50 { group.addTask { (try? await hub.turn("switch.coffee", on: true)) != nil } }
                for await isDone in group { #expect(isDone) }
            }
            #expect(await server.calls.count == 50)
        }
    }

    @Test func followingOtherEntitiesReplacesTheList() async throws {
        try await withHub(following: ["switch.coffee"]) { hub, server in
            await hub.follow(["light.hall"])
            #expect(await eventually { hub.entities.keys.sorted() == ["light.hall"] })
            await hub.follow([])
            #expect(hub.entities.isEmpty)
            await server.change("light.hall", state: "off")
            // Goes through the same connection, so it comes after the change, if that was sent.
            _ = try await hub.allEntities()
            #expect(hub.entities.isEmpty)
            #expect(await server.signIns == 1)
        }
    }

    @Test func refusedTokenIsNotTriedAgain() async throws {
        try await withHub(token: "wrong") { hub, server in
            #expect(hub.status == .failed(.tokenRefused))
            try await Task.sleep(for: .milliseconds(300))
            #expect(await server.signIns == 1)
        }
    }

    @Test func comesBackAfterALostConnection() async throws {
        try await withHub(following: ["switch.coffee"]) { hub, server in
            await server.dropClients()
            #expect(await eventually { hub.status != .connected })
            await server.change("switch.coffee", state: "on")
            #expect(await eventually { hub.status == .connected })
            #expect(hub.entities["switch.coffee"]?.isOn == true)
            #expect(await server.signIns == 2)
        }
    }

    @Test func noticesAServerThatStopsAnswering() async throws {
        var timing = Self.timing
        timing.ping = .milliseconds(100)
        timing.reply = .milliseconds(500)
        try await withHub(following: ["switch.coffee"], timing: timing) { hub, server in
            #expect(hub.status == .connected)
            await server.beSilent(true)
            #expect(await eventually { hub.status == .failed(.timedOut) })
            await server.beSilent(false)
            #expect(await eventually { hub.status == .connected })
        }
    }

    @Test func explainsWhyItCannotConnect() async throws {
        // A port that was just freed.
        let closed = try FakeServer()
        let port = await closed.start()
        await closed.stop()
        let hub = HomeAssistantHub(timing: Self.timing)
        hub.start(try #require(HomeAssistantAddress("http://127.0.0.1:\(port)")), token: "x")
        await hub.settle()
        #expect(hub.status == .failed(.unreachable))

        let other = try FakeServer(greeting: "hello")
        hub.start(try #require(HomeAssistantAddress("http://127.0.0.1:\(await other.start())")), token: "x")
        await hub.settle()
        #expect(hub.status == .failed(.notHomeAssistant))
        #expect(await other.signIns == 0)
        hub.stop()
        #expect(hub.status == .off)
        await other.stop()
    }
}
