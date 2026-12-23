import Foundation
import ToggleryCore

final class EmptyTrashSwitch: SwitchItem {
    let id = SwitchID("emptyTrash")
    var title: String { L("Empty Trash") }
    let symbol = "trash"
    let kind = SwitchKind.action
    var confirmation: String? { L("Permanently delete the items in the Trash?") }
    var onChange: (@MainActor () -> Void)?

    private var target: String { "tell application id \"\(Automation.finder)\" to " }

    func readState() async -> SwitchState {
        guard await Automation.isAllowed(Automation.finder), let count = try? await count() else { return SwitchState() }
        return SwitchState(detail: Self.detail(count: count))
    }

    func apply(on: Bool) async throws {
        // Finder reports an error when there is nothing to delete.
        guard try await count() > 0 else { return }
        try await Automation.run(target + "empty trash", appName: "Finder")
    }

    private func count() async throws -> Int {
        Int(try await Automation.run(target + "count items of trash", appName: "Finder")) ?? 0
    }

    static func detail(count: Int) -> String {
        switch count {
        case 0: L("Empty")
        case 1: L("1 item")
        default: L("%d items", count)
        }
    }
}
