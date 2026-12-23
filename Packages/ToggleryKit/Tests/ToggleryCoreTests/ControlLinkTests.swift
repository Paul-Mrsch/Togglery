import Foundation
import Testing
@testable import ToggleryCore

struct ControlLinkTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "togglery-\(UUID().uuidString)")
    private var link: ControlLink { ControlLink(folder: folder) }

    /// Plays the app's part: carries out every request it finds.
    private func answer(_ link: ControlLink) async -> [ControlRequest] {
        for _ in 0..<400 {
            let pending = link.pendingRequests()
            if !pending.isEmpty {
                pending.forEach(link.finish)
                return pending.map(\.request)
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return []
    }

    @Test func statesGoThrough() throws {
        #expect(link.readStates().isEmpty)
        let states = [ControlSwitch(id: "a", title: "A", symbol: "circle", kind: .toggle, isOn: true, isAvailable: false)]
        try link.writeStates(states)
        #expect(link.readStates() == states)
    }

    @Test func requestIsCarriedOut() async throws {
        let request = ControlRequest(id: "a", isOn: true)
        async let received = answer(link)
        #expect(try await link.deliver(request) {})
        #expect(await received == [request])
    }

    @Test func closedAppFindsTheRequestWhenItOpens() async throws {
        let link = link
        // The request must already be there when the app starts.
        let isDone = try await link.deliver(ControlRequest(id: "a", isOn: nil)) {
            let received = await answer(link)
            #expect(received.map(\.id) == ["a"])
        }
        #expect(isDone)
    }

    @Test func requestIsTakenBackWithoutAnAnswer() async throws {
        #expect(try await !link.deliver(ControlRequest(id: "a", isOn: true), timeout: .milliseconds(100)) {})
        #expect(link.pendingRequests().isEmpty)
    }

    @Test func oldRequestsAreDropped() async throws {
        let old = ControlRequest(id: "a", isOn: true, date: Date(timeIntervalSinceNow: -60))
        #expect(!old.isRecent())
        let link = link
        // Dropping it also ends the wait.
        let isDone = try await link.deliver(old) {
            let pending = link.pendingRequests()
            #expect(pending.isEmpty)
        }
        #expect(isDone)
    }
}
