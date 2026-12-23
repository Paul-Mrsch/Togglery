import Foundation
import Testing
@testable import ToggleryCore

struct ControlLinkTests {
    @Test func statesAndRequestsGoThrough() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "togglery-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = ControlLink(folder: folder)
        #expect(link.readStates().isEmpty)
        let states = [ControlSwitch(id: "a", title: "A", symbol: "circle", isToggle: true, isOn: true)]
        try link.writeStates(states)
        #expect(link.readStates() == states)

        let now = Date(timeIntervalSince1970: 1_000)
        try link.send(ControlRequest(id: "b", isOn: false, date: now.addingTimeInterval(1)))
        try link.send(ControlRequest(id: "a", isOn: true, date: now))
        #expect(link.takeRequests().map(\.id) == ["a", "b"])
        #expect(link.takeRequests().isEmpty)
    }

    @Test func oldRequestsAreIgnored() {
        let request = ControlRequest(id: "a", isOn: true, date: Date(timeIntervalSince1970: 1_000))
        #expect(request.isRecent(at: Date(timeIntervalSince1970: 1_005)))
        #expect(!request.isRecent(at: Date(timeIntervalSince1970: 1_020)))
    }
}
