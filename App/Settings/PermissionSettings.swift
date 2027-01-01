import SwiftUI
import Switches

struct PermissionSettings: View {
    @State private var statuses: [Permission: Permission.Status] = [:]

    var body: some View {
        Form {
            Section {
                ForEach(Permission.allCases) { row($0) }
            } footer: {
                Text(L("Togglery asks for a permission only when a switch needs it."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        // macOS does not tell when a permission changes, and the user comes back from System Settings.
        .task {
            while !Task.isCancelled {
                statuses = Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, $0.status) })
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func row(_ permission: Permission) -> some View {
        LabeledContent {
            switch (permission, statuses[permission] ?? .notAsked) {
            case (_, .granted):
                Label(L("Allowed"), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case (.automation, _), (_, .denied):
                Button(L("Open Settings…")) { permission.openSettings() }
            default:
                Button(L("Allow…")) { Task { await permission.request() } }
            }
        } label: {
            Label {
                Text(permission.title)
                Text(permission.reason)
                if let steps = permission.steps, statuses[permission] != .granted { Text(steps) }
            } icon: {
                Image(systemName: permission.symbol)
            }
        }
    }
}
